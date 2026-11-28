import Foundation

public struct SavedTranscriptRow: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let title: String
    public let detail: String
    public let status: String?
}

public enum SavedTranscripts {
    public static func rows(_ sessions: [TranscriptSession], timeZone: TimeZone = .current) -> [SavedTranscriptRow] {
        sessions
            .sorted { ($0.startedAt, $0.id.uuidString) > ($1.startedAt, $1.id.uuidString) }
            .map { row($0, timeZone: timeZone) }
    }

    public static func copyText(_ session: TranscriptSession) -> String {
        session.plainText
    }

    private static func row(_ session: TranscriptSession, timeZone: TimeZone) -> SavedTranscriptRow {
        let count = TranscriptChunks.split(session.finalSegments).count
        var parts = [TranscriptFormatting.sessionDate(session.startedAt, in: timeZone)]
        if let end = session.endedAt { parts.append(TranscriptFormatting.duration(end.timeIntervalSince(session.startedAt))) }
        parts.append(count == 1 ? "1 line" : "\(count) lines")
        return SavedTranscriptRow(id: session.id, title: session.title, detail: parts.joined(separator: " · "),
                                  status: session.interrupted ? "Interrupted" : nil)
    }
}
