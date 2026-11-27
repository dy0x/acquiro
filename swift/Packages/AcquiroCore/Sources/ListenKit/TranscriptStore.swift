import Foundation

public enum TranscriptStoreError: Error, Equatable, Sendable {
    case legacyFolder
    case sameFolder
    case unreadable(UUID)
}

public struct TranscriptStore: Sendable {
    public let directory: URL

    public static let writeOptions: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    public static var directoryAttributes: [FileAttributeKey: Any] {
        [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
    }

    public init(directory: URL, now: Date = Date()) throws {
        guard directory.lastPathComponent.caseInsensitiveCompare(Self.legacyFolderName) != .orderedSame else { throw TranscriptStoreError.legacyFolder }
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: Self.directoryAttributes)
        for session in try list() where session.endedAt == nil {
            try write(session.ending(at: now, interrupted: true))
        }
    }

    public func list() throws -> [TranscriptSession] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .compactMap { url -> TranscriptSession? in
                guard url.pathExtension == "json", let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) else { return nil }
                return try? load(id, from: url)
            }
            .sorted { ($0.startedAt, $0.id.uuidString) > ($1.startedAt, $1.id.uuidString) }
    }

    /// The session with this id, or nil when there is no file for it. A file that is there but
    /// is not a valid session for its name throws `unreadable`.
    public func read(_ id: UUID) throws -> TranscriptSession? {
        let url = url(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do { return try load(id, from: url) } catch { throw TranscriptStoreError.unreadable(id) }
    }

    public func save(_ session: TranscriptSession) throws {
        try write(session)
    }

    /// Removes the session's file. A session that is not there is not an error.
    public func delete(_ id: UUID) throws {
        let url = url(for: id)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    /// Removes sessions with no finished text, except `active`. Files that cannot be read are left alone.
    @discardableResult
    public func deleteEmptySessions(except active: UUID? = nil) throws -> Int {
        var removed = 0
        for session in try list() where session.id != active && session.finalSegments.isEmpty {
            try delete(session.id)
            removed += 1
        }
        return removed
    }

    static let legacyFolderName = "Transcripts"

    func url(for id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("json")
    }

    func write(_ session: TranscriptSession) throws {
        let data = try JSONEncoder().encode(session.keepingOnlyFinalSegments())
        try data.write(to: url(for: session.id), options: Self.writeOptions)
    }

    private func load(_ id: UUID, from url: URL) throws -> TranscriptSession {
        let session = try JSONDecoder().decode(TranscriptSession.self, from: Data(contentsOf: url))
        guard session.id == id else { throw TranscriptStoreError.unreadable(id) }
        return session
    }
}
