import BibleKit
import LibraryKit
import SettingsKit
import SwiftUI

extension AppModel {
    /// Switches the reader to `id` (nil: Reading) with a 0.2 s crossfade instead of paging
    /// across the Bible. An open definition closes first, as the passage picker does. The
    /// crossfade stays under Reduce Motion: it is a fade, not motion.
    func switchContext(to id: StudyTab.ID?) {
        guard id != studyTabs.active else { return }
        crossfade { [weak self] in self?.selectContext(id) }
    }

    /// Runs a change that moves the reader to another context behind a crossfade.
    func crossfade(_ change: @escaping @MainActor () -> Void) {
        lookup.dismiss { [weak self] in
            guard let self else { return }
            withAnimation(.easeOut(duration: 0.1)) { readerFaded = true } completion: { [weak self] in
                guard let self else { return }
                change()
                // A short pause lets the restored page scroll to its anchor before it shows.
                withAnimation(.easeIn(duration: 0.1).delay(0.08)) { readerFaded = false }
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
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Namespace private var glass
    @ScaledMetric(relativeTo: .subheadline) private var labelSize = 15.0
    @ScaledMetric(relativeTo: .subheadline) private var chipHeight = 36.0

    private var rowHeight: CGFloat { max(44, chipHeight + 8) }

    var body: some View {
        let tabs = model.studyTabs.tabs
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
        .sensoryFeedback(.selection, trigger: model.studyTabs.active)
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
            .onAppear { proxy.scrollTo(chipID(model.studyTabs.active)) }
            .onChange(of: model.studyTabs.active) { _, active in
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(chipID(active)) }
            }
        }
    }

    private func chipID(_ tab: StudyTab.ID?) -> String { tab.map { "tab-\($0.uuidString)" } ?? "reading" }

    @ViewBuilder private func chips(readingLabelled: Bool) -> some View {
        readingChip(labelled: readingLabelled)
        ForEach(Array(model.studyTabs.tabs.enumerated()), id: \.element.id) { index, tab in
            tabChip(tab, index: index)
        }
    }

    // MARK: Chips

    private func readingChip(labelled: Bool) -> some View {
        let isActive = model.studyTabs.active == nil
        let place = model.readingPlace
        return Button { model.switchContext(to: nil) } label: {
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
            if !model.studyTabs.tabs.isEmpty {
                Button("Close All Tabs", systemImage: "xmark", role: .destructive) {
                    withAnimation { model.closeAllTabsWithFade() }
                }
            }
        }
        .accessibilityLabel(place.map { "Reading, \($0.englishTitle)" } ?? "Reading")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier("studyTab.reading")
        .id(chipID(nil))
    }

    private func tabChip(_ tab: StudyTab, index: Int) -> some View {
        let isActive = model.studyTabs.active == tab.id
        let count = model.studyTabs.tabs.count
        return Button {
            // Tapping the active chip does nothing; its close button is the only action on it.
            if !isActive { model.switchContext(to: tab.id) }
        } label: {
            HStack(spacing: 0) {
                chipLabel(tab.place)
                    .padding(.leading, 14)
                    .padding(.trailing, isActive ? 0 : 14)
                // Room for the close button's 44 pt zone, inside the chip.
                if isActive { Color.clear.frame(width: 44, height: 1) }
            }
            .foregroundStyle(isActive ? colors.accent : colors.text)
            .frame(height: chipHeight)
            .chipGlass(isActive: isActive, colors: colors, increasedContrast: contrast == .increased)
            .glassEffectID(tab.id, in: glass)
            .frame(height: rowHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .trailing) {
            if isActive { closeButton(tab) }
        }
        .contextMenu {
            Button("Close Tab", systemImage: "xmark") { withAnimation { model.closeTabWithFade(tab.id) } }
            Button("Move Left", systemImage: "arrow.left") { withAnimation { model.studyTabs.move(tab.id, by: -1) } }
                .disabled(index == 0)
            Button("Move Right", systemImage: "arrow.right") { withAnimation { model.studyTabs.move(tab.id, by: 1) } }
                .disabled(index == count - 1)
        } preview: {
            TabPreview(place: tab.place, library: library)
        }
        .accessibilityLabel("\(tab.place.englishTitle), tab")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier("studyTab.\(index)")
        .id(chipID(tab.id))
    }

    /// `xmark` at 10 pt bold in a 20 pt circle of the accent at 16%, owning a 44 pt zone.
    private func closeButton(_ tab: StudyTab) -> some View {
        Button { withAnimation { model.closeTabWithFade(tab.id) } } label: {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(colors.accent)
                .frame(width: 20, height: 20)
                .background(colors.accent.opacity(0.16), in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close \(tab.place.englishTitle) tab")
        .accessibilityIdentifier("studyTab.close")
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
        let state = model.studyTabs
        let activePlace = state.active == nil ? model.readingPlace : state.state.activePlace
        return Menu {
            Button { model.switchContext(to: nil) } label: {
                if state.active == nil { Image(systemName: "checkmark") }
                Text(model.readingPlace?.chineseTitle ?? "Reading")
                Text("Reading")
            }
            Divider()
            ForEach(state.tabs) { tab in
                Button { model.switchContext(to: tab.id) } label: {
                    if state.active == tab.id { Image(systemName: "checkmark") }
                    Text(tab.place.chineseTitle)
                    Text(tab.place.englishTitle)
                }
            }
            if let active = state.active {
                Divider()
                Button("Close Tab", systemImage: "xmark", role: .destructive) { withAnimation { model.closeTabWithFade(active) } }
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

extension AppModel {
    /// Closes a tab; closing the active one fades to Reading.
    func closeTabWithFade(_ id: StudyTab.ID) {
        if studyTabs.active == id { crossfade { [weak self] in self?.closeTab(id) } } else { closeTab(id) }
    }

    func closeAllTabsWithFade() {
        if studyTabs.active != nil { crossfade { [weak self] in self?.closeAllTabs() } } else { closeAllTabs() }
    }

    func undoTabChangeWithFade() {
        if studyTabs.undoChangesActive { crossfade { [weak self] in self?.undoTabChange() } } else { undoTabChange() }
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

/// A chip's hold preview: the tab's reference and its top verse, as the verse menu's preview.
private struct TabPreview: View {
    let place: ReaderPlace
    let library: Library
    @Environment(\.readerColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(place.chapter == nil ? place.chineseTitle : "\(place.chineseTitle):\(place.verse)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.muted)
            if let text = verseText {
                Text(text.count > 120 ? "\(text.prefix(119))…" : text)
                    .font(.body)
                    .foregroundStyle(colors.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(width: 320, alignment: .leading)
        .background(colors.background)
    }

    private var verseText: String? {
        guard let book = place.book, let number = place.chapter,
              let reference = library.chinese.chapterReference(book: book, number: number) else { return nil }
        return library.chinese.chapter(reference)?.verses.first { $0.reference.number == place.verse }?.text
    }
}

/// "Closed 罗马书 8" with Undo, for five seconds, where the reader's notices show. The reader
/// notice takes no taps, so this is its tappable variant, built as the More tab's undo bar:
/// system glass, a 44 pt Undo button.
struct StudyTabsUndoBar: View {
    let notice: StudyTabsModel.UndoNotice
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack {
            Text(notice.text)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
            Spacer(minLength: 16)
            Button("Undo") { withAnimation { model.undoTabChangeWithFade() } }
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
            withAnimation(.easeOut(duration: 0.25)) { model.studyTabs.expire(notice) }
        }
        // The undo is for the change just made; it does not wait for a later visit.
        .onDisappear { model.studyTabs.expire(notice) }
    }
}
