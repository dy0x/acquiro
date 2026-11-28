import DictionaryKit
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
    /// Made by the first task, not each time the view is initialised.
    @State private var segmentation: LineSegmentation?
    @State private var probe = ChineseTextProbe()

    var body: some View {
        let lookup = model.lookup
        let passage = line.segment
        let text = LookupText.passage(line, session: session, sessionTitle: sessionTitle)
        let segmented = segmentation?.segmented(for: text)
        let marked = lookup.peekWord ?? lookup.selection
        let highlight = marked.flatMap { word in
            word.context == passage.text
                && word.transcriptPassage.map { $0.session == session && $0.passageID == passage.id } == true ? word.range : nil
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
            hold: WordHoldTarget(lookup: lookup) { [segmented] view, point in
                lookup.heldWord(at: point, in: view, text: text, segmented: segmented)
            })
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { tap in
            guard !lookup.holdConsumesTap else { return }
            _ = lookup.tap(tap.location, in: probe.view, text: text, segmented: segmented)
        })
        .task(id: TaskKey(text: passage.text, ready: lookup.isReady)) {
            guard lookup.isReady else { return }
            let segmentation = self.segmentation ?? LineSegmentation()
            self.segmentation = segmentation
            await segmentation.update(text) { await lookup.segmented($0) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(passage.text)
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

    private struct TaskKey: Equatable {
        let text: String
        let ready: Bool
    }
}
