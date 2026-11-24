import Foundation

public struct SavedTranscriptRow: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let title: String
    public let detail: String
    public let status: String?
}

public enum SavedTranscripts {
    public static func rows(_ sessions: [TranscriptSession], snapshot: ListenSnapshot?,
                            timeZone: TimeZone = .current) -> [SavedTranscriptRow] {
        let active = activeID(snapshot)
        return sessions
            .filter { $0.id != active }
            .sorted { ($0.startedAt, $0.id.uuidString) > ($1.startedAt, $1.id.uuidString) }
            .map { row($0, timeZone: timeZone) }
    }

    public static func canDelete(_ id: UUID, snapshot: ListenSnapshot?) -> Bool {
        activeID(snapshot) != id
    }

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
