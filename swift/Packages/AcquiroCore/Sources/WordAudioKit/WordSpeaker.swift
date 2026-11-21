import Foundation

/// Speaks a word in a Mandarin voice. The app's `AVSpeechWordSpeaker` is the real one;
/// `FakeWordSpeaker` stands in for tests.
@MainActor public protocol WordSpeaker: AnyObject {
    /// Installed Mandarin voices, best first. The list changes after a download in Settings,
    /// so a speaker re-reads it when the app returns to the foreground.
    var availableVoices: [MandarinVoice] { get }

    /// Speaks `text` and returns when it finishes or is stopped. `voiceID` nil uses the best
    /// voice. A new request stops the one in progress. Throws `WordAudioError`.
    func speak(_ text: String, voiceID: String?) async throws

    /// Stops speaking now. Safe when nothing is playing.
    func stop()
}

/// A request that passed the checks every speaker shares, so the real speaker and the
/// fake cannot disagree about them.
public struct WordSpeechRequest: Equatable, Sendable {
    /// The text exactly as given. Only the emptiness check trims.
    public let text: String
    public let voice: MandarinVoice

    public init(text: String, voiceID: String?, voices: [MandarinVoice]) throws {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw WordAudioError.invalidText }
        // No id means the best voice. An id that is not installed is an error rather than
        // a quiet switch to another voice; the caller resolves the saved voice first.
        guard let voice = voiceID == nil ? voices.first : voices.first(where: { $0.id == voiceID }) else {
            throw WordAudioError.missingVoice
        }
        self.text = text
        self.voice = voice
    }
}
