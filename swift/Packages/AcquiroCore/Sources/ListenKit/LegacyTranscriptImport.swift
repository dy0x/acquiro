import Foundation

/// What a legacy import did. Counts only: no ids, titles or text.
public struct LegacyImportReport: Equatable, Sendable {
    public enum SkipReason: String, CaseIterable, Sendable {
        /// Not named `<UUID>.json` (a stray file, a temporary file).
        case notASessionFile
        /// The Listen folder already has a session with this id. It is never overwritten, so
        /// a newer Swift version of the session wins, and an earlier copy is not copied again.
        case alreadyPresent
        /// Copied by an earlier run and since deleted in Listen. It stays deleted.
        case previouslyImported
        /// The file could not be read (for example before first unlock). Tried again next run.
        case unreadable
        /// The bytes are not a session `TranscriptSession` decodes: bad JSON, a missing
        /// required key, an empty locale, a backwards range or a date that is not ISO 8601.
        case malformed
        /// The id inside the file is not the file name's, so it would be saved under a
        /// different name than the one the session claims. Reported, never repaired.
        case idMismatch
    }

    public internal(set) var copied = 0
    /// Of the copied sessions, those with no end time that were closed as interrupted.
    public internal(set) var closedAsInterrupted = 0
    public internal(set) var skipped: [SkipReason: Int] = [:]

    public init() {}

    public var skippedTotal: Int { skipped.values.reduce(0, +) }
    public func skipped(_ reason: SkipReason) -> Int { skipped[reason] ?? 0 }

    mutating func skip(_ reason: SkipReason) { skipped[reason, default: 0] += 1 }
}

extension TranscriptStore {
    /// Copies the sessions the Flutter app saved into this store, once. The originals are only
    /// ever read.
    ///
    /// - A file is copied when it is named `<UUID>.json`, decodes as a `TranscriptSession`
    ///   (decoding is the check; the count the migration inventory shows is looser) and holds
    ///   the id in its name.
    /// - The copied file has the original bytes, not a re-encoding, so nothing the decoder
    ///   does not know about is lost. The one exception is a session with no end time: the
    ///   Flutter app would have closed it as interrupted the next time it opened, so it is
    ///   closed here, at `now`, the way opening the store closes one.
    /// - Nothing in the Listen folder is overwritten. A session that is already there is left
    ///   alone, and running the import again copies nothing new.
    /// - A session deleted from Listen after it was copied is not copied again: the ids copied
    ///   are kept in `legacy-import.json` in the Listen folder. A file that was skipped as
    ///   unreadable, malformed or mismatched is not recorded and is looked at again next run.
    /// - A file that cannot be read or decoded is counted and skipped; the rest are copied.
    ///
    /// A missing legacy folder is an empty report. A folder that exists but cannot be listed
    /// throws, so the caller can try again at the next launch.
    public func importLegacySessions(from legacyDirectory: URL, now: Date = Date()) throws -> LegacyImportReport {
        var report = LegacyImportReport()
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: legacyDirectory.path) else { return report }
        guard legacyDirectory.standardizedFileURL.resolvingSymlinksInPath() != directory.standardizedFileURL.resolvingSymlinksInPath() else {
            throw TranscriptStoreError.sameFolder
        }

        var imported = Self.readImportedIDs(in: directory)
        var manifestChanged = false
        var finished = false
        // A throw mid-loop (disk full) must still record what was copied, or a session the
        // owner deletes before the next launch would be copied back.
        defer { if !finished && manifestChanged { try? Self.writeImportedIDs(imported, in: directory) } }
        let urls = try fileManager.contentsOfDirectory(at: legacyDirectory, includingPropertiesForKeys: nil)
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        for url in urls {
            guard url.pathExtension == "json", let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) else {
                report.skip(.notASessionFile); continue
            }
            let destination = self.url(for: id)
            if fileManager.fileExists(atPath: destination.path) {
                // Also covers a crash between copying and recording the id.
                if imported.insert(id).inserted { manifestChanged = true }
                report.skip(.alreadyPresent); continue
            }
            if imported.contains(id) { report.skip(.previouslyImported); continue }
            guard let data = try? Data(contentsOf: url) else { report.skip(.unreadable); continue }
            guard let session = try? JSONDecoder().decode(TranscriptSession.self, from: data) else {
                report.skip(.malformed); continue
            }
            guard session.id == id else { report.skip(.idMismatch); continue }
            // Atomic writes cannot be combined with `withoutOverwriting`; the check above is
            // enough because the import is the only writer of a session it has not copied yet.
            try data.write(to: destination, options: Self.writeOptions)
            imported.insert(id); manifestChanged = true
            report.copied += 1
            if session.endedAt == nil {
                try write(session.ending(at: now, interrupted: true))
                report.closedAsInterrupted += 1
            }
        }
        finished = true
        if manifestChanged { try Self.writeImportedIDs(imported, in: directory) }
        return report
    }

    // MARK: The record of ids already copied

    private static let manifestName = "legacy-import.json"

    private struct Manifest: Codable { var version = 1; var copied: [String] }

    /// A missing or unreadable record counts as empty: the worst case is that a session the
    /// owner deleted comes back once.
    private static func readImportedIDs(in directory: URL) -> Set<UUID> {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(manifestName)),
              let manifest = try? JSONDecoder().decode(Manifest.self, from: data) else { return [] }
        return Set(manifest.copied.compactMap { UUID(uuidString: $0) })
    }

    private static func writeImportedIDs(_ ids: Set<UUID>, in directory: URL) throws {
        let manifest = Manifest(copied: ids.map(\.uuidString).sorted())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: directory.appendingPathComponent(manifestName), options: writeOptions)
    }
}
