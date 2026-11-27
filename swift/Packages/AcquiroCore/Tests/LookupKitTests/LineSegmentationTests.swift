import DictionaryKit
import Foundation
import ListenKit
import LookupKit
import Testing

@Suite @MainActor struct LineSegmentationTests {
    private let id = UUID()

    private func passage(_ text: String, isFinal: Bool = false) -> LookupText {
        .passage(TranscriptSegment(id: "s1", text: text, startMs: 0, endMs: 1000, isFinal: isFinal)!, session: id, sessionTitle: "")
    }

    /// Unpunctuated speech grows one long line whose text keeps changing. When the final text
    /// revises it back to an earlier, cached text, the request still running for the longer
    /// provisional text must not replace it once it finishes.
    @Test func revisedLineKeepsItsNewestSegmentation() async throws {
        let dictionary = DelayedDictionary()
        let session = WordLookupSession(segment: dictionary.segment)
        let line = LineSegmentation()
        let first = Task { await line.update(passage("天地"), segment: session.segmented) }
        try await until { dictionary.waiting["天地"] != nil }
        dictionary.finish("天地")
        await first.value
        #expect(line.segmented(for: passage("天地"))?.tokens.count == 2)

        let provisional = Task { await line.update(passage("天地人"), segment: session.segmented) }
        try await until { dictionary.waiting["天地人"] != nil }
        let final = passage("天地", isFinal: true)
        await line.update(final, segment: session.segmented)
        #expect(line.segmented(for: final)?.tokens.count == 2)
        dictionary.finish("天地人")
        await provisional.value
        #expect(line.segmented(for: final)?.tokens.count == 2)

        let scrolledBack = LineSegmentation()
        await scrolledBack.update(final, segment: session.segmented)
        #expect(scrolledBack.segmented(for: final)?.tokens.count == 2)
        #expect(dictionary.calls == 2)
    }

    /// A final line's text never changes again, so one failed segmentation must not leave it plain.
    @Test func failedSegmentationIsRetriedOnce() async throws {
        let dictionary = DelayedDictionary()
        let session = WordLookupSession(segment: dictionary.segment)
        let line = LineSegmentation()
        let final = passage("天地人", isFinal: true)
        let update = Task { await line.update(final, segment: session.segmented) }
        try await until { dictionary.waiting["天地人"] != nil }
        dictionary.finish("天地人", failing: true)
        try await until { dictionary.waiting["天地人"] != nil }
        dictionary.finish("天地人")
        await update.value
        #expect(line.segmented(for: final)?.tokens.count == 3)
        #expect(dictionary.calls == 2)
    }
}
