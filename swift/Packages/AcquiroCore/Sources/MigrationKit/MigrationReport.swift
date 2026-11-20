import Foundation
import SettingsKit

/// Each store is imported, checkpointed and reported on its own.
public enum MigrationStep: String, Codable, CaseIterable, Sendable {
    case readerSettings, extendedSettings, savedVerses, studyTabs, searchHistory, credentials, transcripts
}

public enum MigrationFailureReason: String, Codable, Error, Sendable {
    case stateUnreadable, stateUnwritable, sourceUnreadable, archiveUnreadable, archiveUnwritable
    case destinationUnreadable, writeFailed, readbackMismatch
    /// A reason saved by another build. A failed step is retried at the next run either way.
    case unrecognized

    public init(from decoder: any Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unrecognized
    }
}

/// Every legacy item lands in one bucket. Counts never include values.
public struct StoreCounts: Codable, Equatable, Sendable {
    /// Written to Swift, or already present there with the same content.
    public var imported = 0
    /// A missing Flutter key whose Flutter default was applied to an uninitialized Swift field.
    public var defaulted = 0
    /// Dropped the way Flutter drops it (duplicates, tab and history limits). The archive keeps it.
    public var skipped = 0
    /// Kept in the archive (and, for library records, as an unresolved record) but not usable.
    public var quarantined = 0
    /// Swift already held a different value. Swift wins; the archive keeps the legacy value.
    public var collisions = 0
    public init() {}
}

public enum StepStatus: Codable, Equatable, Sendable {
    case pending, complete
    /// A transient condition, such as a locked Keychain. The next run tries again.
    case retryLater
    case failed(MigrationFailureReason)
    /// Retries are exhausted. The step waits for the owner and is not retried silently.
    case needsAttention
    /// The owner accepted a failure, so it no longer blocks completion.
    case resolved(MigrationFailureReason?)
    public var isDone: Bool {
        switch self {
        case .complete, .resolved: true
        default: false
        }
    }
}

public struct StepReport: Codable, Equatable, Sendable {
    public let step: MigrationStep
    public var status: StepStatus = .pending
    public var counts = StoreCounts()
    /// Reason codes and how many items carry each.
    public var reasons: [String: Int] = [:]
    public var completedAt: Date?
}

/// A locked device is a retry, never evidence that a credential is missing.
public enum CredentialStatus: Codable, Equatable, Sendable {
    case found, notFound, locked(Int32), entitlementOrAccessError(Int32), invalidData, other(Int32)
    public var isFinal: Bool {
        switch self {
        case .found, .notFound, .invalidData: true
        case .locked, .entitlementOrAccessError, .other: false
        }
    }
}

public struct CredentialReport: Codable, Equatable, Sendable {
    public let account: String
    public let status: CredentialStatus
}

/// Transcripts stay in place; the Listen store (Milestone 3) reads them.
public struct TranscriptInventory: Codable, Equatable, Sendable {
    public var readable = 0
    public var malformed = 0
    /// Readable sessions with no end time. Flutter's store would have closed them on open.
    public var unfinished = 0
    /// Files whose name is not `<UUID>.json`.
    public var otherFiles = 0
    /// `<UUID>.json` entries that could not be read, such as a directory or a permission error.
    public var unreadable = 0
}

public enum MigrationOverallState: Codable, Equatable, Sendable {
    case notNeeded, complete, partial, pendingRetry
    case failed(MigrationFailureReason)
}

/// What the status screen displays. It never holds a credential or a legacy value.
public struct MigrationReport: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var version = MigrationReport.currentVersion
    public var state: MigrationOverallState?
    public var firstRunAt: Date?
    public var lastRunAt: Date?
    public var completedAt: Date?
    public var steps: [StepReport] = MigrationStep.allCases.map { StepReport(step: $0) }
    public var credentials: [CredentialReport] = []
    /// Runs that saw an entitlement or other Keychain error (not a locked device).
    public var credentialAttempts = 0
    public var obsoletePlaintextCredentialKeys: [String] = []
    public var unreadableLegacyKeys: [String] = []
    public var otherLegacyKeyCount = 0
    public var transcripts: TranscriptInventory?
    public init() {}

    public func step(_ step: MigrationStep) -> StepReport { steps.first { $0.step == step } ?? StepReport(step: step) }
    mutating func update(_ report: StepReport) {
        if let index = steps.firstIndex(where: { $0.step == report.step }) { steps[index] = report } else { steps.append(report) }
    }

    public var unresolvedByReason: [String: Int] {
        steps.reduce(into: [:]) { result, step in result.merge(step.reasons, uniquingKeysWith: +) }
    }

    /// Counts and reason codes only, safe for logs.
    public var logSummary: String {
        let state = self.state.map { "\($0)" } ?? "notRun"
        let lines = steps.map { s in
            "\(s.step.rawValue) \(s.status) imported=\(s.counts.imported) defaulted=\(s.counts.defaulted) skipped=\(s.counts.skipped) quarantined=\(s.counts.quarantined) collisions=\(s.counts.collisions) reasons=\(s.reasons.sorted { $0.key < $1.key })"
        }
        return (["migration \(state)"] + lines).joined(separator: "\n")
    }
}

/// Checkpoints persist as the report itself under `MigrationRunner.stateKey`.
public typealias UserDefaultsMigrationStateStore = UserDefaultsCodableStore<MigrationReport>
public typealias InMemoryMigrationStateStore = InMemoryCodableStore<MigrationReport>

/// Older checkpoints lack later fields; missing keys take their defaults instead of throwing,
/// which would otherwise leave a permanent `failed(stateUnreadable)`.
extension MigrationReport {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let empty = MigrationReport()
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? empty.version
        state = try c.decodeIfPresent(MigrationOverallState.self, forKey: .state)
        firstRunAt = try c.decodeIfPresent(Date.self, forKey: .firstRunAt)
        lastRunAt = try c.decodeIfPresent(Date.self, forKey: .lastRunAt)
        completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
        steps = try c.decodeIfPresent([StepReport].self, forKey: .steps) ?? empty.steps
        credentials = try c.decodeIfPresent([CredentialReport].self, forKey: .credentials) ?? []
        credentialAttempts = try c.decodeIfPresent(Int.self, forKey: .credentialAttempts) ?? 0
        obsoletePlaintextCredentialKeys = try c.decodeIfPresent([String].self, forKey: .obsoletePlaintextCredentialKeys) ?? []
        unreadableLegacyKeys = try c.decodeIfPresent([String].self, forKey: .unreadableLegacyKeys) ?? []
        otherLegacyKeyCount = try c.decodeIfPresent(Int.self, forKey: .otherLegacyKeyCount) ?? 0
        transcripts = try c.decodeIfPresent(TranscriptInventory.self, forKey: .transcripts)
    }
}

extension TranscriptInventory {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        readable = try c.decodeIfPresent(Int.self, forKey: .readable) ?? 0
        malformed = try c.decodeIfPresent(Int.self, forKey: .malformed) ?? 0
        unfinished = try c.decodeIfPresent(Int.self, forKey: .unfinished) ?? 0
        otherFiles = try c.decodeIfPresent(Int.self, forKey: .otherFiles) ?? 0
        unreadable = try c.decodeIfPresent(Int.self, forKey: .unreadable) ?? 0
    }
}
