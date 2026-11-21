import BibleKit
import DictionaryKit
import SearchKit
import SettingsKit
import SwiftUI

extension EnvironmentValues {
    /// The chapter the reader is showing, so a selected word can step through its chapter.
    @Entry var lookupChapter: Chapter?
}

/// A verse's Chinese text with tap-to-lookup, hold-to-peek, pinyin and tone colours. The
/// verse is segmented once, off the main actor, when the row appears; until then it draws
/// plain. Tapping a word opens the sheet; holding one shows `WordPeekCard` until the finger
/// lifts, and the mark follows the held word instead of the sheet's.
struct LookupVerseText: View {
    let verse: Verse
    let pointSize: CGFloat
    let lineHeight: CGFloat
    /// A tap that lands on no word while no definition is open (the row reveals its English).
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
                searchMatches: model.searchScope?.ranges(in: verse.text, of: verse.reference) ?? [],
                searchColor: UIColor(colors.searchHighlight)),
            probe: probe,
            hold: WordHoldTarget(lookup: lookup) { [segmented = segmented, verse = verse] view, point in
                lookup.heldWord(at: point, in: view, verse: verse, segmented: segmented)
            })
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { tap in
            // Lifting a held finger is not a tap. The flag holds until the next touch-down,
            // because this can run before the long press's own end action (see `PeekHold`).
            guard !lookup.holdConsumesTap else { return }
            if !lookup.tap(tap.location, in: probe.view, verse: verse, chapter: chapter, segmented: segmented) {
                plainTap()
            }
        })
        .task(id: lookup.isReady) {
            guard segmented == nil, lookup.isReady else { return }
            segmented = await lookup.segmented(verse)
        }
        .accessibilityActions {
            if let segmented {
                ForEach(segmented.tokens.indices.filter { segmented.tokens[$0].entry != nil }, id: \.self) { index in
                    Button("Look up \(segmented.substring(segmented.tokens[index].wordRange))") {
                        lookup.lookUp(token: index, in: verse, chapter: chapter, segmented: segmented)
                    }
                }
            }
        }
    }

}
