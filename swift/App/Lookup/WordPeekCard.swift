import LookupKit
import DictionaryKit
import SettingsKit
import SwiftUI

/// The layer over the reader that holds the floating card for a held word. It takes no
/// touches; the finger belongs to the verse it is holding. A custom surface because the
/// card follows the finger, which no system popover does; Flutter's `WordDefinitionOverlay`.
///
/// The layer is laid out inside the reader's safe area (it does not ignore it), so its
/// own bounds already exclude the status bar, the navigation bar and the tab bar. The
/// card's area also stops above the chapter buttons and above the definition sheet.
struct WordPeekLayer: View {
    let lookup: LookupModel
    /// Height kept clear at the bottom for the chapter buttons while they show.
    let bottomReserve: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            if let word = lookup.peekWord, let definition = lookup.peekDefinition {
                let frame = proxy.frame(in: .global)
                let touch = CGPoint(x: lookup.peekLocation.x - frame.minX, y: lookup.peekLocation.y - frame.minY)
                let sheetTop = lookup.isPresented ? lookup.sheetTop.map { $0 - frame.minY } : nil
                let bottom = min(proxy.size.height - bottomReserve, sheetTop ?? .infinity)
                let area = CGRect(x: 0, y: 0, width: proxy.size.width, height: max(0, bottom))
                let placement = PeekCardPlacement(touch: touch, in: area)
                // The card hugs its content and sits on the finger's side of its slot.
                let edge = Alignment(horizontal: .center, vertical: placement.isAbove ? .bottom : .top)
                // It grows out of the edge nearest the finger.
                let anchor = UnitPoint(x: placement.frame.midX / max(proxy.size.width, 1),
                                       y: (placement.isAbove ? placement.frame.maxY : placement.frame.minY) / max(proxy.size.height, 1))
                WordPeekCard(word: word, definition: definition)
                    // Moving the finger re-runs this layer, not the card's body.
                    .equatable()
                    // At the largest sizes the header alone would fill the 220-point card.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .frame(width: placement.frame.width, height: placement.frame.height, alignment: edge)
                    .position(x: placement.frame.midX, y: placement.frame.midY)
                    // The entrance is animated by the hold (180 ms ease-out); lifting the
                    // finger removes the card at once.
                    .transition(.asymmetric(
                        insertion: reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.85, anchor: anchor)),
                        removal: .identity))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A held word's short definition: the word in the reader font (tone-coloured when Tone
/// colouring is on), its reading, one frequency pill per source, then the numbered
/// meanings, as Flutter's `_DefinitionCard`. The sheet shows the rest. Meanings scroll
/// under a fade when they do not fit the card's 220 points.
struct WordPeekCard: View, Equatable {
    let word: WordSelection
    let definition: WordDefinition
    @Environment(\.readerColors) private var colors
    @Environment(\.readerSettings) private var settings
    @Environment(\.readerTypeface) private var typeface
    @ScaledMetric(relativeTo: .title2) private var wordSize = 22.0
    @ScaledMetric(relativeTo: .footnote) private var readingSize = 13.0
    @ScaledMetric(relativeTo: .caption2) private var pillSize = 11.0
    @ScaledMetric(relativeTo: .caption) private var numberSize = 12.0
    @ScaledMetric(relativeTo: .subheadline) private var meaningSize = 15.0

    nonisolated static func == (lhs: WordPeekCard, rhs: WordPeekCard) -> Bool {
        lhs.word == rhs.word && lhs.definition == rhs.definition
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 8)
            Divider().overlay(colors.divider)
            ViewThatFits(in: .vertical) {
                meanings
                ScrollView { meanings }
                    .scrollIndicators(.hidden)
                    .mask {
                        LinearGradient(stops: [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(colors.text)
        .background(surface, in: .rect(cornerRadius: 12))
        .clipShape(.rect(cornerRadius: 12))
        .shadow(color: .black.opacity(colors.isDark ? 0.45 : 0.16), radius: 12, y: 4)
    }

    /// The theme's surface, lifted a little on dark pages where a shadow cannot show
    /// (Black's surface is almost its page), as iOS lifts elevated dark backgrounds.
    private var surface: Color {
        colors.isDark ? colors.surface.mix(with: colors.text, by: 0.08) : colors.surface
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) {
                title
                Spacer(minLength: 0)
                HStack(spacing: 6) { pills }
            }
            HStack(alignment: .top, spacing: 12) {
                title
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) { pills }
            }
            VStack(alignment: .leading, spacing: 6) {
                title
                HStack(spacing: 6) { pills }
            }
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 1) {
            wordText
                .font(typeface.font(size: wordSize))
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !definition.reading.isEmpty {
                Text(definition.reading)
                    .font(.system(size: readingSize))
                    .foregroundStyle(colors.muted)
                    .lineLimit(2)
            }
        }
    }

    /// Each character in its syllable's tone colour, as Flutter's `chineseToneSpan`; plain
    /// when tone colouring is off or the reading does not split one syllable per character.
    private var wordText: Text {
        let characters = Array(word.text.unicodeScalars)
        guard settings.toneColoring,
              let syllables = ChinesePinyin.syllables(for: definition.reading, characterCount: characters.count),
              syllables.count == characters.count else { return Text(word.text) }
        var text = AttributedString()
        for (character, syllable) in zip(characters, syllables) {
            var part = AttributedString(String(character))
            if let tone = ToneColors.color(tone: syllable.tone, onDarkPage: colors.isDark) {
                part.foregroundColor = Color(tone)
            }
            text += part
        }
        return Text(text)
    }

    @ViewBuilder private var pills: some View {
        ForEach(definition.frequencies, id: \.self) { label in
            Text(label)
                .font(.system(size: pillSize, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(colors.muted)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(colors.highlight, in: .rect(cornerRadius: 6))
        }
    }

    private var meanings: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(definition.glosses.enumerated()), id: \.offset) { index, gloss in
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("\(index + 1).")
                        .font(.system(size: numberSize))
                        .monospacedDigit()
                        .foregroundStyle(colors.muted)
                        .frame(minWidth: 20, alignment: .leading)
                    Text(gloss)
                        .font(.system(size: meaningSize))
                        .lineSpacing(meaningSize * 0.25)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }
}
