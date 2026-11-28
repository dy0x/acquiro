import Foundation

/// What the Live Activity shows for a recording: the Lock Screen and Dynamic Island read it, and
/// the app pushes it to ActivityKit when it changes. Its controls follow the recording bar on
/// Listen, so the bar and the activity never disagree. It changes only when the status, the
/// controls or the latest finished line do; the elapsed time is a system timer, not a value that
/// ticks.
public struct ListenLiveActivity: Hashable, Codable, Sendable {
    public enum Status: String, Hashable, Codable, Sendable {
        case preparing, listening, paused, saving
        /// The recording ended. The app ends the activity showing this.
        case saved, stopped
    }

    /// Wall time since the recording started, less the time spent paused. A timer counts up
    /// from `countingFrom`, stopped at `frozenAt` while paused, saving and after the end.
    public struct Elapsed: Hashable, Codable, Sendable {
        /// When the recording started. A different value means a different recording.
        public let startedAt: Date
        public let countingFrom: Date
        public let frozenAt: Date?
    }

    public let status: Status
    public let label: String
    /// Nil until the recording has started (while the Chinese model is preparing).
    public let elapsed: Elapsed?
    /// The transcript's newest finished line. Provisional text is still changing and is never shown.
    public let latestLine: String?
    public let isPaused: Bool
    public let canPauseResume: Bool
    public let canStop: Bool

    public var isFinished: Bool { status == .saved || status == .stopped }

    /// The activity for `snapshot`, carrying the elapsed time on from `previous`. Nil when there
    /// is nothing to show: no recording, or a preparation that was cancelled.
    static func next(after previous: ListenLiveActivity?, snapshot: ListenSnapshot?, commandInFlight: Bool,
                     now: Date) -> ListenLiveActivity? {
        guard let snapshot else { return nil }
        if let bar = RecordingBar(snapshot: snapshot, onListenTab: true, commandInFlight: commandInFlight) {
            guard case .pauseResume(let paused, let enabled) = bar.offer else { return nil }
            let status: Status = switch snapshot.status {
            case .preparing: .preparing
            case .recording: .listening
            case .paused: .paused
            default: .saving
            }
            return ListenLiveActivity(
                status: status, label: bar.label,
                elapsed: elapsed(previous: previous?.elapsed, session: snapshot.session, running: status == .listening, now: now),
                latestLine: latestLine(in: snapshot.session), isPaused: paused, canPauseResume: enabled, canStop: bar.canStop)
        }
        guard let previous, snapshot.status == .completed || snapshot.status == .failed else { return nil }
        if previous.isFinished { return previous }
        return ListenLiveActivity(
            status: snapshot.status == .completed ? .saved : .stopped, label: snapshot.status.label,
            elapsed: elapsed(previous: previous.elapsed, session: snapshot.session, running: false, now: now),
            latestLine: latestLine(in: snapshot.session) ?? previous.latestLine, isPaused: false, canPauseResume: false, canStop: false)
    }

    private static func elapsed(previous: Elapsed?, session: TranscriptSession?, running: Bool, now: Date) -> Elapsed? {
        guard let startedAt = session?.startedAt ?? previous?.startedAt else { return nil }
        guard let previous, previous.startedAt == startedAt else {
            return Elapsed(startedAt: startedAt, countingFrom: startedAt, frozenAt: running ? nil : now)
        }
        switch (previous.frozenAt, running) {
        case (nil, false):
            return Elapsed(startedAt: startedAt, countingFrom: previous.countingFrom, frozenAt: now)
        case (let frozenAt?, true):
            return Elapsed(startedAt: startedAt, countingFrom: previous.countingFrom.addingTimeInterval(now.timeIntervalSince(frozenAt)),
                           frozenAt: nil)
        default:
            return previous
        }
    }

    private static func latestLine(in session: TranscriptSession?) -> String? {
        guard let session else { return nil }
        // Only the newest segments can make the newest line, and a long recording has thousands.
        let line = TranscriptChunks.split(Array(session.finalSegments.suffix(8))).last?.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return line?.isEmpty == false ? line : nil
    }
}
