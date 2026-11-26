import DictionaryKit
import ListenKit
import SettingsKit
import SwiftUI

struct LookupPassageText: View {
    let passage: TranscriptSegment
    let session: UUID
    let sessionTitle: String
    let pointSize: CGFloat
    let showPinyin: Bool
    let toneColoring: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.readerColors) private var colors
    @Environment(\.readerTypeface) private var typeface
    @Environment(\.colorScheme) private var colorScheme
    @State private var segmented: SegmentedText?
    @State private var probe = ChineseTextProbe()

    var body: some View {
        let lookup = model.lookup
        let segmented = segmented?.text == passage.text ? segmented : nil
        let marked = lookup.peekWord ?? lookup.selection
        let highlight = marked.flatMap { word in
            word.transcriptPassage.map { $0.session == session && $0.passageID == passage.id } == true ? word.range : nil
        }
        ChineseVerseText(
            text: passage.text, pointSize: pointSize, lineHeight: ChineseLine.height(pointSize: pointSize, showPinyin: showPinyin),
            color: passage.isFinal ? .label : .secondaryLabel, typeface: typeface,
            decoration: ChineseTextDecoration(
                pinyin: segmented?.pinyin ?? [],
                showPinyin: showPinyin,
                toneColors: toneColoring,
                darkPage: colorScheme == .dark,
                pinyinColor: .secondaryLabel,
                highlight: highlight,
                accent: UIColor(colors.accent),
                accentWash: colors.uiAccentWash),
            probe: probe,
            hold: WordHoldTarget(lookup: lookup) { [segmented, passage, session, sessionTitle] view, point in
                lookup.heldWord(at: point, in: view, passage: passage, session: session, sessionTitle: sessionTitle, segmented: segmented)
            })
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { tap in
            guard !lookup.holdConsumesTap else { return }
            _ = lookup.tap(tap.location, in: probe.view, passage: passage, session: session, sessionTitle: sessionTitle, segmented: segmented)
        })
        .task(id: TaskKey(text: passage.text, ready: lookup.isReady)) {
            guard lookup.isReady else { return }
            self.segmented = await lookup.segmented(passage: passage.text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(passage.text)
        .accessibilityActions {
            if let segmented {
                ForEach(segmented.tokens.indices.filter { segmented.tokens[$0].entry != nil }, id: \.self) { index in
                    Button("Look up \(segmented.substring(segmented.tokens[index].wordRange))") {
                        lookup.lookUp(token: index, in: passage, session: session, sessionTitle: sessionTitle, segmented: segmented)
                    }
                }
            }
        }
    }

    private struct TaskKey: Equatable {
        let text: String
        let ready: Bool
    }
}
