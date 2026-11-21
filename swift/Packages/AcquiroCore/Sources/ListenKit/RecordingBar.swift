/// The strip above the tab bar while a transcript is recording and the user is on another tab:
/// the status, "Return to transcript" and Stop. Follows Flutter's `_RecordingBar`
/// (`lib/widgets/app_shell.dart`): shown for every active status outside Listen, and Stop is
/// unavailable while the session is already saving or a command is in flight.
public struct RecordingBar: Equatable, Sendable {
    public let label: String
    public let canStop: Bool

    /// Nil when there is nothing to show: no active session, or Listen is on screen and has its own
    /// controls.
    public init?(snapshot: ListenSnapshot?, onListenTab: Bool, commandInFlight: Bool = false) {
        guard let status = snapshot?.status, status.isActive, !onListenTab else { return nil }
        label = status.label
        switch status {
        case .preparing, .recording, .paused: canStop = !commandInFlight
        case .interrupted, .stopping, .idle, .completed, .failed: canStop = false
        }
    }
}
