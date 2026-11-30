import BibleKit
import LibraryKit
import LookupKit
import SettingsKit
import SwiftUI

struct LookupParagraphText: View {
    let block: ParagraphBlock
    let pointSize: CGFloat
    let lineHeight: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(\.lookupChapter) private var chapter
    @Environment(\.readerColors) private var colors
    @Environment(\.readerSettings) private var settings
    @Environment(\.readerTypeface) private var typeface
    @State private var probe = ChineseTextProbe()

    var body: some View {
        let lookup = model.lookup
        let verses = lookup.block(for: block.verses.indices.map { .verse(block.verses[$0], in: chapter, offset: block.textOffsets[$0]) })
        ChineseVerseText(
            text: block.text, pointSize: pointSize, lineHeight: lineHeight, color: colors.uiText, typeface: typeface,
            numbers: block.verses.indices.map { index in
                let saved = model.savedVerses.isSaved(LibraryReference(block.verses[index].reference))
                return VerseNumberRun(range: block.numberRanges[index], color: UIColor(saved ? colors.accent : colors.verseNumber))
            },
            decoration: ChineseTextDecoration(
                pinyin: verses.pinyin,
                showPinyin: settings.showPinyin,
                toneColors: settings.toneColoring,
                darkPage: colors.isDark,
                pinyinColor: UIColor(colors.muted),
                highlight: verses.highlight(of: lookup.markedWord),
                accent: UIColor(colors.accent),
                accentWash: colors.uiAccentWash,
                searchMatches: searchMatches,
                searchColor: UIColor(colors.searchHighlight)),
            probe: probe,
            hold: WordHoldTarget(lookup: lookup, block: verses))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue(block.verses.map(\.text).joined())
        .wordLookup(verses, probe: probe)
    }

    private var searchMatches: [Range<Int>] {
        guard let scope = model.reader?.searchScope, let index = block.index(of: scope.verse) else { return [] }
        let verse = block.verses[index]
        return scope.ranges(in: verse.text, of: verse.reference).map { block.range($0, inVerse: index) }
    }

    private var accessibilityTitle: String {
        let first = block.verses.first?.reference.number ?? 0
        let last = block.verses.last?.reference.number ?? 0
        return first == last ? "Verse \(first)" : "Verses \(first) to \(last)"
    }
}
