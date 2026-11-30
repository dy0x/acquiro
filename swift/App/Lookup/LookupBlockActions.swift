import LookupKit
import SwiftUI

extension View {
    /// Word lookup on the text view drawing `block`: a tap chooses a word, the block is segmented
    /// once the dictionary is ready and again whenever its text changes, and each known word is an
    /// accessibility action. `missed` runs for a tap that was not on a word and closed no sheet.
    func wordLookup(_ block: LookupBlock, probe: ChineseTextProbe, missed: @escaping () -> Void = {}) -> some View {
        modifier(WordLookupActions(block: block, probe: probe, missed: missed))
    }
}

extension WordHoldTarget {
    init(lookup: LookupModel, block: LookupBlock) {
        self.init(lookup: lookup) { view, point in lookup.heldWord(at: point, in: view, block: block) }
    }
}

private struct WordLookupActions: ViewModifier {
    let block: LookupBlock
    let probe: ChineseTextProbe
    let missed: () -> Void
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        let lookup = model.lookup
        content
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { tap in
                guard !lookup.holdConsumesTap else { return }
                if !lookup.tap(tap.location, in: probe.view, block: block) { missed() }
            })
            .task(id: SegmentationKey(block: block.id, texts: block.texts.map(\.context), ready: lookup.isReady)) {
                guard lookup.isReady else { return }
                await block.segment()
            }
            .accessibilityActions {
                ForEach(block.words) { word in
                    Button("Look up \(word.text)") { block.lookUp(word) }
                }
            }
    }

    private struct SegmentationKey: Equatable {
        let block: UUID
        let texts: [String]
        let ready: Bool
    }
}
