import LookupKit
import AIKit
import DictionaryKit
import LibraryKit
import SettingsKit
import SwiftUI
import UIKit
import WordAudioKit

/// Which screen hosts the sheet. The reader and the Listen transcript share one
/// `LookupModel`, and both stay alive in the tab view, so each presents only its own words.
enum DefinitionSheetHost {
    case reader
    case transcript

    func hosts(_ word: WordSelection?) -> Bool {
        switch self {
        case .reader: word?.verse != nil
        case .transcript: word?.transcriptPassage != nil
        }
    }
}

extension View {
    /// Presents the definition sheet for the selected word. The sheet rests low with the
    /// text still live behind it, so the next word is one tap away.
    func definitionSheet(_ lookup: LookupModel, host: DefinitionSheetHost = .reader) -> some View {
        modifier(DefinitionSheetPresenter(lookup: lookup, host: host))
    }
}

private struct DefinitionSheetPresenter: ViewModifier {
    let lookup: LookupModel
    let host: DefinitionSheetHost
    @Environment(AppModel.self) private var model
    @State private var detent = DefinitionSheet.resting

    private var isPresented: Binding<Bool> {
        Binding(get: { lookup.isPresented && host.hosts(lookup.selection) },
                set: { if host.hosts(lookup.selection) { lookup.isPresented = $0 } })
    }

    func body(content: Content) -> some View {
        content.sheet(isPresented: isPresented, onDismiss: {
            detent = DefinitionSheet.resting
            model.wordAudio.stop()
            lookup.sheetDismissed()
        }) {
            DefinitionSheet(lookup: lookup)
                .presentationDetents([DefinitionSheet.resting, .large], selection: $detent)
                .presentationBackgroundInteraction(.enabled(upThrough: DefinitionSheet.resting))
                .presentationContentInteraction(.scrolls)
                .presentationDragIndicator(.visible)
                .sheetAppearance()
                // Where the sheet starts, so a held word's card stays above it.
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { lookup.sheetTop = $0 }
                // The reader behind stays live, so it can be popped while the sheet is up,
                // taking the handlers below with it. The sheet stops the word itself too.
                .onDisappear { model.wordAudio.stop() }
        }
        // A word stops speaking when another is chosen or the sheet closes.
        .onChange(of: lookup.selection) { model.wordAudio.stop() }
        .onChange(of: lookup.isPresented) { if !lookup.isPresented { model.wordAudio.stop() } }
    }
}

/// The selected word: characters in copybook squares, the reading, frequency, numbered
/// meanings, other readings, the verse it came from with Save verse (or the transcript
/// passage, which has no Save verse and no word stepping), and links to other
/// dictionaries, the Characters section and, with AI Powered features on, the Images and AI sections,
/// with a pronounce button beside the reading. Mirrors the Flutter definition panel. The
/// section picker appears once there are two sections.
struct DefinitionSheet: View {
    static let resting = PresentationDetent.fraction(0.45)

    let lookup: LookupModel
    @Environment(\.readerColors) private var colors
    @Environment(\.readerSettings) private var settings
    @Environment(\.readerTypeface) private var typeface
    @ScaledMetric(relativeTo: .title) private var cellSize = 40.0
    @ScaledMetric(relativeTo: .body) private var contextSize = 16.0

