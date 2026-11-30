import Testing
@testable import ListenKit

@Suite struct TranscriptLinesTests {
    @Test func incrementalLinesMatchFullDerivation() {
        func segment(_ id: String, _ text: String, _ final: Bool) -> TranscriptSegment {
            TranscriptSegment(id: id, text: text, startMs: 0, endMs: 1000, isFinal: final)!
        }
        var value = TranscriptLines()
        var committed: [TranscriptSegment] = []
        let pieces = ["我们走吧。", "好。", "，、今天下雨了。后面的句子！", "人。", "；", "𬸊鸟飞走了。"]
        for index in 0..<100 {
            let text = pieces[index % pieces.count]
            for partial in ["被", "被打", text] {
                let next = committed + [segment("s\(index)", partial, false)]
                value.update(next)
                #expect(value.lines == TranscriptChunks.lines(next))
            }
            committed.append(segment("s\(index)", text, true))
            value.update(committed)
            #expect(value.lines == TranscriptChunks.lines(committed))
            #expect(value.finalCount == value.lines.filter(\.segment.isFinal).count)
            for line in value.lines {
                for former in line.formerIDs { #expect(value.lineID(containing: former) == line.segment.id) }
            }
        }
    }
}
