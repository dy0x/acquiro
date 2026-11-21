import Foundation

public enum TranscriptStoreError: Error, Equatable, Sendable {
    /// The caller asked for the legacy `Transcripts` folder. A file there marks the install as
    /// a Flutter one (`MigrationKit` checks it at every launch), so Listen never writes to it.
    case legacyFolder
    /// The legacy import was pointed at the store's own folder.
    case sameFolder
    /// A session file exists but is not a valid session for its name: it cannot be decoded, or
    /// the id inside it is not the one in the file name.
    case unreadable(UUID)
}

/// Saved listening sessions: one JSON file per session, named `<UUID>.json`, in a folder the
/// caller chooses (the app passes `Application Support/Listen`, never `Transcripts`).
///
/// - Only final segments are saved; provisional text never reaches the disk.
/// - Writes are atomic and protected until first unlock, so a locked phone can keep writing.
/// - Ids are `UUID`s, so a file name cannot leave the folder.
/// - Opening the store closes any session that has no end time as interrupted: the app was
///   killed or crashed while it was listening.
/// - The folder is in device backups. The Flutter store excluded its folder; the owner decided
///   (2026-11-21) that a new phone should not lose every transcript. Do not set
///   `isExcludedFromBackup` here, and do not set it on the folder elsewhere.
///
/// The store is as strict as the Flutter plugin about a session it is asked to read, and more
/// forgiving about the folder as a whole: `list()` skips a file it cannot read, so one bad file
/// does not hide the rest. A skipped file stays on disk untouched.
public struct TranscriptStore: Sendable {
    public let directory: URL

    /// What every write uses. Public so the values the privacy text relies on are checked.
    public static let writeOptions: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    public static var directoryAttributes: [FileAttributeKey: Any] {
        [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
    }

    /// Creates the folder if needed and closes unfinished sessions at `now`. Throws if the
    /// folder cannot be created or listed, or a session cannot be closed.
    public init(directory: URL, now: Date = Date()) throws {
        guard directory.lastPathComponent.caseInsensitiveCompare(Self.legacyFolderName) != .orderedSame else { throw TranscriptStoreError.legacyFolder }
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: Self.directoryAttributes)
        for session in try list() where session.endedAt == nil {
            try write(session.ending(at: now, interrupted: true))
        }
    }

    /// Saved sessions, newest first (equal start times fall back to the id so the order is
    /// stable). Files that are not `<UUID>.json`, cannot be read or hold another id are skipped.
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

    /// Saves the session's final segments. The session on disk is replaced whole.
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

    // MARK: Internals shared with the legacy import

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
