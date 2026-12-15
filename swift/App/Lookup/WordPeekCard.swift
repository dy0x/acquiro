import LookupKit
import DictionaryKit
import SettingsKit
import SwiftUI

struct WordPeekLayer: View {
    let lookup: LookupModel
    let bottomReserve: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.definitionPresentation) private var presentation

    var body: some View {
        GeometryReader { proxy in
            if let word = lookup.peekWord, let definition = lookup.peekDefinition {
                let frame = proxy.frame(in: .global)
                let touch = CGPoint(x: lookup.peekLocation.x - frame.minX, y: lookup.peekLocation.y - frame.minY)
                // Only a bottom sheet covers the page. The side panel sits beside this layer, which
                // the panel narrows, so the card stays on the page without it.
                let sheetTop = lookup.session.isPresented && presentation == .bottomSheet
                    ? lookup.sheetTop.map { $0 - frame.minY } : nil
                let bottom = min(proxy.size.height - bottomReserve, sheetTop ?? .infinity)
                let area = CGRect(x: 0, y: 0, width: proxy.size.width, height: max(0, bottom))
                let placement = PeekCardPlacement(touch: touch, in: area)
                let edge = Alignment(horizontal: .center, vertical: placement.isAbove ? .bottom : .top)
                let anchor = UnitPoint(x: placement.frame.midX / max(proxy.size.width, 1),
                                       y: (placement.isAbove ? placement.frame.maxY : placement.frame.minY) / max(proxy.size.height, 1))
                WordPeekCard(word: word, definition: definition)
                    .equatable()
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .frame(width: placement.frame.width, height: placement.frame.height, alignment: edge)
                    .position(x: placement.frame.midX, y: placement.frame.midY)
                    .transition(.asymmetric(
                        insertion: reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.85, anchor: anchor)),
                        removal: .identity))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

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
