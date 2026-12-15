import LookupKit
import AIKit
import DictionaryKit
import LibraryKit
import SettingsKit
import SwiftUI
import UIKit
import WordAudioKit

extension View {
    /// Shows the definition for words whose source this host shows: a side panel beside the page
    /// at regular width, on the edge chosen in Reader settings, and a bottom sheet at compact width
    /// (`ReaderLayout.definition`). The host's content reads which through `\.definitionPresentation`.
    func definitionSheet(_ lookup: LookupModel, host: WordLookupHost) -> some View {
        modifier(DefinitionSheetPresenter(lookup: lookup, host: host))
    }

    /// A sheet over reading text: the definition closes first, and taps, holds and steps do
    /// nothing while the sheet is open.
    func sheet<Sheet: View>(coveringLookup isPresented: Binding<Bool>,
                            @ViewBuilder content: @escaping () -> Sheet) -> some View {
        modifier(LookupCoveringSheet(requested: isPresented, sheet: content))
    }
}

extension EnvironmentValues {
    /// How the host around this view shows the definition. Compact width, and any view outside a
    /// host, is the bottom sheet.
    @Entry var definitionPresentation = ReaderLayout.Definition.bottomSheet
}

/// One word, one definition: the host shows it in a bottom sheet or a side panel, never both. The
/// right-hand panel is the stock inspector; the inspector is trailing only, so the left-hand panel
/// is a column of its own before the host's content, which keeps its place in the view tree.
/// Rotation or a Split View resize that crosses between compact and regular width moves the open
/// word from one to the other; the one that stops showing it reports closing, which the session
/// ignores while the word is still open (`WordLookupSession.sheetClosed(by:)`).
private struct DefinitionSheetPresenter: ViewModifier {
    let lookup: LookupModel
    let host: WordLookupHost
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.readerColors) private var colors
    @State private var detent = DefinitionSheet.resting
    /// The host's content width, which the open panel narrows; nil until it is first measured.
    @State private var contentWidth: CGFloat?
    /// Whether the panel is open, so its width is counted back into the window's.
    @State private var panelOpen = false

    private var presentation: ReaderLayout.Definition {
        ReaderLayout.definition(width: WidthClass(sizeClass), availableWidth: contentWidth.map(Double.init),
                                panelOpen: panelOpen)
    }

    private func isShown(as style: ReaderLayout.Definition) -> Bool {
        lookup.session.isPresented(in: host) && presentation == style
    }

    private var side: DictionarySide { model.settings.dictionarySide }

    /// Closing the sheet or panel dismisses the word only while it is the one showing it. A sheet or
    /// panel hidden because the window crossed between compact and regular width leaves the word
    /// open for the other.
    private func shown(as style: ReaderLayout.Definition) -> Binding<Bool> {
        Binding(get: { isShown(as: style) },
                set: { if !$0, presentation == style, lookup.session.isPresented(in: host) { lookup.session.dismiss() } })
    }

    /// The inspector shows the panel only on the right. Moving the panel to the left hides the
    /// inspector without closing the word.
    private var shownOnRight: Binding<Bool> {
        Binding(get: { isShown(as: .sidePanel) && side == .right },
                set: { if !$0, side == .right { shown(as: .sidePanel).wrappedValue = false } })
    }

    private var panel: some View {
        DefinitionSheet(lookup: lookup)
            .frame(maxHeight: .infinity, alignment: .top)
            .readerBackground(colors)
            .sheetAppearance()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { lookup.panelFrame = $0 }
            .onDisappear { lookup.panelFrame = nil }
    }

    /// The word whose pronunciation may be playing. Pronunciation stops when it changes or closes.
    private var shownWord: WordSelection? { lookup.session.isPresented ? lookup.session.selection : nil }

    func body(content: Content) -> some View {
        HStack(spacing: 0) {
            if isShown(as: .sidePanel), side == .left {
                panel
                    .frame(width: ReaderLayout.definitionPanelWidth)
                    .transition(.move(edge: .leading))
                Divider().overlay(colors.divider).ignoresSafeArea()
            }
            content
                .environment(\.definitionPresentation, presentation)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { contentWidth = $0 }
        }
        .animation(.easeOut(duration: 0.25), value: isShown(as: .sidePanel) && side == .left)
        .inspector(isPresented: shownOnRight) {
            panel.inspectorColumnWidth(ReaderLayout.definitionPanelWidth)
        }
        .onChange(of: isShown(as: .sidePanel)) { _, open in
            panelOpen = open
            if !open { lookup.sheetClosed(by: host) }
        }
        .sheet(isPresented: shown(as: .bottomSheet), onDismiss: {
            detent = DefinitionSheet.resting
            lookup.sheetClosed(by: host)
        }) {
            DefinitionSheet(lookup: lookup)
                .presentationDetents([DefinitionSheet.resting, .large], selection: $detent)
                .presentationBackgroundInteraction(.enabled(upThrough: DefinitionSheet.resting))
                .presentationContentInteraction(.scrolls)
                .presentationDragIndicator(.visible)
                .sheetAppearance()
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { lookup.sheetTop = $0 }
        }
        .onChange(of: shownWord) { model.wordAudio.stop() }
    }
}

