import Foundation
import Observation
import SettingsKit

public enum WordAudioClip: Equatable, Sendable {
    case word(String)
    case preview

    var text: String {
        switch self {
        case .word(let word): word
        case .preview: WordAudioText.previewSentence
        }
    }

    var fallback: String {
        switch self {
        case .word: WordAudioText.Fallback.play
        case .preview: WordAudioText.Fallback.preview
        }
    }
}

public struct WordAudioAlert: Equatable, Sendable {
    public let title: String
    public let message: String

    public static let addVoices = WordAudioAlert(title: WordAudioText.addVoicesTitle, message: WordAudioText.addVoicesMessage)

    /// A failed play. No voice installed gets its own title, since its message is the way out.
    public static func failure(_ error: any Error, fallback: String) -> WordAudioAlert {
        let title = error as? WordAudioError == .missingVoice ? WordAudioText.noVoiceInstalled : WordAudioText.title
        return WordAudioAlert(title: title, message: WordAudioText.message(for: error, fallback: fallback))
    }
}

/// The app's one place that plays word audio and knows the chosen voice, so the sheet's
/// pronounce button and More → Audio always agree. One clip plays at a time; starting another
/// replaces it, and tapping the one playing stops it.
@Observable @MainActor public final class WordAudioPlayer {
    public struct Failure: Equatable, Sendable {
        public let clip: WordAudioClip
        public let alert: WordAudioAlert
    }

    public private(set) var playing: WordAudioClip?
    /// The last play that failed, until it is dismissed or another play starts.
    public private(set) var failure: Failure?
    /// The saved voice id. It may name a voice that is no longer installed; it is kept so the
    /// voice is used again if it comes back.
    public var savedVoiceID: String? { preferences.choices.mandarinVoiceID }

    @ObservationIgnored private let speaker: any WordSpeaker
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private var playback: Task<Void, Never>?
    @ObservationIgnored private var generation = 0

    public init(speaker: any WordSpeaker, preferences: Preferences) {
        self.speaker = speaker
        self.preferences = preferences
    }

    /// Installed Mandarin voices, best first.
    public var voices: [MandarinVoice] { speaker.availableVoices }

    /// The voice that plays: the saved one if installed, otherwise the best.
    public var voice: MandarinVoice? { MandarinVoices.resolve(saved: savedVoiceID, in: voices) }

    public func toggle(_ clip: WordAudioClip) {
        if playing == clip { stop() } else { play(clip) }
    }

    public func play(_ clip: WordAudioClip) {
        generation += 1
        let mine = generation
        failure = nil
        playing = clip
        let speaker = speaker
        let voiceID = voice?.id
        playback = Task { [weak self] in
            var failed: (any Error)?
            do { try await speaker.speak(clip.text, voiceID: voiceID) } catch { failed = error }
            guard let self, generation == mine else { return }
            if let failed { failure = Failure(clip: clip, alert: .failure(failed, fallback: clip.fallback)) }
            playing = nil
            playback = nil
        }
    }

    /// Stops whatever is playing. Safe when nothing is.
    public func stop() {
        guard playing != nil else { return }
        generation += 1
        playback?.cancel()
        playback = nil
        playing = nil
        speaker.stop()
    }

    public func dismissFailure() { failure = nil }

    /// Saves `voice` as the reader's choice. A failed save leaves the choice as it was and is
    /// reported through `Preferences.saveFailure`.
    public func choose(_ voice: MandarinVoice) {
        stop()
        try? preferences.update { $0.mandarinVoiceID = voice.id }
    }
}
