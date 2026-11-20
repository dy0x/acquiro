import Foundation
import BibleKit
import SettingsKit
import LibraryKit
import CredentialsKit

/// Imports the Flutter app's data into the Swift stores, following docs/swift-migration.md.
///
/// `run()` is safe at every launch: once the migration is complete or not needed it only
/// reads the stored report. Each store is staged, archived, written, read back and then
/// checkpointed, so an interrupted run resumes at the first unfinished store. Flutter keys,
/// files and Keychain items are never written or deleted. Existing Swift values win.
@MainActor public final class MigrationRunner {
    public static let stateKey = SwiftStoreKeys.migrationState
    /// Launches after the first on which an entitlement or other Keychain error is retried silently.
    public static let credentialRetryLimit = 3

    private let source: any LegacyPreferencesSource
    private let destinations: MigrationDestinations
    private let state: any CodableStore<MigrationReport>
    private let archive: any CodableStore<MigrationArchive>
    private let credentials: LegacyCredentialReader
    private let transcriptsDirectory: URL?
    private let bible: Bible?
    private let now: () -> Date

    /// `bible` validates library coordinates; nil leaves them unvalidated but still imported.
    public init(source: any LegacyPreferencesSource, destinations: MigrationDestinations,
                state: any CodableStore<MigrationReport>, archive: any CodableStore<MigrationArchive>,
                credentials: LegacyCredentialReader, transcriptsDirectory: URL?, bible: Bible?,
                now: @escaping () -> Date = Date.init) {
        self.source = source; self.destinations = destinations; self.state = state; self.archive = archive
        self.credentials = credentials; self.transcriptsDirectory = transcriptsDirectory
        self.bible = bible; self.now = now
    }

    /// The app's own domain, Application Support/Migration and Application Support/Transcripts.
    public static func live(bible: Bible?) -> MigrationRunner {
        let support = URL.applicationSupportDirectory
        return MigrationRunner(
            source: UserDefaultsLegacyPreferencesSource(), destinations: .userDefaults(),
            state: UserDefaultsMigrationStateStore(key: stateKey),
            archive: FileMigrationArchiveStore(directory: support.appendingPathComponent("Migration", isDirectory: true)),
            credentials: LegacyCredentialReader(),
            transcriptsDirectory: support.appendingPathComponent("Transcripts", isDirectory: true), bible: bible)
    }

    public func currentReport() -> MigrationReport? { (try? state.load()) ?? nil }

    /// Whether `run()` could still write the reader settings. While it could, the app must not
    /// read or save them, or it would show defaults the import is about to replace. Cheap: it
    /// reads the checkpoint and, before the first import, the legacy domain.
    public func mayStillImportReaderSettings() -> Bool {
        let report: MigrationReport?
        do { report = try state.load() } catch { return false } // run() fails without writing
        if let report {
            guard report.version <= MigrationReport.currentVersion else { return false }
            let status = report.step(.readerSettings).status
            return !status.isDone && status != .needsAttention
        }
        do { if try archive.load() != nil { return true } } catch { return false }
        guard let snapshot = try? source.snapshot() else { return false }
        return !snapshot.isEmpty || TranscriptInventory.hasFiles(in: transcriptsDirectory)
    }