private struct LookupCoveringSheet<Sheet: View>: ViewModifier {
    @Binding var requested: Bool
    let sheet: () -> Sheet
    @Environment(AppModel.self) private var model
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .onChange(of: requested) { _, requested in
                if requested { model.lookup.session.dismiss { shown = true } } else { shown = false }
            }
            .sheet(isPresented: $shown, onDismiss: { requested = false }, content: sheet)
            .onChange(of: shown) { _, shown in model.lookup.suspended = shown }
    }
}

struct DefinitionSheet: View {
    static let resting = PresentationDetent.fraction(0.45)

    let lookup: LookupModel
    @Environment(\.readerColors) private var colors
    @Environment(\.readerSettings) private var settings
    @Environment(\.readerTypeface) private var typeface
    @ScaledMetric(relativeTo: .title) private var cellSize = 40.0
    @ScaledMetric(relativeTo: .body) private var contextSize = 16.0

    var body: some View {
        if let selection = lookup.session.selection {
            VStack(alignment: .leading, spacing: 0) {
                header(selection)
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 12)
                if lookup.sections.showsPicker {
                    sectionPicker
                        .padding(.horizontal, 20)
                        .padding(.bottom, 12)
                }
                Divider().overlay(colors.divider)
                ScrollView {
                    content(selection)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                        .padding(.bottom, 24)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .foregroundStyle(colors.text)
            .sensoryFeedback(.selection, trigger: selection)
        }
    }

    private func header(_ selection: WordSelection) -> some View {
        let definition = selection.definition
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                glyphs(selection.text)
                Spacer(minLength: 8)
                if lookup.session.canStep {
                    stepButton("chevron.left", "Previous word", enabled: lookup.session.canSelectPrevious) { lookup.session.step(by: -1) }
                    stepButton("chevron.right", "Next word", enabled: lookup.session.canSelectNext) { lookup.session.step(by: 1) }
                }
                Button {
                    lookup.session.dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .padding(.leading, 6)
                .accessibilityLabel("Close definition")
            }
            if let definition {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        readingLine(definition, for: selection)
                        Spacer(minLength: 12)
                        frequency(definition.frequency)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        readingLine(definition, for: selection)
                        frequency(definition.frequency)
                    }
                }
            }
        }
    }

    @ViewBuilder private func glyphs(_ word: String) -> some View {
        let characters = word.map(String.init)
        if (1...4).contains(characters.count) {
            HStack(spacing: 4) {
                ForEach(Array(characters.enumerated()), id: \.offset) { _, character in
                    CopybookCell(character: character, size: min(cellSize, 64))
                }
            }
            .accessibilityElement()
            .accessibilityLabel(word)
            .accessibilityAddTraits(.isHeader)
        } else {
            Text(word)
                .font(typeface.font(size: 24))
                .fontWeight(.semibold)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func stepButton(_ symbol: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(enabled ? colors.text : colors.verseNumber.opacity(0.5))
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private func readingLine(_ definition: WordDefinition, for selection: WordSelection) -> some View {
        HStack(spacing: 2) {
            reading(definition.reading, for: selection.text)
            PronounceButton(word: selection.text)
            if let entry = selection.savedEntry {
                SaveWordButton(entry: entry, selection: selection)
            }
        }
    }

    private func reading(_ reading: String, for word: String) -> some View {
        let syllables = ChinesePinyin.syllables(for: reading, characterCount: word.unicodeScalars.count)
        var text = AttributedString()
        if let syllables {
            for syllable in syllables {
                var part = AttributedString(syllable.text)
                if settings.toneColoring, let tone = ToneColors.color(tone: syllable.tone, onDarkPage: colors.isDark) {
                    part.foregroundColor = Color(tone)
                }
                text += part
            }
        } else {
            text = AttributedString(reading)
        }
        return Text(text)
            .font(.title3.weight(.medium))
            .textSelection(.enabled)
            .accessibilityLabel("Pinyin \(reading)")
    }

    @ViewBuilder private func frequency(_ line: String) -> some View {
        if !line.isEmpty {
            Text(line)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(colors.muted)
                .accessibilityLabel("Frequency: \(line)")
        }
    }

    @ViewBuilder private func content(_ selection: WordSelection) -> some View {
        switch lookup.sections.active {
        case .meaning: meaning(selection)
        case .characters: CharactersSection(selection: selection, lookup: lookup)
        case .images: ImagesSection(selection: selection, lookup: lookup)
        case .ai: AISection(selection: selection, lookup: lookup)
        }
    }

    private var sectionPicker: some View {
        Picker("Section", selection: Binding(get: { lookup.sections.active }, set: lookup.selectSection)) {
            ForEach(lookup.sections.available, id: \.self) { section in
                Text(section.title).tag(section)
            }
        }
        .pickerStyle(.segmented)
    }

    private func meaning(_ selection: WordSelection) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let definition = selection.definition {
                senses(definition.glosses)
                ForEach(Array(definition.alternatives.enumerated()), id: \.offset) { _, alternative in
                    heading(alternative.heading)
                        .padding(.top, 12)
                        .padding(.bottom, 8)
                    senses(alternative.glosses)
                }
            } else {
                missing
            }
            verseContext(selection)
            externalSources(selection.text)
            if !lookup.ai.settings.premiumEnabled {
                Text(AIReadiness.meaningSectionHint)
                    .font(.footnote)
                    .foregroundStyle(colors.muted)
                    .padding(.top, 20)
            }
        }
    }

    @ViewBuilder private var missing: some View {
        let (title, detail): (String, String) = switch lookup.status {
        case .ready: ("No definition", "This character is not in the offline dictionary.")
        case .opening: ("Dictionary still opening", "Tap the word again in a moment.")
        case .unavailable(let reason): ("Dictionary unavailable", reason)
        }
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(colors.muted)
        }
        .accessibilityElement(children: .combine)
    }

    private func senses(_ glosses: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(glosses.enumerated()), id: \.offset) { index, gloss in
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("\(index + 1).")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(colors.muted)
                        .frame(minWidth: 26, alignment: .leading)
                    Text(gloss)
                        .font(.callout)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .tracking(0.8)
            .foregroundStyle(colors.muted)
            .accessibilityAddTraits(.isHeader)
    }

    private func verseContext(_ selection: WordSelection) -> some View {
        var text = AttributedString(selection.context)
        let utf16 = selection.context.utf16
        if selection.range.upperBound <= utf16.count,
           let start = String.Index(utf16.index(utf16.startIndex, offsetBy: selection.range.lowerBound), within: selection.context),
           let end = String.Index(utf16.index(utf16.startIndex, offsetBy: selection.range.upperBound), within: selection.context),
           let lower = AttributedString.Index(start, within: text),
           let upper = AttributedString.Index(end, within: text) {
            text[lower..<upper].backgroundColor = colors.accentWash
            text[lower..<upper].underlineStyle = Text.LineStyle(pattern: .solid, color: colors.accent)
            text[lower..<upper].inlinePresentationIntent = .stronglyEmphasized
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                heading(selection.contextHeading)
                Spacer(minLength: 0)
                if let verse = selection.verse {
                    SaveVerseButton(verse: ReaderVerse(reference: LibraryReference(verse), text: selection.context))
                }
            }
            .frame(minHeight: 44)
            Text(text)
                .font(typeface.font(size: contextSize))
                .lineSpacing(contextSize * 0.6)
                .textSelection(.enabled)
        }
        .padding(.top, 20)
    }

    @ViewBuilder private func externalSources(_ text: String) -> some View {
        let links = ExternalSourceLink.links(for: .chinese, selectedText: text)
        if !links.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                heading("EXTERNAL SOURCES")
                VStack(spacing: 0) {
                    ForEach(Array(links.enumerated()), id: \.element.label) { index, link in
                        if index > 0 { Divider().overlay(colors.divider) }
                        ExternalSourceRow(link: link)
                    }
                }
            }
            .padding(.top, 24)
        }
    }
}

