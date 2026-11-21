import Foundation
import Testing
@testable import ListenKit

@Suite struct SpeechResultTests {
    @Test func secondsBecomeRoundedMillisecondsAndTextIsTrimmed() throws {
        let result = try #require(SpeechResult(text: "  你好 \n", startSeconds: 1.2344, endSeconds: 2.0005, isFinal: true))
        #expect(result.text == "你好" && result.startMs == 1234 && result.endMs == 2001 && result.isFinal)
    }

    @Test(arguments: [
        (Double.nan, 1.0), (0.0, .infinity), (-0.001, 1.0), (2.0, 1.0), (0.0, Double(Int.max / 1000)),
    ]) func theRangesThePluginRejectedAreRejected(range: (Double, Double)) {
        #expect(SpeechResult(text: "x", startSeconds: range.0, endSeconds: range.1, isFinal: false) == nil)
    }

    @Test func millisecondRangesAreChecked() {
        #expect(SpeechResult(text: "x", startMs: -1, endMs: 5, isFinal: false) == nil)
        #expect(SpeechResult(text: "x", startMs: 5, endMs: 4, isFinal: false) == nil)
        #expect(SpeechResult(text: "x", startMs: 5, endMs: 5, isFinal: false) != nil)
    }

    @Test func everyEngineErrorHasWordsForTheUser() {
        let all: [SpeechEngineError] = [.permissionDenied, .deviceUnsupported, .localeUnsupported(.defaultMandarin),
                                        .modelNeedsDownload, .audioUnavailable("a"), .audioGap, .invalidTimestamp,
                                        .endedUnexpectedly, .failed("b")]
        #expect(all.allSatisfy { $0.errorDescription?.isEmpty == false })
        #expect(Set(all.compactMap(\.errorDescription)).count == all.count)
    }
}

@Suite struct TranscriptMergeTests {
    private func session(_ segments: [TranscriptSegment] = []) -> TranscriptSession {
        TranscriptSession(id: UUID(uuidString: "6F1C2A90-3B7D-4E58-9A41-0C5D8E7B2F13")!, title: "T", locale: .defaultMandarin,
                          startedAt: Date(timeIntervalSince1970: 1_790_000_000), segments: segments)
    }

    private func result(_ text: String, _ start: Int, _ end: Int, final isFinal: Bool) -> SpeechResult {
        SpeechResult(text: text, startMs: start, endMs: end, isFinal: isFinal)!
    }

    @Test func idsAreTheSessionAndTheStartLikeThePlugin() throws {
        let merged = try #require(session().applying(result("你好", 4200, 5000, final: false)))
        #expect(merged.segments.map(\.id) == ["6F1C2A90-3B7D-4E58-9A41-0C5D8E7B2F13:4200"])
    }

    @Test func aFinalSegmentIsNeverReplacedByAnythingWithItsId() throws {
        let first = try #require(session().applying(result("你好。", 0, 900, final: true)))
        #expect(first.applying(result("你好。", 0, 900, final: true)) == nil)
        #expect(first.applying(result("您好。", 0, 950, final: true)) == nil)
        #expect(first.applying(result("您好", 0, 950, final: false)) == nil)
        // A provisional result for later speech sits beside it.
        #expect(first.applying(result("您好", 1000, 1500, final: false))?.segments.map(\.text) == ["你好。", "您好"])
    }

    @Test func provisionalSegmentsThatTouchTheRangeGoAndOthersStay() throws {
        var current = session()
        for (text, start, end) in [("甲", 0, 1000), ("乙", 1000, 2000), ("丙", 2000, 3000), ("丁", 5000, 6000)] {
            current = try #require(current.applying(result(text, start, end, final: false)))
        }
        // 乙 overlaps, 丙 only touches at 2000 (end exclusive), and 甲 starts at 0 where this starts.
        let merged = try #require(current.applying(result("甲乙", 0, 2000, final: true)))
        #expect(merged.segments.map(\.text) == ["甲乙", "丙", "丁"])
    }

    @Test func aResultThatChangesNothingIsNil() {
        #expect(session().applying(result(" ", 0, 100, final: true)) == nil)
        #expect(session().applying(result("", 0, 100, final: false)) == nil)
    }

    @Test func segmentsStayInStartOrderWhateverTheArrivalOrder() throws {
        var current = session()
        current = try #require(current.applying(result("二", 2000, 3000, final: true)))
        current = try #require(current.applying(result("一", 0, 1000, final: true)))
        #expect(current.segments.map(\.text) == ["一", "二"])
    }
}
