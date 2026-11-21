import Testing
@testable import ListenKit

/// The first three tests are `test/transcript_chunks_test.dart`, case for case.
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

    /// Dart measures offsets in UTF-16 units, so a character outside the BMP counts as two.
    @Test func chunkIDsCountUTF16UnitsAndEmptyTextHasNoChunks() {
        let chunks = TranscriptChunks.split([segment("𬸊。后面！再")])
        #expect(chunks.map(\.text) == ["𬸊。", "后面！", "再"])
        #expect(chunks.map(\.id) == ["one", "one/3", "one/6"])
        #expect(TranscriptChunks.split([segment("")]).isEmpty)
    }

    @Test func aPauseOnlyBreaksOnceTheChunkIsFortyUnitsLong() {
        let short = String(repeating: "甲", count: 38)
        // 38 characters then a comma is 39 units: below the threshold, so no break there.
        #expect(TranscriptChunks.split([segment("\(short)，乙，丙")]).map(\.text) == ["\(short)，乙，", "丙"])
        // Whitespace counts as a pause too, including the ideographic space.
        let long = String(repeating: "甲", count: 40)
        #expect(TranscriptChunks.split([segment("\(long)\u{3000}乙")]).map(\.text) == ["\(long)\u{3000}", "乙"])
    }
}
