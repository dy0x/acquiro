import DictionaryKit
import SettingsKit
import SwiftUI

extension View {
    /// Presents the definition sheet for the reader's selected word. The sheet rests low
    /// with the reader still live behind it, so the next word is one tap away.
    func definitionSheet(_ lookup: LookupModel) -> some View {
        modifier(DefinitionSheetPresenter(lookup: lookup))
    }
}

private struct DefinitionSheetPresenter: ViewModifier {
    @Bindable var lookup: LookupModel
    @State private var detent = DefinitionSheet.resting

    func body(content: Content) -> some View {
        content.sheet(isPresented: $lookup.isPresented, onDismiss: {
            detent = DefinitionSheet.resting
            lookup.sheetDismissed()
        }) {
            DefinitionSheet(lookup: lookup)
                .presentationDetents([DefinitionSheet.resting, .large], selection: $detent)
                .presentationBackgroundInteraction(.enabled(upThrough: DefinitionSheet.resting))
                .presentationContentInteraction(.scrolls)
                .presentationDragIndicator(.visible)
                .sheetAppearance()
        }
    }
}

/// The selected word: characters in copybook squares, the reading, frequency, numbered
/// meanings, other readings and the verse it came from. Mirrors the Flutter definition
/// panel's Meaning section; audio, AI and the other sections arrive in later milestones.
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
        let definition = selection.entry.map { WordDefinition(entry: $0, selectedText: selection.text, inBible: true) }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                glyphs(selection.text)
                Spacer(minLength: 8)
                stepButton("chevron.left", "Previous word", enabled: lookup.canSelectPrevious, action: lookup.selectPrevious)
                stepButton("chevron.right", "Next word", enabled: lookup.canSelectNext, action: lookup.selectNext)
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
                        reading(definition.reading, for: selection.text)
                        Spacer(minLength: 12)
                        frequency(definition.frequency)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        reading(definition.reading, for: selection.text)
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

    @ViewBuilder private func content(_ selection: WordSelection) -> some View {
        if let entry = selection.entry {
            let definition = WordDefinition(entry: entry, selectedText: selection.text, inBible: true)
            VStack(alignment: .leading, spacing: 0) {
                senses(definition.glosses)
                ForEach(Array(definition.alternatives.enumerated()), id: \.offset) { _, alternative in
                    heading(alternative.heading)
                        .padding(.top, 12)
                        .padding(.bottom, 8)
                    senses(alternative.glosses)
                }
                verseContext(selection)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                missing
                verseContext(selection)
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

    /// The verse with the selected word marked the way the reader marks it.
    private func verseContext(_ selection: WordSelection) -> some View {
        var text = AttributedString(selection.verseText)
        let utf16 = selection.verseText.utf16
        if selection.range.upperBound <= utf16.count,
           let start = String.Index(utf16.index(utf16.startIndex, offsetBy: selection.range.lowerBound), within: selection.verseText),
           let end = String.Index(utf16.index(utf16.startIndex, offsetBy: selection.range.upperBound), within: selection.verseText),
           let lower = AttributedString.Index(start, within: text),
           let upper = AttributedString.Index(end, within: text) {
            text[lower..<upper].backgroundColor = colors.accentWash
            text[lower..<upper].underlineStyle = Text.LineStyle(pattern: .solid, color: colors.accent)
            text[lower..<upper].inlinePresentationIntent = .stronglyEmphasized
        }
        return VStack(alignment: .leading, spacing: 4) {
            heading("VERSE CONTEXT")
            Text(text)
                .font(typeface.font(size: contextSize))
                .lineSpacing(contextSize * 0.6)
                .textSelection(.enabled)
        }
        .padding(.top, 20)
    }
}
