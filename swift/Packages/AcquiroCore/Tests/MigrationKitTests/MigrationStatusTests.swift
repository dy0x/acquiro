import Foundation
import Testing
import Security
import SettingsKit
import CredentialsKit
@testable import MigrationKit

@MainActor @Suite struct MigrationStatusTests {
    @Test(arguments: [
        (nil, "Not checked yet"), (.notNeeded, "Nothing to import"), (.complete, "Import complete"),
        (.partial, "Partly imported"), (.pendingRetry, "Will try again"), (.failed(.writeFailed), "Import failed"),
    ] as [(MigrationOverallState?, String)])
    func overallStateInPlainWords(state: MigrationOverallState?, headline: String) {
        var report = MigrationReport()
        report.state = state
        let summary = MigrationStatusSummary(report: report, extended: nil)
        #expect(summary.headline == headline)
        #expect(summary.canRetry == (state != .complete))
    }

    @Test func failureNamesItsReason() {
        var report = MigrationReport()
        report.state = .failed(.archiveUnwritable)
        #expect(MigrationStatusSummary(report: report, extended: nil).detail.hasPrefix("The backup copy could not be saved."))
    }

    @Test func nothingToImportShowsNoStoresOrKeptRecords() throws {
        let harness = Harness(EmptySource())
        let summary = MigrationStatusSummary(report: harness.run(), extended: ExtendedSettings())
        #expect(summary.stores.isEmpty && summary.keptForLater.isEmpty && summary.resolvable.isEmpty)
    }