    @discardableResult public func run() -> MigrationReport {
        var report: MigrationReport
        do { report = try state.load() ?? MigrationReport() } catch {
            // A corrupt checkpoint is left untouched rather than replaced by a fresh run.
            var failed = MigrationReport()
            failed.state = .failed(.stateUnreadable)
            return failed
        }
        // A checkpoint from a newer build is left untouched.
        if report.version > MigrationReport.currentVersion {
            report.state = .failed(.stateUnreadable)
            return report
        }
        if report.state == .complete { return report }
        let date = now()
        report.firstRunAt = report.firstRunAt ?? date
        report.lastRunAt = date

        var working: MigrationArchive
        do {
            guard let loaded = try loadArchive(firstRun: report.steps.allSatisfy { $0.status == .pending }, date: date) else {
                // Not saved: before first unlock the domain can read as empty, so every launch checks again.
                report.state = .notNeeded
                return report
            }
            working = loaded
        } catch { return finish(&report, .failed(error)) }
        report.obsoletePlaintextCredentialKeys = working.obsoleteCredentialKeys
        report.unreadableLegacyKeys = working.unreadableKeys
        report.otherLegacyKeyCount = working.otherKeyCount

        for step in MigrationStep.allCases where !report.step(step).status.isDone && report.step(step).status != .needsAttention {
            var entry = StepReport(step: step)
            do {
                var staged = try stage(step, values: working.legacyValues)
                if step == .credentials { applyAttempts(&staged, report: &report) }
                let before = working
                working.record(issues: staged.issues, collisions: staged.collisions)
                if working != before {
                    do { try archive.save(working) } catch { throw MigrationFailureReason.archiveUnwritable }
                }
                if let write = staged.write { try commit(write) }
                entry.status = staged.status
                entry.counts = staged.counts
                entry.reasons = staged.reasons
                entry.completedAt = staged.status == .complete ? date : nil
                if let statuses = staged.credentials { report.credentials = statuses }
                if let inventory = staged.transcripts { report.transcripts = inventory }
            } catch {
                entry.status = .failed(error as? MigrationFailureReason ?? .writeFailed)
            }
            report.update(entry)
            do { try state.save(report) } catch { return finish(&report, .failed(.stateUnwritable)) }
        }
        return finish(&report, Self.overall(report))
    }

    /// The owner accepts a failed or retrying store, so it no longer blocks completion.
    @discardableResult public func resolve(_ step: MigrationStep) -> MigrationReport? {
        // A checkpoint from a newer build would lose fields this build does not know.
        guard var report = currentReport(), report.version <= MigrationReport.currentVersion else { return nil }
        var entry = report.step(step)
        switch entry.status {
        case .failed(let reason): entry.status = .resolved(reason)
        case .retryLater, .pending, .needsAttention: entry.status = .resolved(nil)
        case .complete, .resolved: return report
        }
        report.update(entry)
        return finish(&report, Self.overall(report))
    }

    private static func overall(_ report: MigrationReport) -> MigrationOverallState {
        if report.steps.allSatisfy(\.status.isDone) { return .complete }
        if report.steps.contains(where: {
            switch $0.status {
            case .failed, .needsAttention: true
            default: false
            }
        }) { return .partial }
        return .pendingRetry
    }

    private func finish(_ report: inout MigrationReport, _ overall: MigrationOverallState) -> MigrationReport {
        report.state = overall
        if overall == .complete { report.completedAt = report.completedAt ?? now() }
        if overall != .failed(.stateUnwritable) {
            do { try state.save(report) } catch { report.state = .failed(.stateUnwritable) }
        }
        return report
    }

    /// The archived snapshot, created from the source on the first run. Nil means no legacy data.
    private func loadArchive(firstRun: Bool, date: Date) throws(MigrationFailureReason) -> MigrationArchive? {
        let existing: MigrationArchive?
        do { existing = try archive.load() } catch { throw .archiveUnreadable }
        if let existing {
            // An archive from a newer build is never decoded further or overwritten.
            guard existing.version <= MigrationArchive.currentVersion else { throw .archiveUnreadable }
            return existing
        }
        let snapshot: LegacyPreferencesSnapshot
        do { snapshot = try source.snapshot() } catch { throw .sourceUnreadable }
        if firstRun, snapshot.isEmpty, !TranscriptInventory.hasFiles(in: transcriptsDirectory) { return nil }
        let created = MigrationArchive(snapshot: snapshot, createdAt: date)
        do { try archive.save(created) } catch { throw .archiveUnwritable }
        return created
    }

    // MARK: Staging

    private enum Write {
        case reader(ReaderSettings), extended(ExtendedSettings), history(SearchHistory)
        case references(ReferenceCollection.Kind, ReferenceCollection)
    }

    private struct Staged {
        let step: MigrationStep
        var status: StepStatus = .complete
        var counts = StoreCounts()
        var reasons: [String: Int] = [:]
        var issues: [MigrationArchive.Issue] = []
        var collisions: [MigrationArchive.Collision] = []
        var write: Write?
        var credentials: [CredentialReport]?
        var transcripts: TranscriptInventory?

