import Foundation
import SettingsKit

/// Private recovery record. It holds only allowlisted, non-secret legacy values.
public struct MigrationArchive: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var version = MigrationArchive.currentVersion
    public var createdAt: Date
    /// The snapshot every run imports from, so a resumed run sees the same input.
    public var legacyValues: [String: StoredValue]
    public var unreadableKeys: [String]
    public var obsoleteCredentialKeys: [String]
    public var otherKeyCount: Int
    public var issues: [Issue] = []
    public var collisions: [Collision] = []

    public struct Issue: Codable, Equatable, Sendable {
        public let step: MigrationStep
        public let field: String
        public let reason: UnresolvedReason
        public let raw: StoredValue
    }
    /// The legacy value that lost to an existing Swift value.
    public struct Collision: Codable, Equatable, Sendable {
        public let step: MigrationStep
        public let field: String
        public let legacy: StoredValue
    }

    init(snapshot: LegacyPreferencesSnapshot, createdAt: Date) {
        self.createdAt = createdAt
        legacyValues = snapshot.values
        unreadableKeys = snapshot.unreadableKeys
        obsoleteCredentialKeys = snapshot.obsoleteCredentialKeys
        otherKeyCount = snapshot.otherKeyCount
    }

    mutating func record(issues new: [Issue], collisions newCollisions: [Collision]) {
        for issue in new where !issues.contains(issue) { issues.append(issue) }
        for collision in newCollisions where !collisions.contains(collision) { collisions.append(collision) }
    }
}

/// JSON file in a private directory, by default Application Support/Migration.
@MainActor public final class FileMigrationArchiveStore: CodableStore {
    public let fileURL: URL
    public init(directory: URL) { fileURL = directory.appendingPathComponent("archive-v1.json") }

    public func load() throws -> MigrationArchive? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        return try JSONDecoder().decode(MigrationArchive.self, from: Data(contentsOf: fileURL))
    }
    public func save(_ value: MigrationArchive) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(value).write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
public typealias InMemoryMigrationArchiveStore = InMemoryCodableStore<MigrationArchive>
