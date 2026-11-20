import Foundation
import Observation
import SettingsKit

/// What is being spoken: a word from the definition sheet, or More → Audio's preview phrase.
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

/// An alert the audio UI shows. Flutter showed these as a caption in its audio section;
/// the Swift sheet has no audio section, so a failed play is an alert from the button.
public struct WordAudioAlert: Equatable, Sendable {
    public let title: String
    public let message: String

    /// Flutter's "Add more voices" guidance.
    public static let addVoices = WordAudioAlert(title: WordAudioText.addVoicesTitle, message: WordAudioText.addVoicesMessage)
    public static let saveFailed = WordAudioAlert(title: WordAudioText.title, message: WordAudioText.Fallback.saveVoice)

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

    /// What is playing now, or nil.
    public private(set) var playing: WordAudioClip?
    /// The last play that failed, until it is dismissed or another play starts.
    public private(set) var failure: Failure?
    /// The saved voice id. It may name a voice that is no longer installed; it is kept so the
    /// voice is used again if it comes back.
    public private(set) var savedVoiceID: String?

    @ObservationIgnored private let speaker: any WordSpeaker
    @ObservationIgnored private let store: any CodableStore<ExtendedSettings>
    @ObservationIgnored private var playback: Task<Void, Never>?
    /// Bumped by every play and stop, so a play that was replaced cannot report or clear state.
    @ObservationIgnored private var generation = 0

    public init(speaker: any WordSpeaker, store: any CodableStore<ExtendedSettings>) {
        self.speaker = speaker
        self.store = store
        reloadSavedVoice()
    }

    /// Installed Mandarin voices, best first.
    public var voices: [MandarinVoice] { speaker.availableVoices }

    /// The voice that plays: the saved one if installed, otherwise the best.
    public var voice: MandarinVoice? { MandarinVoices.resolve(saved: savedVoiceID, in: voices) }

    /// Reads the saved voice again, as after the import from the Flutter app. An unreadable
    /// store reads as no choice, so the best voice plays.
    public func reloadSavedVoice() {
        savedVoiceID = (try? store.load())?.mandarinVoiceId
    }

    /// Stops `clip` if it is playing, otherwise plays it.
    public func toggle(_ clip: WordAudioClip) {
        if playing == clip { stop() } else { play(clip) }
    }

    public func play(_ clip: WordAudioClip) {
        // The old task is not cancelled: the speaker stops the previous utterance itself when
        // the next one starts, keeping the audio session active between them. Cancelling would
        // make the adapter stop, and end the session, first. The old task ends when the speaker
        // releases it, and the generation check drops whatever it reports.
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

    /// Saves `voice` as the reader's choice, writing only that key, read fresh from the store.
    /// Returns the alert to show when it cannot be saved; the choice then stays as it was,
    /// and a store that cannot be read is left untouched.
    public func choose(_ voice: MandarinVoice) -> WordAudioAlert? {
        stop()
        guard voice.id != savedVoiceID else { return nil }
        do {
            try store.saveMandarinVoiceID(voice.id)
        } catch {
            return .saveFailed
        }
        savedVoiceID = voice.id
        return nil
    }
}