        mutating func issue(_ field: String, _ reason: UnresolvedReason, _ raw: StoredValue) {
            issues.append(.init(step: step, field: field, reason: reason, raw: raw))
            reasons[reason.rawValue, default: 0] += 1
        }
        mutating func collision(_ field: String, _ legacy: StoredValue) {
            collisions.append(.init(step: step, field: field, legacy: legacy))
            counts.collisions += 1
        }
        /// Unresolved library records stay in the store but are counted as quarantined.
        /// `legacyIndex` names the record by its position in the Flutter list.
        mutating func count(_ record: LibraryRecord, legacyIndex: Int? = nil) {
            switch record.reason {
            case nil, .unvalidatedCoordinate?: counts.imported += 1
            case let reason?:
                counts.quarantined += 1
                issue("\(legacyIndex ?? record.sourceIndex)", reason, record.raw)
            }
        }
    }

    private func stage(_ step: MigrationStep, values: [String: StoredValue]) throws -> Staged {
        switch step {
        case .readerSettings: try stageReader(values)
        case .extendedSettings: try stageExtended(values)
        case .savedVerses: try stageReferences(.savedVerses, kind: .savedVerses, key: "savedVerses", store: destinations.savedVerses, values: values)
        case .studyTabs: try stageReferences(.studyTabs, kind: .studyTabs, key: "readerBookmarks", store: destinations.studyTabs, values: values)
        case .searchHistory: try stageHistory(values)
        case .credentials: stageCredentials()
        case .transcripts: stageTranscripts()
        }
    }

    private func load<Value>(_ store: any CodableStore<Value>) throws(MigrationFailureReason) -> Value? {
        do { return try store.load() } catch { throw .destinationUnreadable }
    }

    /// Missing or malformed Flutter keys give Flutter's default, applied only to fields Swift
    /// has not stored. The reading position is never touched.
    private func stageReader(_ values: [String: StoredValue]) throws -> Staged {
        let (legacy, diagnostics) = LegacyReaderValues.decode(values)
        let current: ReaderSettings, initialized: Set<ReaderField>
        do { (current, initialized) = try destinations.reader.load() } catch { throw MigrationFailureReason.destinationUnreadable }
        var staged = Staged(step: .readerSettings), target = current
        for diagnostic in diagnostics { staged.issue(diagnostic.field, diagnostic.reason, diagnostic.raw) }
        for field in ReaderField.allCases {
            let raw = values[field.rawValue]
            let malformed = diagnostics.contains { $0.field == field.rawValue && $0.reason != .clamped }
            if initialized.contains(field) {
                guard let raw else { continue }
                if malformed { staged.counts.quarantined += 1 }
                else if field.matches(current, legacy) { staged.counts.imported += 1 }
                else { staged.collision(field.rawValue, raw) }
            } else {
                field.copy(from: legacy, to: &target)
                if raw == nil { staged.counts.defaulted += 1 }
                else if malformed { staged.counts.quarantined += 1 }
                else { staged.counts.imported += 1 }
            }
        }
        if initialized.count < ReaderField.allCases.count { staged.write = .reader(target) }
        return staged
    }

    /// Swift keys win. ExtendedSettings defaults equal Flutter's, so absent keys need no write.
    private func stageExtended(_ values: [String: StoredValue]) throws -> Staged {
        let legacy = ExtendedSettings(values: values)
        let existing = try load(destinations.extendedSettings)
        let swift = existing?.source ?? [:]
        var staged = Staged(step: .extendedSettings)
        for diagnostic in legacy.diagnostics { staged.issue(diagnostic.field, diagnostic.reason, diagnostic.raw) }
        let problems = Set(legacy.diagnostics.map(\.field))
        for (key, raw) in legacy.source.sorted(by: { $0.key < $1.key }) {
            if let value = swift[key], value != raw { staged.collision(key, raw) }
            else if problems.contains(key) { staged.counts.quarantined += 1 }
            else { staged.counts.imported += 1 }
        }
        let merged = ExtendedSettings(values: legacy.source.merging(swift) { _, swift in swift })
        if merged != existing { staged.write = .extended(merged) }
        return staged
    }