    var body: some View {
        if let selection = lookup.selection {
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

    // MARK: Header

    private func header(_ selection: WordSelection) -> some View {
        let definition = selection.entry.map { WordDefinition(entry: $0, selectedText: selection.text, inBible: selection.inBible) }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                glyphs(selection.text)
                Spacer(minLength: 8)
                // Stepping walks the reader's chapter; a transcript has none to walk.
                if selection.verse != nil {
                    stepButton("chevron.left", "Previous word", enabled: lookup.canSelectPrevious, action: lookup.selectPrevious)
                    stepButton("chevron.right", "Next word", enabled: lookup.canSelectNext, action: lookup.selectNext)
                }
                Button {
                    lookup.isPresented = false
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
                // The reading has its own line so long pinyin never wraps beside the
                // characters; frequency drops beneath it when both will not fit.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        readingLine(definition.reading, for: selection.text)
                        Spacer(minLength: 12)
                        frequency(definition.frequency)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        readingLine(definition.reading, for: selection.text)
                        frequency(definition.frequency)
                    }
                }
            }
        }
    }

    /// Up to four characters in copybook squares, as in Flutter; longer words as plain text.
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

    /// The reading with the pronounce button after it, as Flutter places it.
    private func readingLine(_ reading: String, for word: String) -> some View {
        HStack(spacing: 2) {
            self.reading(reading, for: word)
            PronounceButton(word: word)
        }
    }

    /// The reading, each syllable in its tone colour when tone colouring is on.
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

    // MARK: Content

    /// One case and one view per section.
    @ViewBuilder private func content(_ selection: WordSelection) -> some View {
        switch lookup.sections.active {
        case .meaning: meaning(selection)
        case .characters: CharactersSection(selection: selection, lookup: lookup)
        case .images: ImagesSection(selection: selection, lookup: lookup)
        case .ai: AISection(selection: selection, lookup: lookup)
        }
    }

    /// Flutter's section strip as a stock segmented control, above the one scroll.
    private var sectionPicker: some View {
        Picker("Section", selection: Binding(get: { lookup.sections.active }, set: lookup.selectSection)) {
            ForEach(lookup.sections.available, id: \.self) { section in
                Text(section.title).tag(section)
            }
        }
        .pickerStyle(.segmented)
    }

    /// Meanings, then the verse, then External sources, in Flutter's order.
    private func meaning(_ selection: WordSelection) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let entry = selection.entry {
                let definition = WordDefinition(entry: entry, selectedText: selection.text, inBible: selection.inBible)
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
            // Flutter's note while AI is off; with it on, the AI section is in the picker.
            if !lookup.ai.settings.premiumEnabled {
                Text(AIReadiness.meaningSectionHint)
                    .font(.footnote)
                    .foregroundStyle(colors.muted)
                    .padding(.top, 20)
            }
        }
    }

    /// The calm state for a character with no entry, or for lookup without a dictionary.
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

    /// Section labels share the Settings section style; a reading keeps its case.
    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .tracking(0.8)
            .foregroundStyle(colors.muted)
            .accessibilityAddTraits(.isHeader)
    }

    /// The verse, or the transcript passage, with the selected word marked the way the
    /// reader marks it.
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
            // Save verse sits in the heading row, as in Flutter, and saves the same record
            // the reader's hold menu does. A transcript passage has no verse to save.
            HStack(spacing: 8) {
                heading(selection.contextHeading)
                Spacer(minLength: 0)
                if let verse = selection.verse {
                    SaveVerseButton(verse: ReaderVerse(reference: LibraryReference(verse), text: selection.context))
                }
            }
            // The heading alone is short; keep the row the Save verse row's height so the
            // passage sits where the verse would.
            .frame(minHeight: 44)
            Text(text)
                .font(typeface.font(size: contextSize))
                .lineSpacing(contextSize * 0.6)
                .textSelection(.enabled)
        }
        .padding(.top, 20)
    }

    /// Pleco, Wiktionary and MDBG for the selected text, listed under Meaning as Flutter does.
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

/// Speaks the word with the chosen Mandarin voice. Tapping it while it plays stops it; Flutter
/// disabled it instead. A failure is an alert with Flutter's message, and with no voice
/// installed that message says where to download one. Flutter sent a failure to its audio
/// section; the Swift sheet has none, so the guidance comes to the button instead.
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

/// Saves or removes the verse through the same owner as the reader's hold menu, so the
/// reader's bookmark and this button always agree. Flutter's wording: "Save verse", then
/// "Saved". The label change is the confirmation, as in Flutter; the reader's notice bar
/// would be hidden behind the sheet.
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
        // The heading beside it wraps first at large text sizes; this label never truncates.
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityHint(isSaved ? "Removes the verse from Saved Verses" : "Adds the verse to Saved Verses")
        .alert("Saved verses could not be changed", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        }
    }
}

/// One External sources row: the name, the site (or "Open in Pleco"), and an arrow. Web
/// pages open in the app's Safari sheet, over the definition sheet; Pleco opens the Pleco app.
/// It falls back from Pleco to MDBG as Flutter's `_launch` does, and MDBG then opens in the app.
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
