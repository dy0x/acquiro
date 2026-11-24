public enum TranscriptionStatus: String, CaseIterable, Sendable {
    case idle, preparing, recording, paused, interrupted, stopping, completed, failed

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