    /// Legacy records are appended after existing Swift records, matched by reference ID
    /// (or by raw value for records without a reference), so a rerun adds nothing twice.
    private func stageReferences(_ step: MigrationStep, kind: ReferenceCollection.Kind, key: String,
                                 store: any CodableStore<ReferenceCollection>, values: [String: StoredValue]) throws -> Staged {
        var staged = Staged(step: step)
        guard let raw = values[key] else { return staged }
        guard case .string(let json) = raw else {
            staged.issue(key, .wrongType, raw); staged.counts.quarantined = 1; return staged
        }
        let legacy = ReferenceCollection(json: json, kind: kind, bible: bible)
        guard case .array = legacy.source else {
            for diagnostic in legacy.diagnostics { staged.issue(key, diagnostic.reason, diagnostic.raw) }
            staged.counts.quarantined = 1
            return staged
        }
        for diagnostic in legacy.diagnostics {
            staged.issue(diagnostic.field, diagnostic.reason, diagnostic.raw); staged.counts.skipped += 1
        }
        let existing = try load(store)
        var base: [StoredValue] = []
        if let existing {
            guard case .array(let items) = existing.source else {
                // Swift holds a collection it cannot read. It wins; the archive keeps every legacy record.
                for record in legacy.records { staged.collision(record.id, record.raw) }
                return staged
            }
            base = items
        }
        let existingRecords = existing?.records ?? []
        let firstAppended = base.count
        var appended: [(index: Int, record: LibraryRecord)] = []
        for record in legacy.records {
            if let reference = record.reference, let swift = existingRecords.first(where: { $0.reference == reference }) {
                if swift.originalText == record.originalText { staged.count(record) } else { staged.collision(record.id, record.raw) }
            } else if record.reference == nil, base.contains(record.raw) {
                staged.count(record)
            } else {
                appended.append((base.count, record)); base.append(record.raw)
            }
        }
        guard !appended.isEmpty else { return staged }
        var merged = ReferenceCollection(source: .array(base), kind: kind, bible: bible)
        // Records that do not fit (tab limit, or a duplicate of a hidden Swift entry) stay out of
        // the Swift source, so a rerun cannot append them again. The archive keeps them.
        let keptIndexes = Set(merged.records.map(\.sourceIndex))
        for (index, record) in appended where !keptIndexes.contains(index) {
            let reason = merged.diagnostics.first { $0.field == "\(index)" }?.reason ?? .limitExceeded
            staged.issue("\(record.sourceIndex)", reason, record.raw); staged.counts.skipped += 1
        }
        let kept = appended.filter { keptIndexes.contains($0.index) }.map(\.record)
        guard !kept.isEmpty else { return staged }
        if kept.count < appended.count {
            merged = ReferenceCollection(source: .array(Array(base.prefix(firstAppended)) + kept.map(\.raw)), kind: kind, bible: bible)
        }
        merged.reorder(ids: existingRecords.map(\.id) + merged.records.filter { $0.sourceIndex >= firstAppended }.map(\.id))
        for (offset, record) in kept.enumerated() {
            if let stored = merged.records.first(where: { $0.sourceIndex == firstAppended + offset }) {
                staged.count(stored, legacyIndex: record.sourceIndex)
            }
        }
        staged.write = .references(kind, merged)
        return staged
    }

    /// Swift history stays first; legacy entries follow, deduplicated with Flutter's folding.
    private func stageHistory(_ values: [String: StoredValue]) throws -> Staged {
        var staged = Staged(step: .searchHistory)
        guard let raw = values["searchHistory"] else { return staged }
        guard case .array(let items) = raw else {
            staged.issue("searchHistory", .wrongType, raw); staged.counts.quarantined = 1; return staged
        }
        var strings: [String] = []
        for (index, item) in items.enumerated() {
            if let string = item.string { strings.append(string) }
            else { staged.issue("\(index)", .wrongType, item); staged.counts.quarantined += 1 }
        }
        let legacy = SearchHistory(strings)
        staged.counts.skipped = strings.count - legacy.entries.count
        let existing = try load(destinations.searchHistory)
        let result: SearchHistory
        if let existing {
            let swift = Dictionary(existing.entries.map { (SearchHistory.fold($0), $0) }, uniquingKeysWith: { first, _ in first })
            var added: [String] = []
            for entry in legacy.entries {
                if let match = swift[SearchHistory.fold(entry)] {
                    if match == entry { staged.counts.imported += 1 } else { staged.collision("searchHistory", .string(entry)) }
                } else { added.append(entry) }
            }
            result = SearchHistory(existing.source + added)
            let shown = Set(result.entries)
            for entry in added {
                if shown.contains(entry) { staged.counts.imported += 1 } else { staged.counts.skipped += 1 }
            }
        } else {
            result = legacy
            staged.counts.imported = legacy.entries.count
        }
        if result != existing { staged.write = .history(result) }
        return staged
    }

