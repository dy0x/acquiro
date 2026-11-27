public struct RecordingBar: Equatable, Sendable {
    public struct PauseResume: Equatable, Sendable {
        public let paused: Bool
        public let enabled: Bool
        public init(paused: Bool, enabled: Bool) {
            self.paused = paused
            self.enabled = enabled
        }
    }

    public let label: String
    public let isListening: Bool
    public let offersReturn: Bool
    /// Offered on Listen only; elsewhere the bar returns to the transcript instead.
    public let pauseResume: PauseResume?
    public let canStop: Bool

    public init?(snapshot: ListenSnapshot?, onListenTab: Bool, commandInFlight: Bool = false) {
        guard let status = snapshot?.status, status.isActive else { return nil }
        label = status.label
        isListening = status == .recording
        offersReturn = !onListenTab
        switch status {
        case .preparing, .recording, .paused: canStop = !commandInFlight
        case .interrupted, .stopping, .idle, .completed, .failed: canStop = false
        }
        pauseResume = onListenTab
            ? PauseResume(paused: status == .paused, enabled: (status == .recording || status == .paused) && !commandInFlight)
            : nil
    }
}
