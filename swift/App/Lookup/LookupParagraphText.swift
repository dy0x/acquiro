import BibleKit
import DictionaryKit
import LibraryKit
import SettingsKit
import SwiftUI

/// Several verses as running Chinese text, with the verse layout's lookup: tap a word for
/// the definition sheet, hold one for its card. Each tap or hold is given to the verse it
/// lands in, so the selection, its context and Save verse are that verse's, as in Flutter's
/// `ParagraphView`. Verses are segmented once each, off the main actor, and draw plain
/// until then. Segmented words are kept by verse, never by place in the block, so a block
/// cut differently at another text size cannot read another verse's words.
struct LookupParagraphText: View {
    let block: ParagraphBlock
    let pointSize: CGFloat
    let lineHeight: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(\.lookupChapter) private var chapter
    @Environment(\.readerColors) private var colors
    @Environment(\.readerSettings) private var settings
    @Environment(\.readerTypeface) private var typeface
    /// Each verse's words, by its reference.
    @State private var segmented: [VerseReference: SegmentedText] = [:]
    @State private var probe = ChineseTextProbe()

    var body: some View {
        let lookup = model.lookup
        let marked = lookup.peekWord ?? lookup.selection
        let highlight = marked.flatMap { word in
            word.verse.flatMap(block.index(of:)).map { block.range(word.range, inVerse: $0) }
        }
        ChineseVerseText(
            text: block.text, pointSize: pointSize, lineHeight: lineHeight, color: colors.uiText, typeface: typeface,
            numbers: block.verses.indices.map { index in
                // A saved verse's number takes the accent, as the verse layout's saved mark does.
                let saved = model.savedVerses.isSaved(LibraryReference(block.verses[index].reference))
                return VerseNumberRun(range: block.numberRanges[index], color: UIColor(saved ? colors.accent : colors.verseNumber))
            },
            decoration: ChineseTextDecoration(
                pinyin: block.verses.indices.flatMap { index in
                    (segmented[block.verses[index].reference]?.pinyin ?? []).map { $0.shifted(by: block.textOffsets[index]) }
                },
                showPinyin: settings.showPinyin,
                toneColors: settings.toneColoring,
                darkPage: colors.isDark,
                pinyinColor: UIColor(colors.muted),
                highlight: highlight,
                accent: UIColor(colors.accent),
                accentWash: colors.uiAccentWash,
                searchMatches: searchMatches,
                searchColor: UIColor(colors.searchHighlight)),
            probe: probe,
            hold: WordHoldTarget(lookup: lookup) { [segmented, block] view, point in
                guard let index = view.nearestCharacterIndex(at: point).flatMap(block.verseIndex(at:)) else { return nil }
                return lookup.heldWord(at: point, in: view, verse: block.verses[index],
                                       segmented: segmented[block.verses[index].reference],
                                       offset: block.textOffsets[index])
            })
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { tap in
            guard !lookup.holdConsumesTap else { return }
            guard let view = probe.view,
                  let index = view.nearestCharacterIndex(at: tap.location).flatMap(block.verseIndex(at:)) else {
                lookup.dismissIfPresented()
                return
            }
            _ = lookup.tap(tap.location, in: view, verse: block.verses[index], chapter: chapter,
                           segmented: segmented[block.verses[index].reference], offset: block.textOffsets[index])
        })
        .task(id: SegmentationKey(ready: lookup.isReady, block: block.id)) {
            let missing = block.verses.filter { segmented[$0.reference] == nil }
            guard lookup.isReady, !missing.isEmpty else { return }
            var result = segmented
            for verse in missing {
                result[verse.reference] = await lookup.segmented(verse)
            }
            // A result for a block that has since changed is dropped.
            guard !Task.isCancelled else { return }
            // One update, so pinyin and tone colours lay the text out once.
            segmented = result
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue(block.verses.map(\.text).joined())
        .accessibilityActions {
            ForEach(block.verses.indices, id: \.self) { verseIndex in
                if let words = segmented[block.verses[verseIndex].reference] {
                    ForEach(words.tokens.indices.filter { words.tokens[$0].entry != nil }, id: \.self) { token in
                        Button("Look up \(words.substring(words.tokens[token].wordRange))") {
                            lookup.lookUp(token: token, in: block.verses[verseIndex], chapter: chapter, segmented: words)
                        }
                    }
                }
            }
        }
    }

    /// The search match opened here, moved to its place in the block's text.
    private var searchMatches: [Range<Int>] {
        guard let scope = model.searchScope, let index = block.index(of: scope.verse) else { return [] }
        let verse = block.verses[index]
        return scope.ranges(in: verse.text, of: verse.reference).map { block.range($0, inVerse: index) }
    }

    private struct SegmentationKey: Equatable {
        let ready: Bool
        let block: ClosedRange<Int>
    }

    private var accessibilityTitle: String {
        let first = block.verses.first?.reference.number ?? 0
        let last = block.verses.last?.reference.number ?? 0
        return first == last ? "Verse \(first)" : "Verses \(first) to \(last)"
    }
}
