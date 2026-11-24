import AVFoundation
import ListenKit
import Synchronization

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
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
        case .configureForPlayback:
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        case .activate:
            try session.setActive(true)
        case .deactivate:
            try session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
