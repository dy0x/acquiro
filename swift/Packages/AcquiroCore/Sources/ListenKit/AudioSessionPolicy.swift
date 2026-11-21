/// Who may change the app's one audio session, and when. Recording (Listen) and word audio (the
/// pronounce button) share `AVAudioSession`; the app's `AudioSessionCoordinator` asks this policy
/// what to do and carries the commands out. Kept here, free of AVFoundation, so the rules are
/// tested on the Mac.
///
/// The rules, each from the Flutter plugins or from what slice 51 had to add for both to coexist:
///
/// - Recording takes `playAndRecord` (mode `measurement`, speaker by default) and activates.
///   Pause deactivates (Flutter: "Pause deactivates the audio session"), resume activates again.
/// - Word audio alone takes `playback` and deactivates when the word ends, as the word plugin did.
/// - A word while recording or paused keeps the record category: changing it would end the
///   capture. Ending that word deactivates only when the recording is paused, which had the
///   session off.
/// - Pause, or the end of a recording, waits for a word that is playing; the word's end then
///   turns the session off.
public struct AudioSessionPolicy: Equatable, Sendable {
    public enum Command: Equatable, Sendable {
        case configureForRecording
        case configureForPlayback
        case activate
        case deactivate
    }

    public enum Recording: Equatable, Sendable {
        case off, live, paused
    }

    public private(set) var recording = Recording.off
    public private(set) var wordPlaying = false

    public init() {}

    public mutating func recordingStarted() -> [Command] {
        recording = .live
        return [.configureForRecording, .activate]
    }

    public mutating func recordingPaused() -> [Command] {
        guard recording == .live else { return [] }
        recording = .paused
        return wordPlaying ? [] : [.deactivate]
    }

    public mutating func recordingResumed() -> [Command] {
        guard recording == .paused else { return [] }
        recording = .live
        return [.activate]
    }

    public mutating func recordingEnded() -> [Command] {
        guard recording != .off else { return [] }
        recording = .off
        return wordPlaying ? [] : [.deactivate]
    }

    public mutating func wordStarted() -> [Command] {
        let replacing = wordPlaying
        wordPlaying = true
        return recording != .off || replacing ? [.activate] : [.configureForPlayback, .activate]
    }

    public mutating func wordEnded() -> [Command] {
        guard wordPlaying else { return [] }
        wordPlaying = false
        return recording == .live ? [] : [.deactivate]
    }
}
