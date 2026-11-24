public struct RecordingBar: Equatable, Sendable {
    public let label: String
    public let canStop: Bool

    public init?(snapshot: ListenSnapshot?, onListenTab: Bool, commandInFlight: Bool = false) {
        guard let status = snapshot?.status, status.isActive, !onListenTab else { return nil }
        label = status.label
        switch status {
        case .preparing, .recording, .paused: canStop = !commandInFlight
        case .interrupted, .stopping, .idle, .completed, .failed: canStop = false
        }
    }
}
