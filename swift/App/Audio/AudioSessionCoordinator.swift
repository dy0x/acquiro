import AVFoundation
import ListenKit
import Synchronization

/// The only place that touches `AVAudioSession`. Recording (Listen) and word audio (the pronounce
/// button) both go through it, so a word played during a recording never changes the category and
/// ends the capture, and the end of a recording never cuts off a word. Which command to send when
/// is `AudioSessionPolicy`'s decision (tested in ListenKit); this file only carries it out.
///
/// Calls are serialised by a lock, so the policy's state and the session never disagree. They can
/// come from the speech engine's actor or the main actor. A change that fails is rolled back, except
/// that turning the session off at the end of a recording or a word always counts as done: the
/// recording or word is over either way.
final class AudioSessionCoordinator: Sendable {
    static let shared = AudioSessionCoordinator()

    private let policy = Mutex(AudioSessionPolicy())

    func recordingStarted() throws { try apply { $0.recordingStarted() } }
    func recordingPaused() throws { try apply { $0.recordingPaused() } }
    func recordingResumed() throws { try apply { $0.recordingResumed() } }
    func recordingEnded() { try? apply(committingOnFailure: true) { $0.recordingEnded() } }

    func wordStarted() throws { try apply { $0.wordStarted() } }
    func wordEnded() { try? apply(committingOnFailure: true) { $0.wordEnded() } }

    private func apply(committingOnFailure: Bool = false,
                       _ change: (inout AudioSessionPolicy) -> [AudioSessionPolicy.Command]) throws {
        try policy.withLock { current in
            var next = current
            let commands = change(&next)
            do {
                try commands.forEach(run)
                current = next
            } catch {
                if committingOnFailure { current = next }
                throw error
            }
        }
    }

    private func run(_ command: AudioSessionPolicy.Command) throws {
        let session = AVAudioSession.sharedInstance()
        switch command {
        case .configureForRecording:
            // The Flutter plugin's setup: record and play, measurement mode (no voice processing
            // to colour the speech), and the loudspeaker rather than the earpiece for word audio.
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
        case .configureForPlayback:
            // Spoken audio that lowers other apps' sound while the word plays.
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        case .activate:
            try session.setActive(true)
        case .deactivate:
            // Lets other apps' audio come back to full volume.
            try session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