    /// Verses the Chinese Bible lacks (often saved while reading another language) are kept
    /// for later; an unknown book is set aside as broken.
    @Test func keptForLaterIsSplitFromSetAside() throws {
        let verses = [["bookAbbr": "Foreign", "chapter": 1, "verse": 1, "text": "?"],
                      ["bookAbbr": "Gen", "chapter": 1, "verse": 1, "text": "In principio"],
                      ["bookAbbr": "Gen", "chapter": 2, "verse": 5, "text": ""],
                      ["bookAbbr": "John", "chapter": 3, "verse": 40, "text": ""]]
        let harness = try Harness(domain: ["flutter.savedVerses": try json(verses), "flutter.targetLang": 2,
                                           "flutter.englishBibleVersions": ["asv", "bsb"]])
        let report = harness.run()
        let summary = MigrationStatusSummary(report: report, extended: try harness.extended.load())
        let saved = try #require(summary.stores.first { $0.step == .savedVerses })
        #expect(saved.counts == ["1 imported", "2 kept for later", "1 set aside"])
        #expect(saved.notes == [.init(title: "Unknown book", value: "1")])
        #expect(summary.keptForLater == [
            .init(title: "Saved verses", value: "2 not in this app's Chinese Bible"),
            .init(title: "Reading language", value: "Hebrew"),
            .init(title: "English versions", value: "ASV"),
        ])
    }

    @Test func flutterDefaultVersionsAreNotListed() throws {
        func versions(_ domain: [String: Any]) throws -> [MigrationStatusSummary.Line] {
            let harness = try Harness(domain: domain.merging(["flutter.themeMode": 1]) { a, _ in a })
            return MigrationStatusSummary(report: harness.run(), extended: try harness.extended.load())
                .keptForLater.filter { $0.title == "English versions" }
        }
        #expect(try versions([:]).isEmpty)
        #expect(try versions(["flutter.englishBibleVersions": ["kjv"]]).isEmpty)
        #expect(try versions(["flutter.englishBibleVersion": 0]).isEmpty)
        #expect(try versions(["flutter.englishBibleVersions": ["bsb"]]).isEmpty)
        #expect(try versions(["flutter.englishBibleVersions": ["kjv", "asv"]]) == [.init(title: "English versions", value: "KJV, ASV")])
    }

    @Test func unreadableCheckpointListsNoStores() {
        var report = MigrationReport()
        report.state = .failed(.stateUnreadable)
        let summary = MigrationStatusSummary(report: report, extended: nil)
        #expect(summary.headline == "Import failed" && summary.stores.isEmpty)
    }

    @Test(arguments: [
        (nil, false), (.notNeeded, false), (.complete, false),
        (.partial, true), (.pendingRetry, true), (.failed(.writeFailed), true),
    ] as [(MigrationOverallState?, Bool)])
    func settingsButtonDotFollowsTheState(state: MigrationOverallState?, dot: Bool) {
        var report = MigrationReport()
        report.state = state
        #expect(MigrationStatusSummary(report: report, extended: nil).needsAttention == dot)
    }

    @Test func everyReasonCodeHasPlainText() {
        for code in ["malformedJSON", "wrongType", "unknownBook", "invalidCoordinate", "unavailableCoordinate",
                     "unvalidatedCoordinate", "unknownEnum", "clamped", "duplicate", "limitExceeded"] {
            #expect(!MigrationStatusSummary.reasonText(code).contains(code))
        }
        #expect(MigrationStatusSummary.reasonText("unreadable") == "File could not be read")
        #expect(MigrationStatusSummary.reasonText("future") == "Other (future)")
    }

    @Test func credentialsNeedingAttentionCanBeResolved() throws {
        let harness = try Harness(domain: ["flutter.themeMode": 1])
        harness.keychain.statuses["openAiApiKey"] = errSecMissingEntitlement
        var report = harness.run()
        var summary = MigrationStatusSummary(report: report, extended: nil)
        #expect(summary.credentials.first?.value == "Could not be read, will retry (error \(errSecMissingEntitlement))")
        #expect(summary.resolvable.isEmpty)
        for _ in 1...3 { report = harness.run() }
        summary = MigrationStatusSummary(report: report, extended: nil)
        #expect(summary.headline == "Partly imported")
        #expect(summary.credentials.map(\.value) == ["Needs attention (error \(errSecMissingEntitlement))", "Not found"])
        #expect(summary.resolvable == [.credentials])
        let resolved = try #require(harness.runner().resolve(.credentials))
        summary = MigrationStatusSummary(report: resolved, extended: nil)
        #expect(summary.headline == "Import complete" && summary.resolvable.isEmpty)
    }

    @Test func lockedPhoneIsAWaitNotAMissingKey() throws {
        let harness = try Harness(domain: ["flutter.themeMode": 1])
        harness.keychain.statuses["openAiApiKey"] = errSecInteractionNotAllowed
        let summary = MigrationStatusSummary(report: harness.run(), extended: nil)
        #expect(summary.headline == "Will try again")
        #expect(summary.credentials.first?.value == "Phone locked, will retry")
    }

    @Test func readerSettingsWaitForTheImport() throws {
        #expect(!Harness(EmptySource()).runner().mayStillImportReaderSettings())
        let harness = try Harness(domain: ["flutter.themeMode": 2])
        #expect(harness.runner().mayStillImportReaderSettings())
        harness.keychain.statuses["openAiApiKey"] = errSecInteractionNotAllowed
        harness.run()
        // Only the Keychain is left to retry; the reader settings are settled.
        #expect(!harness.runner().mayStillImportReaderSettings())
    }

    @Test func rehearsalCheckReportsOnlyMatchAndStatus() {
        let keychain = FakeKeychain()
        keychain.data = ["openAiApiKey": Data("FAKE-MIGRATION-OPENAI-NOT-A-KEY".utf8),
                         "deepSeekApiKey": Data("something else".utf8)]
        var checks = RehearsalKeyCheck.run(LegacyCredentialReader(client: keychain))
        #expect(checks.map(\.resultText) == ["Matches", "Does not match"])
        #expect(checks.map(\.status) == [errSecSuccess, errSecSuccess])
        keychain.data = [:]
        keychain.statuses["openAiApiKey"] = errSecInteractionNotAllowed
        checks = RehearsalKeyCheck.run(LegacyCredentialReader(client: keychain))
        #expect(checks.map(\.result) == [.phoneLocked, .notFound])
        #expect(checks.map(\.status) == [errSecInteractionNotAllowed, errSecItemNotFound])
        #expect(keychain.mutations == 0)
    }

    /// The phone locks between the availability read and the comparison read.
    @Test func lockBetweenReadsIsReportedAsLocked() {
        final class LocksAfterFirstRead: KeychainClient {
            var dataReads = 0
            func copyMatching(_ query: [CFString: Any]) -> (OSStatus, Any?) {
                guard query[kSecReturnData] != nil else { return (errSecSuccess, nil) }
                dataReads += 1
                return dataReads == 1 ? (errSecSuccess, Data("x".utf8)) : (errSecInteractionNotAllowed, nil)
            }
            func add(_ attributes: [CFString: Any]) -> OSStatus { errSecSuccess }
            func update(_ query: [CFString: Any], attributes: [CFString: Any]) -> OSStatus { errSecSuccess }
            func delete(_ query: [CFString: Any]) -> OSStatus { errSecSuccess }
        }
        let checks = RehearsalKeyCheck.run(LegacyCredentialReader(client: LocksAfterFirstRead()))
        #expect(checks.first?.result == .phoneLocked)
    }

}

private struct EmptySource: LegacyPreferencesSource {
    func snapshot() throws -> LegacyPreferencesSnapshot { LegacyPreferencesSnapshot(domain: nil) }
}
