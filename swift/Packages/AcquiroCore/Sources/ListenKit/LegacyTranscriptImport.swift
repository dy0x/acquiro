import Foundation

public struct LegacyImportReport: Equatable, Sendable {
    public enum SkipReason: String, CaseIterable, Sendable {
        case notASessionFile
        case alreadyPresent
        case previouslyImported
        case unreadable
        case malformed
        case idMismatch
    }

    public internal(set) var copied = 0
    public internal(set) var closedAsInterrupted = 0
    public internal(set) var skipped: [SkipReason: Int] = [:]

    public init() {}

    public var skippedTotal: Int { skipped.values.reduce(0, +) }
    public func skipped(_ reason: SkipReason) -> Int { skipped[reason] ?? 0 }

    mutating func skip(_ reason: SkipReason) { skipped[reason, default: 0] += 1 }
}

extension TranscriptStore {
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
        defer { if !finished && manifestChanged { try? Self.writeImportedIDs(imported, in: directory) } }
        let urls = try fileManager.contentsOfDirectory(at: legacyDirectory, includingPropertiesForKeys: nil)
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        for url in urls {
            guard url.pathExtension == "json", let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) else {
                report.skip(.notASessionFile); continue
            }
            let destination = self.url(for: id)
            if fileManager.fileExists(atPath: destination.path) {
                if imported.insert(id).inserted { manifestChanged = true }
                report.skip(.alreadyPresent); continue
            }
            if imported.contains(id) { report.skip(.previouslyImported); continue }
            guard let data = try? Data(contentsOf: url) else { report.skip(.unreadable); continue }
            guard let session = try? JSONDecoder().decode(TranscriptSession.self, from: data) else {
                report.skip(.malformed); continue
            }
            guard session.id == id else { report.skip(.idMismatch); continue }
            // Atomic writes cannot be combined with `withoutOverwriting`.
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

    private static let manifestName = "legacy-import.json"

    private struct Manifest: Codable { var version = 1; var copied: [String] }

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
