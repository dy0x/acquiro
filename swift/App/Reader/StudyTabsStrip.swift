import BibleKit
import LibraryKit
import SettingsKit
import SwiftUI
import UniformTypeIdentifiers

extension AppModel {
    /// A request that moves the reader closes an open definition, then shows the other context
    /// behind a 0.2 s crossfade instead of paging across the Bible. The crossfade stays under
    /// Reduce Motion: it is a fade, not motion.
    func perform(_ request: ReadingContexts.Request) {
        guard let contexts else { return }
        guard contexts.movesReader(request) else { return contexts.perform(request) }
        lookup.dismiss { [weak self] in
            guard let self else { return }
            withAnimation(.easeOut(duration: 0.1)) { readerFaded = true } completion: { [weak self] in
                contexts.perform(request)
                // A short pause lets the restored page scroll to its target before it shows.
                withAnimation(.easeIn(duration: 0.1).delay(0.08)) { self?.readerFaded = false }
            }
        }
    }
}

/// The study tabs row under the navigation bar: Reading first, then each pinned tab, as
/// glass chips. It swipes sideways when they do not all fit, and collapses to one menu at
/// accessibility text sizes. See docs/swift-study-tabs-design.md.
struct StudyTabsStrip: View {
    let library: Library
    @Environment(AppModel.self) private var model
    @Environment(ReadingContexts.self) private var contexts
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(ReaderNotice.self) private var notice
    @Namespace private var glass
    @ScaledMetric(relativeTo: .subheadline) private var labelSize = 15.0
    @ScaledMetric(relativeTo: .subheadline) private var chipHeight = 36.0

    private var rowHeight: CGFloat { max(44, chipHeight + 8) }

