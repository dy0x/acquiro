import Testing
@testable import ListenKit

@Suite struct TranscriptChunksTests {
    private func segment(_ text: String, final isFinal: Bool = false) -> TranscriptSegment {
        TranscriptSegment(id: "one", text: text, startMs: 123, endMs: 12300, isFinal: isFinal)!
    }

    @Test func longSpeechPreservesEveryCharacterOrderUnicodeAndUniqueIDs() {
        let text = String(repeating: "今天我们学习中文。神爱世人！𬸊鸟也在这里；", count: 20)
        let chunks = TranscriptChunks.split([segment(text, final: true)])
        #expect(chunks.map(\.text).joined() == text)
        #expect(Set(chunks.map(\.id)).count == chunks.count)
        #expect(chunks.allSatisfy { $0.isFinal && $0.startMs == 123 })
        #expect(chunks.allSatisfy { $0.text.utf16.count < 40 })
    }

    @Test func revisionsReplaceDerivedChunksWithoutRetainingObsoleteContent() {
        let before = TranscriptChunks.split([segment("第一句。未完成")])
        let after = TranscriptChunks.split([segment("第一句。修正后的第二句。")])
        #expect(after.first?.id == before.first?.id)
        #expect(after.map(\.text).joined() == "第一句。修正后的第二句。")
        #expect(after.allSatisfy { !$0.isFinal })
    }

    @Test func longClausesSplitAtABoundaryWithoutCuttingUnpunctuatedWords() {
        let clause = String(repeating: "甲", count: 45)
        #expect(TranscriptChunks.split([segment("\(clause)，后面的句子")]).map(\.text) == ["\(clause)，", "后面的句子"])
        #expect(TranscriptChunks.split([segment(clause)]).map(\.text) == [clause])
    }

    @Test func chunkIDsCountUTF16UnitsAndEmptyTextHasNoChunks() {
        let chunks = TranscriptChunks.split([segment("𬸊鸟飞了。后面的人！再")])
        #expect(chunks.map(\.text) == ["𬸊鸟飞了。", "后面的人！", "再"])
        #expect(chunks.map(\.id) == ["one", "one/6", "one/11"])
        #expect(TranscriptChunks.split([segment("")]).isEmpty)
    }

    @Test func aPauseOnlyBreaksOnceTheChunkIsFortyUnitsLong() {
        let short = String(repeating: "甲", count: 38)
        #expect(TranscriptChunks.split([segment("\(short)，乙，丙")]).map(\.text) == ["\(short)，乙，", "丙"])
        let long = String(repeating: "甲", count: 40)
        #expect(TranscriptChunks.split([segment("\(long)\u{3000}乙")]).map(\.text) == ["\(long)\u{3000}", "乙"])
    }

    @Test func aLineSkipsPunctuationAndSpacesAtItsStartButKeepsItsID() {
        let lines = TranscriptChunks.split([segment("我们去吧。，你有的时候就是会这样。")])
        #expect(lines.map(\.text) == ["我们去吧。", "你有的时候就是会这样。"])
        #expect(lines.map(\.id) == ["one", "one/5"])
        #expect(TranscriptChunks.split([segment(" ，、今天下雨了。")]).map(\.text) == ["今天下雨了。"])
    }

    @Test func aFragmentOfTwoCharactersJoinsTheLineBeforeItKeepingThatLinesIDAndTime() throws {
        let first = try #require(TranscriptSegment(id: "a", text: "他们把门关上了。被。", startMs: 1_000, endMs: 4_000, isFinal: true))
        let second = try #require(TranscriptSegment(id: "b", text: "打开。我们走吧。", startMs: 4_000, endMs: 6_000, isFinal: true))
        let lines = TranscriptChunks.split([first, second])
        #expect(lines.map(\.text) == ["他们把门关上了。被。打开。", "我们走吧。"])
        #expect(lines.map(\.id) == ["a", "b/3"])
        #expect(lines.map(\.startMs) == [1_000, 4_000])
        #expect(lines.first?.endMs == 6_000)
    }

    @Test func aLineOfThreeCharactersOrAFirstFragmentStandsAlone() {
        #expect(TranscriptChunks.split([segment("好。我来了。", final: true)]).map(\.text) == ["好。", "我来了。"])
        #expect(TranscriptChunks.split([segment("我们走吧。你来吗？", final: true)]).map(\.text) == ["我们走吧。", "你来吗？"])
    }

    @Test func theNewestLineStandsAloneWhileItIsStillBeingHeard() {
        #expect(TranscriptChunks.split([segment("我们走吧。被")]).map(\.text) == ["我们走吧。", "被"])
        #expect(TranscriptChunks.split([segment("我们走吧。被打")]).map(\.id) == ["one", "one/5"])
        #expect(TranscriptChunks.split([segment("我们走吧。被打开了。")]).map(\.id) == ["one", "one/5"])
        #expect(TranscriptChunks.split([segment("我们走吧。被。", final: true)]).map(\.text) == ["我们走吧。被。"])
    }

    @Test func aLineOfPunctuationAloneIsNotShown() {
        let lines = TranscriptChunks.lines([segment("我们走吧。。！", final: true)])
        #expect(lines.map(\.segment.text) == ["我们走吧。"])
        #expect(TranscriptChunks.split([segment("。", final: true)]).isEmpty)
    }

    @Test func anEarlierLineIDFindsTheLineThatNowShowsIt() throws {
        let first = try #require(TranscriptSegment(id: "a", text: "他们把门关上了。被。", startMs: 0, endMs: 1, isFinal: true))
        let second = try #require(TranscriptSegment(id: "b", text: "打开。我们走吧。", startMs: 1, endMs: 2, isFinal: true))
        let segments = [first, second]
        #expect(TranscriptChunks.lineID(containing: "a/8", in: segments) == "a")
        #expect(TranscriptChunks.lineID(containing: "b", in: segments) == "a")
        #expect(TranscriptChunks.lineID(containing: "b/3", in: segments) == "b/3")
        #expect(TranscriptChunks.lineID(containing: "a", in: segments) == "a")
        #expect(TranscriptChunks.lineID(containing: "c", in: segments) == nil)
    }
}
