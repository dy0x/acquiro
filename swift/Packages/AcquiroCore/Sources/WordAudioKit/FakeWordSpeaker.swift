import Foundation

/// A speaker that makes no sound. It applies the same request checks as the real one, records
/// what it was asked to say, and finishes when `finish()` is called (or at once if `finishesImmediately`).
@MainActor public final class FakeWordSpeaker: WordSpeaker {
    public var availableVoices: [MandarinVoice]
    /// Every accepted request, oldest first.
    public private(set) var spoken: [WordSpeechRequest] = []
    public private(set) var stopCount = 0
    public private(set) var isSpeaking = false
    /// When set, `speak` throws it after the request checks pass, like an audio session failure.
    public var failure: WordAudioError?
    public var finishesImmediately = true
    private var pending: CheckedContinuation<Void, Never>?

    public init(voices: [MandarinVoice] = []) { availableVoices = voices }

    public func speak(_ text: String, voiceID: String?) async throws {
        let request = try WordSpeechRequest(text: text, voiceID: voiceID, voices: availableVoices)
        stop()
        if let failure { throw failure }
        spoken.append(request)
        guard !finishesImmediately else { return }
        isSpeaking = true
        await withCheckedContinuation { pending = $0 }
    }

    public func stop() {
        guard isSpeaking else { return }
        stopCount += 1
        finish()
    }

    /// Ends the speech in progress, as the system does when it reaches the end.
    public func finish() {
        isSpeaking = false
        pending?.resume()
        pending = nil
    }
}
