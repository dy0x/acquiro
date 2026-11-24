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
        // A word while recording or paused keeps the record category: changing it would end the capture.
        return recording != .off || replacing ? [.activate] : [.configureForPlayback, .activate]
    }

    public mutating func wordEnded() -> [Command] {
        guard wordPlaying else { return [] }
        wordPlaying = false
        return recording == .live ? [] : [.deactivate]
    }
}
