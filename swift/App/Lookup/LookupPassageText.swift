import DictionaryKit
import ListenKit
import SettingsKit
import SwiftUI

/// A Listen transcript passage with the reader's word lookup: the same text view, tap to
/// open the definition sheet and hold to peek, with the transcript's own pinyin, tone
/// colour and size settings. The selection carries the passage, so the sheet offers no
/// Save verse and the AI tools ask about spoken Mandarin in this passage alone.
struct LookupPassageText: View {
    let passage: TranscriptSegment
    let session: UUID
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
        // A live passage's words change as speech is revised; drop words for older text.
        let segmented = segmented?.text == passage.text ? segmented : nil
        let marked = lookup.peekWord ?? lookup.selection
        let highlight = marked.flatMap { word in
            word.transcriptPassage.map { $0.session == session && $0.passageID == passage.id } == true ? word.range : nil
        }
        ChineseVerseText(
            text: passage.text, pointSize: pointSize, lineHeight: pointSize * (showPinyin ? 2.8 : 1.9),
            // Provisional speech reads quieter until the recognizer settles it, as in Flutter.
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
            hold: WordHoldTarget(lookup: lookup) { [segmented, passage, session] view, point in
                lookup.heldWord(at: point, in: view, passage: passage, session: session, segmented: segmented)
            })
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { tap in
            guard !lookup.holdConsumesTap else { return }
            _ = lookup.tap(tap.location, in: probe.view, passage: passage, session: session, segmented: segmented)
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
                        lookup.lookUp(token: index, in: passage, session: session, segmented: segmented)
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