    /// Status only. The value is neither copied nor adopted; `availability` drops it at once.
    private func stageCredentials() -> Staged {
        var staged = Staged(step: .credentials)
        let statuses = CredentialAccount.allCases.map { account in
            CredentialReport(account: account.rawValue, status: CredentialStatus(credentials.availability(account)))
        }
        staged.credentials = statuses
        staged.status = statuses.allSatisfy(\.status.isFinal) ? .complete : .retryLater
        return staged
    }

    /// `locked` is retried indefinitely. Other failures are retried on the next
    /// `credentialRetryLimit` launches, then wait for the owner as `needsAttention`.
    /// The legacy item is never deleted, re-created or reported as missing.
    private func applyAttempts(_ staged: inout Staged, report: inout MigrationReport) {
        let statuses = staged.credentials ?? []
        let locked = statuses.contains { if case .locked = $0.status { true } else { false } }
        guard staged.status == .retryLater, !locked else { return }
        report.credentialAttempts += 1
        if report.credentialAttempts > Self.credentialRetryLimit { staged.status = .needsAttention }
    }

    private func stageTranscripts() -> Staged {
        var staged = Staged(step: .transcripts)
        guard let inventory = try? TranscriptInventory.count(in: transcriptsDirectory) else {
            // The directory could not be listed, for example before first unlock. Try next launch.
            staged.status = .retryLater
            return staged
        }
        staged.transcripts = inventory
        staged.counts.quarantined = inventory.malformed + inventory.unreadable
        if inventory.malformed > 0 { staged.reasons[UnresolvedReason.malformedJSON.rawValue] = inventory.malformed }
        if inventory.unreadable > 0 { staged.reasons["unreadable"] = inventory.unreadable }
        return staged
    }

    // MARK: Commit

    private func commit(_ write: Write) throws(MigrationFailureReason) {
        func attempt(_ body: () throws -> Void) throws(MigrationFailureReason) {
            do { try body() } catch { throw .writeFailed }
        }
        let matches: Bool
        switch write {
        case .reader(let settings):
            try attempt { try destinations.reader.save(settings) }
            matches = (try? destinations.reader.load())?.settings == settings
        case .extended(let settings):
            try attempt { try destinations.extendedSettings.save(settings) }
            matches = (try? destinations.extendedSettings.load()) == settings
        case .history(let history):
            try attempt { try destinations.searchHistory.save(history) }
            matches = (try? destinations.searchHistory.load()) == history
        case .references(let kind, let collection):
            let store = kind == .savedVerses ? destinations.savedVerses : destinations.studyTabs
            try attempt { try store.save(collection) }
            let loaded = (try? store.load()) ?? nil
            matches = loaded?.records.map(\.id) == collection.records.map(\.id)
                && loaded?.records.map(\.raw) == collection.records.map(\.raw)
        }
        guard matches else { throw .readbackMismatch }
    }
}

extension CredentialStatus {
    init(_ availability: CredentialAvailability) {
        switch availability {
        case .available: self = .found
        case .notFound: self = .notFound
        case .unavailable(.interactionNotAllowed(let status)): self = .locked(status)
        case .unavailable(.entitlementOrAccessError(let status)): self = .entitlementOrAccessError(status)
        case .unavailable(.invalidData): self = .invalidData
        case .unavailable(.other(let status)): self = .other(status)
        }
    }
}
