import Testing
@testable import ListenKit

@Suite("Transcript English line")
struct TranscriptEnglishLineTests {
    @Test func aRevisedPassageKeepsItsEnglishUntilTheNewEnglishArrives() {
        var line = TranscriptEnglishLine()
        #expect(line.display == .translating)
        line.finished(.success("God so loved"))

        // The passage text changed: its old request is cancelled and a new one waits.
        line.finished(.failure(CancellationError()))
        #expect(line.display == .english("God so loved"))

        line.finished(.success("God so loved the world."))
        #expect(line.display == .english("God so loved the world."))
    }

    @Test func aFailedPassageSaysWhyQuietly() {
        var line = TranscriptEnglishLine()
        line.finished(.failure(TranslatorError.downloadRequired))
        #expect(line.display == .unavailable(TranslatorError.downloadRequired.message))
    }
}
