import AVFoundation

/// The only place that touches `AVAudioSession` for word audio.
///
/// Listen (Milestone 4) records and plays at once and will own a `playAndRecord` session.
/// Until then word audio asks for `.playback`. When Listen lands, take this file over:
/// keep `activate` and `deactivate` as the one entry point and let Listen decide the
/// category, so no other file calls `setCategory` or `setActive`. Both methods already leave a
/// `playAndRecord` session as they find it, which is what the Flutter plugin did.
enum WordAudioSession {
    /// Spoken audio that lowers other apps' sound while the word plays.
    static func activate() throws {
        let session = AVAudioSession.sharedInstance()
        if session.category != .playAndRecord {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        }
        try session.setActive(true)
    }

    /// Lets other apps' audio come back to full volume. Leaves a `playAndRecord` session alone;
    /// otherwise, like the plugin, it ends a `.playback` session.
    static func deactivate() {
        let session = AVAudioSession.sharedInstance()
        if session.category == .playback {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
