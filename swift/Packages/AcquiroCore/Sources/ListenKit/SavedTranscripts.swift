import Foundation

/// One saved session as the Saved Transcripts list shows it.
public struct SavedTranscriptRow: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let title: String
    /// `d/M/yyyy HH:mm · <duration> · N passages`. The duration is left out for a session with no
    /// end time, which the store closes at launch, so in practice it is always there.
    public let detail: String
    /// "Interrupted" for a session an interruption, a failure or a quit cut short; nil otherwise.
    public let status: String?
}

/// What the Saved Transcripts list and screen decide, without the views: which sessions show and
/// in what order, the words on each row, when Delete is offered and what Copy copies. Flutter's
/// `SavedTranscriptsScreen` and `SavedTranscriptScreen` (`lib/screens/listen_screen.dart`), with a
/// duration on each row and "1 passage" in the singular.
public enum SavedTranscripts {
    /// Newest first, without the session being recorded (it is on the Listen screen, and it cannot
    /// be deleted). A session that has finished, failed or been stopped is listed.
    public static func rows(_ sessions: [TranscriptSession], snapshot: ListenSnapshot?,
                            timeZone: TimeZone = .current) -> [SavedTranscriptRow] {
        let active = activeID(snapshot)
        return sessions
            .filter { $0.id != active }
            .sorted { ($0.startedAt, $0.id.uuidString) > ($1.startedAt, $1.id.uuidString) }
            .map { row($0, timeZone: timeZone) }
    }

    /// False only for the session being prepared, recorded, paused or saved. `ListenSession`
    /// refuses that deletion too; this keeps the button from being offered.
    public static func canDelete(_ id: UUID, snapshot: ListenSnapshot?) -> Bool {
        activeID(snapshot) != id
    }

    /// What Copy puts on the clipboard: the final text, one passage per line.
    public static func copyText(_ session: TranscriptSession) -> String {
        session.plainText
    }

    private static func activeID(_ snapshot: ListenSnapshot?) -> UUID? {
        guard let snapshot, snapshot.status.isActive else { return nil }
        return snapshot.session?.id
    }

    private static func row(_ session: TranscriptSession, timeZone: TimeZone) -> SavedTranscriptRow {
        let count = session.finalSegments.count
        var parts = [TranscriptFormatting.sessionDate(session.startedAt, in: timeZone)]
        if let end = session.endedAt { parts.append(TranscriptFormatting.duration(end.timeIntervalSince(session.startedAt))) }
        parts.append(count == 1 ? "1 passage" : "\(count) passages")
        return SavedTranscriptRow(id: session.id, title: session.title, detail: parts.joined(separator: " · "),
                                  status: session.interrupted ? "Interrupted" : nil)
    }
}
