import Foundation
import SettingsKit

/// What the "Data from the old app" screen shows, in plain words, built from a
/// `MigrationReport`. It holds counts, reason codes and credential states, never a value.
public struct MigrationStatusSummary: Equatable, Sendable {
    public enum Tone: Equatable, Sendable { case neutral, done, waiting, attention }

    public struct Line: Equatable, Sendable, Identifiable {
        public let title: String
        public let value: String
        public var id: String { title }
    }

    public struct Store: Equatable, Sendable, Identifiable {
        public let step: MigrationStep
        public let title: String
        public let status: String
        public let tone: Tone
        /// Non-zero counts only, such as "3 imported".
        public let counts: [String]
        /// Why items were skipped or set aside, with how many carry each reason.
        public let notes: [Line]
        public var id: MigrationStep { step }
    }

    public let headline: String
    public let detail: String
    public let tone: Tone
    public let lastRun: Date?
    public let stores: [Store]
    public let keptForLater: [Line]
    public let credentials: [Line]
    public let credentialNote: String?
    public let transcripts: [Line]
    /// Steps the owner can accept as they are, so they stop blocking completion.
    public let resolvable: [MigrationStep]
    public let canRetry: Bool
    /// Whether the reader's settings button should carry a dot: the import is waiting on
    /// a retry or on the owner. It never blocks reading.
    public let needsAttention: Bool

    /// `extended` is the stored extended settings, used to name a reading language or
    /// English versions this app cannot show yet. Pass nil when it could not be read.
    public init(report: MigrationReport?, extended: ExtendedSettings?) {
        let state = report?.state
        (headline, detail, tone) = Self.overall(state)
        lastRun = report?.lastRunAt
        needsAttention = switch state {
        case .partial?, .pendingRetry?, .failed?: true
        default: false
        }
        // An unreadable checkpoint comes back as an empty placeholder report, whose steps
        // would all read "Not started".
        let imported = report != nil && state != .notNeeded && state != .failed(.stateUnreadable)
        guard let report, imported else {
            stores = []; keptForLater = []; credentials = []; credentialNote = nil; transcripts = []
            resolvable = []; canRetry = state != .complete
            return
        }
        stores = report.steps.map(Self.store)
        keptForLater = Self.keptForLater(report, extended: report.step(.extendedSettings).status.isDone ? extended : nil)
        let credentialsStep = report.step(.credentials).status
        credentials = report.credentials.map { Line(title: Self.accountTitle($0.account), value: Self.credentialText($0.status, step: credentialsStep)) }
        let obsolete = report.obsoletePlaintextCredentialKeys.count
        credentialNote = obsolete == 0 ? nil
            : "The old app also left \(obsolete) unprotected key \(obsolete == 1 ? "entry" : "entries") from an earlier version. This app does not read \(obsolete == 1 ? "it" : "them")."
        transcripts = report.transcripts.map(Self.transcriptLines) ?? []
        resolvable = report.steps.filter {
            switch $0.status {
            case .failed, .needsAttention: true
            default: false
            }
        }.map(\.step)
        canRetry = state != .complete
    }

    // MARK: Overall

    private static func overall(_ state: MigrationOverallState?) -> (String, String, Tone) {
        switch state {
        case nil:
            ("Not checked yet", "The app looks for the old app's data each time it opens.", .neutral)
        case .notNeeded?:
            ("Nothing to import", "No data from the old app was found on this phone.", .neutral)
        case .complete?:
            ("Import complete", "Everything the old app saved has been brought across or accounted for below.", .done)
        case .partial?:
            ("Partly imported", "Some data could not be imported. The old app's copy is still on this phone.", .attention)
        case .pendingRetry?:
            ("Will try again", "Some data could not be read yet, usually because the phone was locked. The app tries again each time it opens.", .waiting)
        case .failed(let reason)?:
            ("Import failed", "\(failureText(reason).capitalizedFirst). The old app's data has not been changed.", .attention)
        }
    }

    /// Short reasons that read after "Failed: ".
    static func failureText(_ reason: MigrationFailureReason) -> String {
        switch reason {
        case .stateUnreadable: "the import record could not be read"
        case .stateUnwritable: "the import record could not be saved"
        case .sourceUnreadable: "the old app's settings could not be read"
        case .archiveUnreadable: "the backup copy could not be read"
        case .archiveUnwritable: "the backup copy could not be saved"
        case .destinationUnreadable: "this app's own data could not be read"
        case .writeFailed: "the data could not be saved"
        case .readbackMismatch: "the saved data did not match when checked"
        case .unrecognized: "an error from another version of the app"
        }
    }

    // MARK: Stores

    public static func title(of step: MigrationStep) -> String {
        switch step {
        case .readerSettings: "Reader settings"
        case .extendedSettings: "Other settings"
        case .savedVerses: "Saved verses"
        case .studyTabs: "Study tabs"
        case .searchHistory: "Search history"
        case .credentials: "API keys"
        case .transcripts: "Transcripts"
        }
    }

