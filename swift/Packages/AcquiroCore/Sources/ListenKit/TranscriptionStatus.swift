/// Where a listening session is, with the labels Flutter's Listen tab and recording bar show.
public enum TranscriptionStatus: String, CaseIterable, Sendable {
    case idle, preparing, recording, paused, interrupted, stopping, completed, failed

    /// A session exists and has not ended: the recording bar shows, and it cannot be deleted.
    public var isActive: Bool {
        switch self {
        case .preparing, .recording, .paused, .interrupted, .stopping: true
        case .idle, .completed, .failed: false
        }
    }

    public var label: String {
        switch self {
        case .idle: "Ready to listen"
        case .preparing: "Preparing Chinese transcription"
        case .recording: "Listening"
        case .paused: "Paused · microphone off"
        case .interrupted: "Recording interrupted"
        case .stopping: "Saving transcript"
        case .completed: "Transcript saved"
        case .failed: "Recording stopped"
        }
    }
}
