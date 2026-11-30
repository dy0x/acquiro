import BibleKit
import LookupKit
import SearchKit
import SettingsKit
import SwiftUI

extension EnvironmentValues {
    @Entry var lookupChapter: Chapter?
}

struct LookupVerseText: View {
    let verse: Verse
    let pointSize: CGFloat
    let lineHeight: CGFloat
    let plainTap: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.lookupChapter) private var chapter
    @Environment(\.readerColors) private var colors
    @Environment(\.readerSettings) private var settings
    @Environment(\.readerTypeface) private var typeface
    @State private var probe = ChineseTextProbe()

    var body: some View {
        let lookup = model.lookup
        let block = lookup.block(for: [.verse(verse, in: chapter)])
        ChineseVerseText(
            text: verse.text, pointSize: pointSize, lineHeight: lineHeight, color: colors.uiText, typeface: typeface,
            decoration: ChineseTextDecoration(
                pinyin: block.pinyin,
                showPinyin: settings.showPinyin,
                toneColors: settings.toneColoring,
                darkPage: colors.isDark,
                pinyinColor: UIColor(colors.muted),
                highlight: block.highlight(of: lookup.markedWord),
                accent: UIColor(colors.accent),
                accentWash: colors.uiAccentWash,
                searchMatches: model.reader?.searchScope?.ranges(in: verse.text, of: verse.reference) ?? [],
                searchColor: UIColor(colors.searchHighlight)),
            probe: probe,
            hold: WordHoldTarget(lookup: lookup, block: block))
        .wordLookup(block, probe: probe, missed: plainTap)
    }
}
