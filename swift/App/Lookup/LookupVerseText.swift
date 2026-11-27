import BibleKit
import DictionaryKit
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
    @State private var segmented: SegmentedText?
    @State private var probe = ChineseTextProbe()

    var body: some View {
        let lookup = model.lookup
        let marked = lookup.peekWord ?? lookup.selection
        let highlight = marked.flatMap { $0.verse == verse.reference ? $0.range : nil }
        let text = LookupText.verse(verse, in: chapter)
        ChineseVerseText(
            text: verse.text, pointSize: pointSize, lineHeight: lineHeight, color: colors.uiText, typeface: typeface,
            decoration: ChineseTextDecoration(
                pinyin: segmented?.pinyin ?? [],
                showPinyin: settings.showPinyin,
                toneColors: settings.toneColoring,
                darkPage: colors.isDark,
                pinyinColor: UIColor(colors.muted),
                highlight: highlight,
                accent: UIColor(colors.accent),
                accentWash: colors.uiAccentWash,
                searchMatches: model.reader?.searchScope?.ranges(in: verse.text, of: verse.reference) ?? [],
                searchColor: UIColor(colors.searchHighlight)),
            probe: probe,
            hold: WordHoldTarget(lookup: lookup) { [segmented = segmented] view, point in
                lookup.heldWord(at: point, in: view, text: text, segmented: segmented)
            })
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { tap in
            guard !lookup.holdConsumesTap else { return }
            if !lookup.tap(tap.location, in: probe.view, text: text, segmented: segmented) {
                plainTap()
            }
        })
        .task(id: lookup.isReady) {
            guard segmented == nil, lookup.isReady else { return }
            segmented = await lookup.segmented(.verse(verse, in: chapter))
        }
        .accessibilityActions {
            if let segmented {
                ForEach(segmented.tokens.indices.filter { segmented.tokens[$0].entry != nil }, id: \.self) { index in
                    Button("Look up \(segmented.substring(segmented.tokens[index].wordRange))") {
                        lookup.lookUp(token: index, in: text, segmented: segmented)
                    }
                }
            }
        }
    }

}
