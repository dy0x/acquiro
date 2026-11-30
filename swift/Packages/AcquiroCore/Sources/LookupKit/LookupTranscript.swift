import Foundation
import ListenKit

/// Lookup texts made once from the same lines the transcript shows.
public struct LookupTranscript: Sendable {
    public let id: UUID
    public let lines: TranscriptLines
    public let texts: [LookupText]
    private let byID: [String: LookupText]

    public func text(for id: String) -> LookupText { byID[id]! }

    public init(lines: TranscriptLines, session: UUID, title: String) {
        id = session
        self.lines = lines
        texts = lines.lines.map { .passage($0, session: session, sessionTitle: title) }
        byID = Dictionary(uniqueKeysWithValues: zip(lines.lines.map(\.segment.id), texts))
    }
}
