import ListenKit
import LookupKit
import SettingsKit
import SwiftUI

struct LookupPassageText: View {
    let line: TranscriptChunks.Line
    let session: UUID
    let sessionTitle: String
    let pointSize: CGFloat
    let showPinyin: Bool
    let toneColoring: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @Environment(\.colorScheme) private var colorScheme
    @State private var probe = ChineseTextProbe()

    var body: some View {
        let lookup = model.lookup
        let passage = line.segment
        let block = lookup.block(for: [.passage(line, session: session, sessionTitle: sessionTitle)])
        ChineseVerseText(
            text: passage.text, pointSize: pointSize, lineHeight: ChineseLine.height(pointSize: pointSize, showPinyin: showPinyin),
            color: passage.isFinal ? .label : .secondaryLabel, typeface: typeface,
            decoration: ChineseTextDecoration(
                pinyin: block.pinyin,
                showPinyin: showPinyin,
                toneColors: toneColoring,
                darkPage: colorScheme == .dark,
                pinyinColor: .secondaryLabel,
                highlight: block.highlight(of: lookup.markedWord),
                accent: UIColor(colors.accent),
                accentWash: colors.uiAccentWash),
            probe: probe,
            hold: WordHoldTarget(lookup: lookup, block: block))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(passage.text)
        .wordLookup(block, probe: probe)
    }
}
