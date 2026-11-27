public struct RecordingBar: Equatable, Sendable {
    /// What the bar offers beside Stop: on Listen the transcript is already on screen, so it offers Pause/Resume instead.
    public enum Offer: Equatable, Sendable {
        case returnToTranscript
        case pauseResume(paused: Bool, enabled: Bool)
    }

    public let label: String
    public let isListening: Bool
    public let offer: Offer
    public let canStop: Bool

    public init?(snapshot: ListenSnapshot?, onListenTab: Bool, commandInFlight: Bool = false) {
        guard let status = snapshot?.status, status.isActive else { return nil }
        label = status.label
        isListening = status == .recording
        switch status {
        case .preparing, .recording, .paused: canStop = !commandInFlight
        case .interrupted, .stopping, .idle, .completed, .failed: canStop = false
        }
        offer = onListenTab
            ? .pauseResume(paused: status == .paused, enabled: (status == .recording || status == .paused) && !commandInFlight)
            : .returnToTranscript
    }
}