private struct PronounceButton: View {
    let word: String
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors

    var body: some View {
        let audio = model.wordAudio
        let clip = WordAudioClip.word(word)
        let isPlaying = audio.playing == clip
        Button { audio.toggle(clip) } label: {
            Image(systemName: "speaker.wave.2")
                .font(.body)
                .symbolEffect(.variableColor.iterative, isActive: isPlaying)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(isPlaying ? colors.accent : colors.muted)
        .disabled(word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        .accessibilityLabel(isPlaying ? "Stop pronunciation" : "Play pronunciation")
        .alert(audio.failure?.alert.title ?? WordAudioText.title,
               isPresented: Binding(get: { audio.failure?.clip == clip }, set: { if !$0 { audio.dismissFailure() } }),
               presenting: audio.failure) { _ in
            Button("OK", role: .cancel) {}
        } message: { failure in
            Text(failure.alert.message)
        }
    }
}

private struct SaveVerseButton: View {
    let verse: ReaderVerse
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @State private var failed = false

    var body: some View {
        let isSaved = model.savedVerses.isSaved(verse.reference)
        Button {
            if model.savedVerses.toggle(verse) == nil { failed = true }
        } label: {
            Label {
                Text(isSaved ? "Saved" : "Save verse")
            } icon: {
                Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                    .foregroundStyle(isSaved ? colors.accent : colors.text)
                    .contentTransition(.symbolEffect(.replace))
            }
            .font(.subheadline)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(colors.text)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityHint(isSaved ? "Removes the verse from Saved Verses" : "Adds the verse to Saved Verses")
        .alert("Saved verses could not be changed", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        }
    }
}

/// Saves the word with this verse or transcript line. A filled star means the word is saved;
/// tapping it again from a new verse or line adds it, and from one already there changes nothing.
private struct SaveWordButton: View {
    let entry: SavedWordEntry
    let selection: WordSelection
    private var context: SavedWordContext { selection.savedContext }
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @State private var failure: SavedWordsModel.SaveOutcome?
    @State private var added = 0
    private var place: String { context.reference == nil ? "line" : "verse" }

    var body: some View {
        let saved = model.savedWords.word(for: entry)
        let here = saved.map(selection.isSaved(in:)) == true
        Button {
            guard !here else { return }
            switch model.savedWords.save(entry, from: context) {
            case .saved: added += 1
            case .alreadySaved: break
            case let outcome: failure = outcome
            }
        } label: {
            Image(systemName: saved == nil ? "star" : "star.fill")
                .font(.body)
                .foregroundStyle(saved == nil ? colors.muted : colors.accent)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: added)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .sensoryFeedback(.success, trigger: added)
        .accessibilityIdentifier("lookup.saveWord")
        .accessibilityLabel(saved == nil ? "Save word" : "Saved word")
        .accessibilityValue(here ? "Saved from this \(place)" : saved == nil ? "" : "Not yet saved from this \(place)")
        .accessibilityHint(saved == nil ? "Adds the word and this \(place) to Saved Words"
                           : here ? "" : "Adds this \(place) to the saved word")
        .alert("Word not saved", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
               presenting: failure) { _ in
            Button("OK", role: .cancel) {}
        } message: { outcome in
            Text(outcome == .failed(unreadable: true)
                 ? "Saved words could not be read, so nothing was changed. They are still stored on this iPhone."
                 : "Saved words could not be written. Try again.")
        }
    }
}

private struct ExternalSourceRow: View {
    let link: ExternalSourceLink
    @Environment(\.readerColors) private var colors
    @State private var page: BrowserPage?

    var body: some View {
        Button {
            Task {
                await link.open(canOpen: { ExternalSourceLink.opensInApp($0) || UIApplication.shared.canOpenURL($0) },
                                open: { url in
                                    // Only http(s) may reach SFSafariViewController; everything
                                    // else, Pleco's own address included, goes to the system.
                                    if ExternalSourceLink.opensInApp(url) {
                                        page = BrowserPage(url: url)
                                        return true
                                    }
                                    return await UIApplication.shared.open(url)
                                })
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(link.label)
                        .font(.callout)
                        .foregroundStyle(colors.text)
                    Text(link.displaySubtitle)
                        .font(.caption)
                        .foregroundStyle(colors.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right.square")
                    .font(.body)
                    .foregroundStyle(colors.muted)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .safariSheet($page)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isLink)
        .accessibilityHint(ExternalSourceLink.opensInApp(link.url) ? "Opens in a Safari window over Acquiro" : "Opens in the Pleco app, or MDBG in a Safari window")
    }
}