    var body: some View {
        let tabs = contexts.state.tabs
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                collapsed
            } else if tabs.count <= 4 {
                // Step down: Reading labelled, then Reading as an icon, then a scrolling row.
                ViewThatFits(in: .horizontal) {
                    fixedRow(readingLabelled: true)
                    fixedRow(readingLabelled: false)
                    scrollingRow
                }
            } else {
                scrollingRow
            }
        }
        .sensoryFeedback(.selection, trigger: contexts.state.active)
    }

    private func fixedRow(readingLabelled: Bool) -> some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) { chips(readingLabelled: readingLabelled) }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Five or more tabs, or too little room: the row scrolls, keeps the active chip in view,
    /// and lets the last chip run off the edge so it reads as scrollable. Reading keeps its
    /// label here, as in the light mock: room is no longer the limit once the row scrolls.
    private var scrollingRow: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) { chips(readingLabelled: true) }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .onAppear { proxy.scrollTo(chipID(contexts.state.active)) }
            .onChange(of: contexts.state.active) { _, active in
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(chipID(active)) }
            }
        }
    }

    private func chipID(_ tab: StudyTab.ID?) -> String { tab.map { "tab-\($0.uuidString)" } ?? "reading" }

    @ViewBuilder private func chips(readingLabelled: Bool) -> some View {
        readingChip(labelled: readingLabelled)
        ForEach(Array(contexts.state.tabs.enumerated()), id: \.element.id) { index, tab in
            tabChip(tab, index: index)
        }
    }

    // MARK: Chips

    private func readingChip(labelled: Bool) -> some View {
        let isActive = contexts.state.active == nil
        let place = contexts.readingPlace
        return Button { model.perform(.select(nil)) } label: {
            HStack(spacing: 6) {
                Image(systemName: isActive ? "book.fill" : "book")
                    .font(.system(size: labelSize, weight: .semibold))
                    .foregroundStyle(isActive ? colors.accent : colors.muted)
                if labelled, let place { chipLabel(place) }
            }
            .foregroundStyle(isActive ? colors.accent : colors.text)
            .padding(.horizontal, labelled && place != nil ? 14 : 0)
            .frame(minWidth: chipHeight, minHeight: chipHeight)
            .chipGlass(isActive: isActive, colors: colors, increasedContrast: contrast == .increased)
            .glassEffectID("reading", in: glass)
            // The icon-only circle still gets a 44 pt square to hit.
            .padding(.horizontal, labelled && place != nil ? 0 : (rowHeight - chipHeight) / 2)
            .frame(height: rowHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            readingPinActions
            if !contexts.state.tabs.isEmpty {
                Divider()
                Button("Close All Tabs", systemImage: "xmark", role: .destructive) {
                    withAnimation { model.perform(.closeAll) }
                }
            }
        }
        .accessibilityLabel(place.map { "Reading, \($0.englishTitle)" } ?? "Reading")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier("studyTab.reading")
        .id(chipID(nil))
    }

    /// Pin Reading's own place, even while a different study tab is selected.
    @ViewBuilder private var readingPinActions: some View {
        if let place = contexts.readingPlace, let choices = contexts.pinChoices(for: place) {
            switch choices {
            case .goTo(let id, let isActive):
                Button("Go to Pinned Tab", systemImage: "pin.fill") { model.perform(.select(id)) }
                    .disabled(isActive)
            case .replace(let replacements):
                Menu("Replace Tab", systemImage: "pin") {
                    ForEach(replacements, id: \.tab.id) { replacement in
                        Button(replacement.tab.place.chineseTitle) {
                            withAnimation { contexts.replace(replacement.tab.id, with: place) }
                        }
                        .disabled(!replacement.available)
                    }
                }
            case .pin:
                Button("Pin Current Chapter", systemImage: "pin") {
                    let result = withAnimation { contexts.pin(place) }
                    if case .pinned = result { notice.show("Pinned as a tab") }
                }
            }
        }
    }

    private func tabChip(_ tab: StudyTab, index: Int) -> some View {
        let isActive = contexts.state.active == tab.id
        return Button {
            model.perform(.select(tab.id))
        } label: {
            chipLabel(tab.place)
                .padding(.horizontal, 14)
                .frame(height: rowHeight)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(isActive ? colors.accent : colors.text)
        .frame(height: chipHeight)
        .chipGlass(isActive: isActive, colors: colors, increasedContrast: contrast == .increased)
        .glassEffectID(tab.id, in: glass)
        .contentShape(.dragPreview, Capsule())
        .draggable(tab.id.uuidString) {
            chipLabel(tab.place)
                .padding(.horizontal, 14)
                .foregroundStyle(isActive ? colors.accent : colors.text)
                .frame(height: chipHeight)
                .glassEffect(isActive ? .regular.tint(colors.accentWash) : .regular, in: .capsule)
                .clipShape(.capsule)
        }
        .frame(height: rowHeight)
        .onDrop(of: [.plainText], delegate: TabReorderDropDelegate(contexts: contexts, target: tab.id))
        .contentShape(.contextMenuPreview, Capsule())
        .contextMenu {
            Button("Close Tab", systemImage: "xmark", role: .destructive) {
                withAnimation { model.perform(.close(tab.id)) }
            }
        }
        .accessibilityAction(named: "Move Left") { contexts.move(tab.id, by: -1) }
        .accessibilityAction(named: "Move Right") { contexts.move(tab.id, by: 1) }
        .accessibilityAction(named: "Close Tab") { withAnimation { model.perform(.close(tab.id)) } }
        .accessibilityHint("Hold for tab options, or hold and drag to reorder")
        .accessibilityLabel("\(tab.place.englishTitle), tab")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier("studyTab.\(index)")
        .id(chipID(tab.id))
    }

    /// `约 3`: the short book name in the reader face, the chapter in SF with fixed digits.
    private func chipLabel(_ place: ReaderPlace) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(place.chipBook)
                .font(typeface.font(size: labelSize))
                .fontWeight(.semibold)
            if let chapter = place.chapter {
                Text("\(chapter)")
                    .font(.system(size: labelSize, weight: .semibold))
                    .monospacedDigit()
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    // MARK: Accessibility sizes

    /// One capsule naming the active context in full, opening a menu of every context.
    private var collapsed: some View {
        let state = contexts.state
        let activePlace = contexts.currentPlace
        return Menu {
            Button { model.perform(.select(nil)) } label: {
                if state.active == nil { Image(systemName: "checkmark") }
                Text(contexts.readingPlace?.chineseTitle ?? "Reading")
                Text("Reading")
            }
            readingPinActions
            Divider()
            ForEach(state.tabs) { tab in
                Button { model.perform(.select(tab.id)) } label: {
                    if state.active == tab.id { Image(systemName: "checkmark") }
                    Text(tab.place.chineseTitle)
                    Text(tab.place.englishTitle)
                }
            }
            if let active = state.active {
                Divider()
                Button("Close Tab", systemImage: "xmark", role: .destructive) { withAnimation { model.perform(.close(active)) } }
                if let index = state.tabs.firstIndex(where: { $0.id == active }) {
                    Button("Move Left", systemImage: "arrow.left") { contexts.move(active, by: -1) }
                        .disabled(index == 0)
                    Button("Move Right", systemImage: "arrow.right") { contexts.move(active, by: 1) }
                        .disabled(index == state.tabs.count - 1)
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(activePlace?.chineseTitle ?? "Reading")
                    .font(typeface.font(size: labelSize))
                    .fontWeight(.semibold)
                Image(systemName: "chevron.down")
                    .font(.system(size: labelSize * 0.7, weight: .semibold))
            }
            .foregroundStyle(colors.accent)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .chipGlass(isActive: true, colors: colors, increasedContrast: contrast == .increased)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(state.active == nil ? "Reading, \(activePlace?.englishTitle ?? "")" : "\(activePlace?.englishTitle ?? ""), tab")
        .accessibilityHint("Shows Reading and your tabs")
        .accessibilityIdentifier("studyTabs.menu")
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A reorder is a move, never the default copy operation (the green + badge).
private struct TabReorderDropDelegate: DropDelegate {
    let contexts: ReadingContexts
    let target: StudyTab.ID

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        let providers = info.itemProviders(for: [.plainText])
        guard providers.count == 1 else { return false }
        let contexts = contexts
        let target = target
        _ = providers[0].loadObject(ofClass: NSString.self) { object, _ in
            guard let value = object as? String, let source = UUID(uuidString: value) else { return }
            Task { @MainActor in
                guard source != target,
                      let from = contexts.state.tabs.firstIndex(where: { $0.id == source }),
                      let to = contexts.state.tabs.firstIndex(where: { $0.id == target }) else { return }
                withAnimation { contexts.move(source, by: to - from) }
            }
        }
        return true
    }
}

private extension View {
    /// Inactive chips are plain interactive glass; the active one is tinted with the accent
    /// wash, so pastel accents use their pastel. Increased contrast adds a hairline border.
    func chipGlass(isActive: Bool, colors: ReaderColors, increasedContrast: Bool) -> some View {
        glassEffect(isActive ? .regular.tint(colors.accentWash).interactive() : .regular.interactive(), in: .capsule)
            .overlay {
                if increasedContrast { Capsule().strokeBorder(colors.border, lineWidth: 1) }
            }
    }
}

/// "Closed 罗马书 8" with Undo, for five seconds, where the reader's notices show. The reader
/// notice takes no taps, so this is its tappable variant, built as the More tab's undo bar:
/// system glass, a 44 pt Undo button.
struct StudyTabsUndoBar: View {
    let notice: ReadingContexts.UndoNotice
    @Environment(AppModel.self) private var model
    @Environment(ReadingContexts.self) private var contexts
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack {
            Text(notice.text)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
            Spacer(minLength: 16)
            Button("Undo") { withAnimation { model.perform(.undo) } }
                .fontWeight(.semibold)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityIdentifier("studyTabs.undo")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 2)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 16)
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        .task(id: notice.id) {
            AccessibilityNotification.Announcement(notice.text).post()
            // A new close cancels this wait and starts its own; a cancelled wait expires nothing.
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            withAnimation(.easeOut(duration: 0.25)) { contexts.expire(notice) }
        }
        // The undo is for the change just made; it does not wait for a later visit.
        .onDisappear { contexts.expire(notice) }
    }
}