    private static func store(_ report: StepReport) -> Store {
        let (status, tone): (String, Tone) = switch report.status {
        case .pending: ("Not started", .neutral)
        case .complete: ("Done", .done)
        case .retryLater: ("Will try again", .waiting)
        case .failed(let reason): ("Failed: \(failureText(reason))", .attention)
        case .needsAttention: ("Needs attention", .attention)
        case .resolved: ("Marked as resolved", .done)
        }
        let c = report.counts
        let kept = report.reasons[UnresolvedReason.unavailableCoordinate.rawValue] ?? 0
        let setAside = max(0, c.quarantined - kept)
        let counts = [
            (c.imported, "imported"), (c.defaulted, "set to the old app's default"), (c.skipped, "skipped"),
            (kept, "kept for later"), (setAside, "set aside"), (c.collisions, "kept this app's newer value"),
        ].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
        let notes = report.reasons
            .filter { $0.key != UnresolvedReason.unavailableCoordinate.rawValue && $0.value > 0 }
            .sorted { $0.key < $1.key }
            .map { Line(title: reasonText($0.key), value: "\($0.value)") }
        return Store(step: report.step, title: title(of: report.step), status: status, tone: tone, counts: counts, notes: notes)
    }

    /// Reason codes from the report in plain words. Unknown codes are shown as they are.
    static func reasonText(_ code: String) -> String {
        guard let reason = UnresolvedReason(rawValue: code) else {
            return code == "unreadable" ? "File could not be read" : "Other (\(code))"
        }
        switch reason {
        case .malformedJSON: return "Damaged data"
        case .wrongType: return "Unexpected kind of value"
        case .unknownBook: return "Unknown book"
        case .invalidCoordinate: return "Chapter or verse out of range"
        case .unavailableCoordinate: return "Verse not in this app's Chinese Bible"
        case .unvalidatedCoordinate: return "Not checked against the Bible"
        case .unknownEnum: return "Option this app does not know"
        case .clamped: return "Text size moved into the 14–32 pt range"
        case .duplicate: return "Duplicate"
        case .limitExceeded: return "Over the old app's limit"
        }
    }

    // MARK: Kept for later

    private static func keptForLater(_ report: MigrationReport, extended: ExtendedSettings?) -> [Line] {
        var lines: [Line] = []
        for step in [MigrationStep.savedVerses, .studyTabs] {
            let count = report.step(step).reasons[UnresolvedReason.unavailableCoordinate.rawValue] ?? 0
            guard count > 0 else { continue }
            lines.append(Line(title: title(of: step), value: "\(count) not in this app's Chinese Bible"))
        }
        guard let extended else { return lines }
        if extended.source["targetLang"] != nil, extended.language != .chineseCUV {
            lines.append(Line(title: "Reading language", value: languageTitle(extended.language)))
        }
        // Flutter's default list (KJV only) is not worth listing; a version this app cannot show yet is.
        let hasVersions = extended.source["englishBibleVersions"] != nil || extended.source["englishBibleVersion"] != nil
        let waiting = extended.englishVersions.filter { $0.bibleVersion == nil }
        if hasVersions, extended.englishVersions != [.kjv], !waiting.isEmpty {
            lines.append(Line(title: "English versions", value: waiting.map(versionTitle).joined(separator: ", ")))
        }
        return lines
    }

    static func languageTitle(_ language: TargetLanguage) -> String {
        switch language {
        case .chineseCUV: "Chinese"
        case .ancientGreek: "Ancient Greek"
        case .hebrew: "Hebrew"
        case .latin: "Latin"
        }
    }

    static func versionTitle(_ version: EnglishVersion) -> String {
        switch version {
        case .kjv: "KJV"
        case .asv: "ASV"
        case .douayRheims: "Douay-Rheims"
        case .bsb: "BSB"
        }
    }

    // MARK: Credentials and transcripts

    static func accountTitle(_ account: String) -> String {
        switch account {
        case "openAiApiKey": "OpenAI key"
        case "deepSeekApiKey": "DeepSeek key"
        default: account
        }
    }

    static func credentialText(_ status: CredentialStatus, step: StepStatus) -> String {
        switch status {
        case .found: return "Found"
        case .notFound: return "Not found"
        case .locked: return "Phone locked, will retry"
        case .invalidData: return "Found but unreadable"
        case .entitlementOrAccessError(let code), .other(let code):
            switch step {
            case .needsAttention: return "Needs attention (error \(code))"
            case .resolved: return "Could not be read (error \(code))"
            default: return "Could not be read, will retry (error \(code))"
            }
        }
    }

    private static func transcriptLines(_ inventory: TranscriptInventory) -> [Line] {
        var lines = [Line(title: "Found", value: "\(inventory.readable)"),
                     Line(title: "Could not be read", value: "\(inventory.malformed + inventory.unreadable)")]
        if inventory.unfinished > 0 { lines.append(Line(title: "Not stopped in the old app", value: "\(inventory.unfinished)")) }
        if inventory.otherFiles > 0 { lines.append(Line(title: "Other files", value: "\(inventory.otherFiles)")) }
        return lines
    }
}

extension RehearsalKeyCheck {
    public var accountTitle: String { MigrationStatusSummary.accountTitle(account.rawValue) }
    public var resultText: String {
        switch result {
        case .matches: "Matches"
        case .doesNotMatch: "Does not match"
        case .notFound: "Not found"
        case .phoneLocked: "Phone locked"
        case .couldNotRead: "Could not read"
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
