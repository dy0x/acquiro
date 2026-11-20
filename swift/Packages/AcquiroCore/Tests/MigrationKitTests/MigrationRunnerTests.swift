import Foundation
import Testing
import Security
import BibleKit
import SettingsKit
import LibraryKit
import CredentialsKit
@testable import MigrationKit

@MainActor @Suite struct MigrationRunnerTests {
    @Test func absentDomainKeepsSwiftDefaultsAndStaysCheap() throws {
        struct CountingSource: LegacyPreferencesSource {
            let calls = Counter()
            final class Counter: @unchecked Sendable { var value = 0 }
            func snapshot() throws -> LegacyPreferencesSnapshot { calls.value += 1; return LegacyPreferencesSnapshot(domain: nil) }
        }
        let counting = CountingSource()
        let harness = Harness(counting)
        let report = harness.run()
        #expect(report.state == .notNeeded)
        #expect(harness.reader.settings == ReaderSettings() && harness.reader.initialized.isEmpty)
        #expect(try harness.saved.load() == nil && harness.extended.saves == 0 && harness.history.saves == 0)
        #expect(try harness.archive.load() == nil)
        #expect(harness.keychain.queries == 0)
        #expect(try harness.state.load() == nil)
        #expect(harness.run().state == .notNeeded)
        #expect(counting.calls.value == 2)
    }

    @Test func emptyFirstReadIsCheckedAgainNextLaunch() throws {
        // Before first unlock the domain can read as empty; that must not be saved as "nothing to import".
        let harness = Harness(LegacyPreferencesSnapshot.Empty())
        #expect(harness.run().state == .notNeeded)
        harness.source = SerializedLegacyPreferencesSource(data: try fixtureData("plist"), format: .propertyList)
        #expect(harness.run().state == .complete)
        #expect(try harness.saved.load()?.records.map(\.id) == ["Gen:1:1", "John:3:16"])
        #expect(harness.reader.settings.theme == .sepia)
    }

    @Test func obsoleteCredentialKeyAloneIsLegacyData() throws {
        let harness = try Harness(domain: ["flutter.deepSeekApiKey": fakePlaintextSecret])
        let report = harness.run()
        #expect(report.state == .complete && report.obsoletePlaintextCredentialKeys == ["deepSeekApiKey"])
        // A legacy installation gets Flutter's missing-key defaults.
        #expect(harness.reader.settings.font == .sans)
        let archive = try #require(try harness.archive.load())
        let text = try encoded(archive)
        #expect(archive.legacyValues.isEmpty && !text.contains(fakePlaintextSecret))
    }

    @Test func failedArchiveSaveLeavesDestinationsUntouched() throws {
        let harness = Harness(SerializedLegacyPreferencesSource(data: try fixtureData("plist"), format: .propertyList))
        let archive = FaultyStore<MigrationArchive>()
        archive.failSaves = 1
        harness.archive = archive
        #expect(harness.run().state == .failed(.archiveUnwritable))
        #expect(harness.reader.initialized.isEmpty && harness.extended.saves == 0)
        #expect(harness.saved.saves == 0 && harness.tabs.saves == 0 && harness.history.saves == 0)
        #expect(harness.run().state == .complete)
    }

    @Test func resumedRunImportsTheArchivedSnapshot() throws {
        let harness = Harness(SerializedLegacyPreferencesSource(data: try fixtureData("plist"), format: .propertyList))
        harness.tabs.failSaves = 1
        #expect(harness.run().state == .partial)
        let tabs = try json([["bookAbbr": "Exod", "chapter": 1, "verse": 1]])
        harness.source = try source(["flutter.readerBookmarks": tabs])
        #expect(harness.run().state == .complete)
        #expect(try harness.tabs.load()?.records.map(\.id) == ["John:3:16", "Gen:1:1"])
    }

    @Test func olderStateShapeStillDecodesAndResumes() throws {
        // The shape head f496d60 saved: no credentialAttempts, no transcript unreadable count,
        // and a failure reason this build no longer has.
        let old = #"""
        {"version":1,"state":{"partial":{}},"firstRunAt":0,"lastRunAt":0,"credentials":[],
         "obsoletePlaintextCredentialKeys":[],"unreadableLegacyKeys":[],"otherLegacyKeyCount":0,
         "transcripts":{"readable":1,"malformed":0,"unfinished":0,"otherFiles":0},
         "steps":[{"step":"transcripts","status":{"failed":{"_0":"transcriptsUnreadable"}},
                   "counts":{"imported":0,"defaulted":0,"skipped":0,"quarantined":0,"collisions":0},"reasons":{}}]}
        """#
        let report = try JSONDecoder().decode(MigrationReport.self, from: Data(old.utf8))
        #expect(report.credentialAttempts == 0 && report.transcripts?.unreadable == 0)
        #expect(report.step(.transcripts).status == .failed(.unrecognized))

        let harness = try Harness(domain: ["flutter.themeMode": 1])
        harness.state = InMemoryMigrationStateStore(report)
        let resumed = harness.run()
        #expect(resumed.state == .complete && resumed.step(.transcripts).status == .complete)
    }

    @Test func newerArchiveOrStateIsNeverOverwritten() throws {
        let harness = Harness(SerializedLegacyPreferencesSource(data: try fixtureData("plist"), format: .propertyList))
        var future = MigrationArchive(snapshot: LegacyPreferencesSnapshot(domain: nil), createdAt: .distantPast)
        future.version = MigrationArchive.currentVersion + 1
        try harness.archive.save(future)
        #expect(harness.run().state == .failed(.archiveUnreadable))
        #expect(try harness.archive.load() == future && harness.saved.saves == 0 && harness.reader.initialized.isEmpty)

        var newer = MigrationReport()
        newer.version = MigrationReport.currentVersion + 1
        harness.state = InMemoryMigrationStateStore(newer)
        #expect(harness.run().state == .failed(.stateUnreadable))
        #expect(harness.runner().resolve(.credentials) == nil)
        #expect(try harness.state.load() == newer)
    }

    @Test(arguments: ["json", "plist"]) func fullFixtureImport(format: String) throws {
        let harness = Harness(SerializedLegacyPreferencesSource(data: try fixtureData(format), format: format == "json" ? .json : .propertyList))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        harness.archive = FileMigrationArchiveStore(directory: directory)
        let report = harness.run()
        #expect(report.state == .complete)

        let saved = try #require(try harness.saved.load())
        #expect(saved.records.map(\.id) == ["Gen:1:1", "John:3:16"])
        #expect(saved.records.map(\.originalText) == ["Synthetic Chinese sample 中文", "Synthetic original text"])
        #expect(try harness.tabs.load()?.records.map(\.id) == ["John:3:16", "Gen:1:1"])
        #expect(try harness.history.load()?.entries == ["光", "grace"])

        let reader = harness.reader.settings
        #expect(reader.theme == .sepia && reader.font == .serif && reader.textSize.points == 24 && reader.showPinyin)
        // Missing keys take Flutter defaults: sans would only differ from Swift's system font if fontStyle were absent.
        #expect(reader.accent == .teal && reader.readingMode == .verse && reader.englishTextSize.points == 16)
        #expect(!reader.showEnglish && !reader.toneColoring && reader.readingPosition == nil)
        #expect(report.counts(.readerSettings).imported == 4 && report.counts(.readerSettings).defaulted == 5)
        #expect(try harness.extended.load() == ExtendedSettings())
        #expect(report.counts(.savedVerses).imported == 2 && report.counts(.studyTabs).imported == 2)
        #expect(report.unresolvedByReason.isEmpty)

        let archive = try #require(try FileMigrationArchiveStore(directory: directory).load())
        #expect(archive.legacyValues["themeMode"] == .signedInteger(2))
        #expect(archive.legacyValues.keys.allSatisfy(LegacyKeys.importable.contains))
    }

    @Test func missingFontStyleTakesFlutterSansNotSwiftSystem() throws {
        let harness = try Harness(domain: ["flutter.themeMode": 3])
        harness.run()
        #expect(harness.reader.settings.font == .sans && harness.reader.settings.theme == .dark)
    }

    @Test(arguments: -1...5) func enumBoundaries(index: Int) throws {
        let keys = ["themeMode", "fontStyle", "readingMode", "targetLang", "englishBibleVersion"]
        let harness = try Harness(domain: Dictionary(uniqueKeysWithValues: keys.map { ("flutter.\($0)", index) }))
        let report = harness.run()
        let themes: [ReadingTheme] = [.system, .light, .sepia, .dark, .black]
        let reader = harness.reader.settings
        #expect(reader.theme == (themes.indices.contains(index) ? themes[index] : .system))
        #expect(reader.font == (index == 1 ? .serif : .sans))
        #expect(reader.readingMode == (index == 1 ? .paragraph : .verse))
        let extended = try #require(try harness.extended.load())
        #expect(extended.language == (TargetLanguage.allCases.indices.contains(index) ? TargetLanguage.allCases[index] : .chineseCUV))
        let versions: [Int: EnglishVersion] = [1: .asv, 2: .douayRheims, 4: .bsb]
        #expect(extended.englishVersions == [versions[index] ?? .kjv])
        let readerBad = [0...4, 0...1, 0...1].filter { !$0.contains(index) }.count
        let extendedBad = (0...3 ~= index ? 0 : 1) + ([0, 1, 2, 4].contains(index) ? 0 : 1)
        #expect(report.counts(.readerSettings).quarantined == readerBad)
        #expect(report.counts(.readerSettings).imported == 3 - readerBad)
        #expect(report.counts(.extendedSettings).quarantined == extendedBad)
        #expect(report.step(.extendedSettings).reasons["unknownEnum"] == (extendedBad == 0 ? nil : extendedBad))
        #expect(report.state == .complete)
    }

    @Test func booleansAreNotNumbers() throws {
        let harness = try Harness(domain: [
            "flutter.parallelMode": true, "flutter.showPinyin": 1, "flutter.toneColoring": 0.0,
            "flutter.fontSize": true, "flutter.englishFontSize": 18, "flutter.themeMode": false,
            "flutter.blurTranslation": 1, "flutter.premiumEnabled": true,
        ])
        let report = harness.run()
        let reader = harness.reader.settings
        #expect(reader.showEnglish && !reader.showPinyin && !reader.toneColoring)
        #expect(reader.textSize.points == 20 && reader.englishTextSize.points == 18 && reader.theme == .system)
        #expect(report.counts(.readerSettings).quarantined == 4)
        #expect(report.step(.readerSettings).reasons == ["wrongType": 3, "unknownEnum": 1])
        let extended = try #require(try harness.extended.load())
        #expect(!extended.blurTranslation && extended.premiumEnabled)
        let issues = try #require(try harness.archive.load()).issues
        #expect(issues.contains { $0.field == "showPinyin" && $0.raw == .signedInteger(1) })
        #expect(issues.contains { $0.field == "fontSize" && $0.raw == .bool(true) })
    }

    @Test func invalidJSONAndMixedArrays() throws {
        let tabs: [Any] = [
            ["bookAbbr": "John", "chapter": 3, "verse": 16], NSNull(), ["bookAbbr": "Gen", "chapter": 1.5, "verse": 1],
            ["bookAbbr": "Gen", "chapter": 0, "verse": 1], ["bookAbbr": "John", "chapter": 3, "verse": 16],
            ["bookAbbr": "Gen", "chapter": 1, "verse": 1],
        ]
        let harness = try Harness(domain: [
            "flutter.savedVerses": "[{\"bookAbbr\":\"Gen\"", "flutter.readerBookmarks": try json(tabs),
            "flutter.searchHistory": ["光", 3, true, "grace", "  ", "GRACE"],
        ])
        let report = harness.run()
        #expect(report.state == .complete)
        #expect(try harness.saved.load() == nil)
        #expect(report.counts(.savedVerses).quarantined == 1 && report.step(.savedVerses).reasons == ["malformedJSON": 1])
        let archive = try #require(try harness.archive.load())
        #expect(archive.issues.contains { $0.step == .savedVerses && $0.raw == .string("[{\"bookAbbr\":\"Gen\"") })

        // John 3:16, null, fractional and zero chapters fill the four slots; the duplicate and Gen 1:1 do not fit.
        let stored = try #require(try harness.tabs.load())
        #expect(stored.records.map(\.sourceIndex) == [0, 1, 2, 3])
        #expect(stored.records.compactMap(\.reference).map(\.id) == ["John:3:16", "Gen:0:1"])
        let tabCounts = report.counts(.studyTabs)
        #expect(tabCounts.imported == 1 && tabCounts.quarantined == 3 && tabCounts.skipped == 2)
        #expect(report.step(.studyTabs).reasons == ["wrongType": 2, "invalidCoordinate": 1, "duplicate": 1, "limitExceeded": 1])
        #expect(archive.issues.contains { $0.step == .studyTabs && $0.raw == .object(["bookAbbr": .string("Gen"), "chapter": .signedInteger(1), "verse": .signedInteger(1)]) })

        #expect(try harness.history.load()?.entries == ["光", "grace"])
        let historyCounts = report.counts(.searchHistory)
        #expect(historyCounts.imported == 2 && historyCounts.quarantined == 2 && historyCounts.skipped == 2)
    }

    @Test func duplicateReferencesKeepFirstText() throws {
        let verses = [["bookAbbr": "Gen", "chapter": 1, "verse": 1, "text": "first 中文"],
                      ["bookAbbr": "Gen", "chapter": 1, "verse": 1, "text": "second"]]
        let harness = try Harness(domain: ["flutter.savedVerses": try json(verses)])
        let report = harness.run()
        #expect(try harness.saved.load()?.records.map(\.originalText) == ["first 中文"])
        #expect(report.counts(.savedVerses).imported == 1 && report.counts(.savedVerses).skipped == 1)
        let duplicate = try #require(try harness.archive.load()?.issues.first { $0.reason == .duplicate })
        #expect(duplicate.raw.objectText == "second")
    }

    @Test func unknownBooksAndForeignLanguageReferencesStayInOrder() throws {
        let verses = [["bookAbbr": "Foreign", "chapter": 1, "verse": 1, "text": "?"],
                      ["bookAbbr": "Gen", "chapter": 1, "verse": 1, "text": "In principio creavit Deus"],
                      ["bookAbbr": "Gen", "chapter": 2, "verse": 5, "text": ""]]
        let harness = try Harness(domain: ["flutter.savedVerses": try json(verses)])
        let report = harness.run()
        let records = try #require(try harness.saved.load()).resolving(using: testBible).records
        #expect(records.map(\.originalText) == ["?", "In principio creavit Deus", ""])
        #expect(records.map(\.reason) == [.unknownBook, nil, .unavailableCoordinate])
        #expect(report.counts(.savedVerses).imported == 1 && report.counts(.savedVerses).quarantined == 2)
        #expect(report.unresolvedByReason == ["unknownBook": 1, "unavailableCoordinate": 1])
    }

    @Test func unknownVersionsAreQuarantinedButKept() throws {
        let harness = try Harness(domain: [
            "flutter.englishBibleVersions": ["nrsv", "asv"], "flutter.englishBibleVersionOrder": ["asv", "nrsv"],
            "flutter.aiProvider": "future", "flutter.openAiModel": "gpt-custom",
        ])
        let report = harness.run()
        let extended = try #require(try harness.extended.load())
        #expect(extended.englishVersions == [.asv] && extended.englishVersionOrder == [.asv, .kjv, .douayRheims, .bsb])
        #expect(extended.aiProvider == .apple && extended.openAiModel == "gpt-custom")
        #expect(extended.source["aiProvider"] == .string("future"))
        #expect(report.counts(.extendedSettings).quarantined == 3 && report.counts(.extendedSettings).imported == 1)
        #expect(try harness.archive.load()?.issues.filter { $0.raw == .string("nrsv") }.count == 2)
    }

    @Test func transcriptsAreCountedInPlace() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        func session(_ ended: Bool) -> Data {
            Data(#"{"id":"x","title":"t","locale":"zh-CN","startedAt":"2026-01-01T00:00:00Z",\#(ended ? #""endedAt":"2026-01-01T00:01:00Z","# : "")"segments":[{"id":"s","text":"你好","startMs":0,"endMs":10,"isFinal":true}],"interrupted":false}"#.utf8)
        }
        let files: [(String, Data)] = [
            ("\(UUID().uuidString).json", session(true)), ("\(UUID().uuidString).json", session(false)),
            ("\(UUID().uuidString).json", Data("{broken".utf8)), ("notes.json", session(true)), ("\(UUID().uuidString).txt", Data()),
        ]
        for (name, data) in files { try data.write(to: directory.appendingPathComponent(name)) }
        // An entry with a session name that cannot be read as a file.
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("\(UUID().uuidString).json"), withIntermediateDirectories: false)
        let before = try snapshot(directory)

        // Transcripts alone identify a legacy installation.
        let harness = Harness(LegacyPreferencesSnapshot.Empty())
        harness.transcripts = directory
        let report = harness.run()
        #expect(report.transcripts == TranscriptInventory(readable: 2, malformed: 1, unfinished: 1, otherFiles: 2, unreadable: 1))
        #expect(report.counts(.transcripts).quarantined == 2 && report.state == .complete)
        #expect(try snapshot(directory) == before)
    }

    @Test func unlistableTranscriptDirectoryRetriesLater() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let harness = try Harness(domain: ["flutter.themeMode": 1])
        harness.transcripts = file
        let report = harness.run()
        #expect(report.step(.transcripts).status == .retryLater && report.state == .pendingRetry)
        harness.transcripts = nil
        #expect(harness.run().state == .complete)
    }

    @Test func overLimitTabsDoNotGrowTheSwiftSource() throws {
        let existing = try json((1...3).map { ["bookAbbr": "John", "chapter": 3, "verse": $0] })
        let legacy = try json([["bookAbbr": "Gen", "chapter": 1, "verse": 1], ["bookAbbr": "Exod", "chapter": 1, "verse": 1],
                               ["bookAbbr": "Lev", "chapter": 1, "verse": 1]])
        let harness = try Harness(domain: ["flutter.readerBookmarks": legacy])
        try harness.tabs.inner.save(ReferenceCollection(json: existing, kind: .studyTabs))
        let first = harness.run()
        let stored = try #require(try harness.tabs.load())
        #expect(stored.records.map(\.id) == ["John:3:1", "John:3:2", "John:3:3", "Gen:1:1"])
        guard case .array(let items) = stored.source else { Issue.record("not an array"); return }
        #expect(items.count == 4)
        #expect(first.counts(.studyTabs).imported == 1 && first.counts(.studyTabs).skipped == 2)

        harness.state = InMemoryMigrationStateStore()
        let second = harness.run()
        #expect(try harness.tabs.load() == stored)
        #expect(second.counts(.studyTabs) == first.counts(.studyTabs))
    }

    @Test func interruptedWriteResumesWithoutDuplicates() throws {
        let harness = Harness(SerializedLegacyPreferencesSource(data: try fixtureData("plist"), format: .propertyList))
        harness.tabs.writeThenFail = 1
        harness.history.failSaves = 1
        let first = harness.run()
        #expect(first.state == .partial)
        #expect(first.step(.studyTabs).status == .failed(.writeFailed) && first.step(.searchHistory).status == .failed(.writeFailed))
        #expect(first.step(.savedVerses).status == .complete && first.step(.credentials).status == .complete)
        #expect(try harness.history.load() == nil)

        let second = harness.run()
        #expect(second.state == .complete)
        #expect(try harness.tabs.load()?.records.map(\.id) == ["John:3:16", "Gen:1:1"])
        #expect(second.counts(.studyTabs).imported == 2 && second.counts(.studyTabs).collisions == 0)
        #expect(try harness.history.load()?.entries == ["光", "grace"])
        #expect(harness.saved.saves == 1)
    }

    @Test func readbackMismatchFailsTheStore() throws {
        @MainActor final class Forgetful: CodableStore {
            func load() throws -> ExtendedSettings? { nil }
            func save(_ value: ExtendedSettings) throws {}
        }
        let harness = try Harness(domain: ["flutter.blurTranslation": true])
        let runner = MigrationRunner(
            source: harness.source,
            destinations: MigrationDestinations(reader: harness.reader, extendedSettings: Forgetful(), savedVerses: harness.saved,
                                                studyTabs: harness.tabs, searchHistory: harness.history),
            state: harness.state, archive: harness.archive, credentials: LegacyCredentialReader(client: harness.keychain),
            transcriptsDirectory: nil, bible: nil)
        let report = runner.run()
        #expect(report.step(.extendedSettings).status == .failed(.readbackMismatch) && report.state == .partial)
        #expect(runner.resolve(.extendedSettings)?.state == .complete)
    }

    @Test func lostCheckpointRerunNeverDuplicates() throws {
        let harness = Harness(SerializedLegacyPreferencesSource(data: try fixtureData("json"), format: .json))
        let first = harness.run()
        harness.state = InMemoryMigrationStateStore()
        let second = harness.run()
        #expect(second.state == .complete)
        for step in MigrationStep.allCases where step != .readerSettings {
            #expect(second.counts(step) == first.counts(step))
        }
        // The first run wrote all nine reader fields, so the rerun sees them as Swift's and imports nothing new.
        #expect(second.counts(.readerSettings).collisions == 0)
        #expect(try harness.saved.load()?.records.count == 2 && harness.history.saves == 1)
        #expect(try harness.archive.load()?.collisions.isEmpty == true)
    }

    @Test func existingSwiftEditsWin() throws {
        var swiftReader = ReaderSettings()
        swiftReader.theme = .dark
        swiftReader.readingPosition = ReadingPosition(book: .exod, chapter: 2)
        let harness = Harness(SerializedLegacyPreferencesSource(data: try fixtureData("plist"), format: .propertyList),
                              reader: InMemoryReaderSettingsDestination(settings: swiftReader, initialized: [.themeMode]))
        let swiftVerses = try json([["bookAbbr": "Gen", "chapter": 1, "verse": 1, "text": "my edit"],
                                    ["bookAbbr": "Exod", "chapter": 1, "verse": 1, "text": "mine"]])
        try harness.saved.inner.save(ReferenceCollection(json: swiftVerses, kind: .savedVerses))
        try harness.history.inner.save(SearchHistory(["Grace"]))
        try harness.extended.inner.save(ExtendedSettings(values: ["aiProvider": .string("deepSeek")]))
        harness.source = try mergedFixture(["flutter.aiProvider": "openAi"])

        let report = harness.run()
        #expect(report.state == .complete)
        #expect(harness.reader.settings.theme == .dark && harness.reader.settings.font == .serif)
        #expect(harness.reader.settings.readingPosition == ReadingPosition(book: .exod, chapter: 2))
        #expect(report.counts(.readerSettings).collisions == 1)
        let saved = try #require(try harness.saved.load())
        #expect(saved.records.map(\.id) == ["Gen:1:1", "Exod:1:1", "John:3:16"])
        #expect(saved.records.first?.originalText == "my edit")
        #expect(report.counts(.savedVerses).collisions == 1 && report.counts(.savedVerses).imported == 1)
        #expect(try harness.history.load()?.entries == ["Grace", "光"])
        #expect(report.counts(.searchHistory).collisions == 1)
        #expect(try harness.extended.load()?.aiProvider == .deepSeek && report.counts(.extendedSettings).collisions == 1)
        let collisions = try #require(try harness.archive.load()).collisions
        #expect(collisions.contains { $0.field == "themeMode" && $0.legacy == .signedInteger(2) })
        #expect(collisions.contains { $0.field == "Gen:1:1" && $0.legacy.objectText == "Synthetic Chinese sample 中文" })
        #expect(collisions.contains { $0.legacy == .string("grace") })
    }

    @Test(arguments: [
        (errSecSuccess, CredentialStatus.found), (errSecItemNotFound, .notFound),
        (errSecInteractionNotAllowed, .locked(errSecInteractionNotAllowed)),
        (errSecMissingEntitlement, .entitlementOrAccessError(errSecMissingEntitlement)),
        (errSecNotAvailable, .other(errSecNotAvailable)),
    ]) func credentialStatusMapping(status: OSStatus, expected: CredentialStatus) throws {
        let harness = try Harness(domain: ["flutter.themeMode": 1])
        if status != errSecSuccess { harness.keychain.statuses["openAiApiKey"] = status }
        let report = harness.run()
        #expect(report.credentials == [CredentialReport(account: "openAiApiKey", status: expected),
                                       CredentialReport(account: "deepSeekApiKey", status: .notFound)])
        #expect(report.state == (expected.isFinal ? .complete : .pendingRetry))
        #expect(report.step(.credentials).status == (expected.isFinal ? .complete : .retryLater))
        #expect(harness.keychain.mutations == 0)

        // After unlock the next launch finishes; a locked read never became "no credential".
        guard !expected.isFinal else { return }
        harness.keychain.statuses = [:]
        let retried = harness.run()
        #expect(retried.state == .complete && retried.credentials.first?.status == .found)
    }

    @Test func keychainErrorsNeedAttentionAfterThreeRetries() throws {
        let harness = try Harness(domain: ["flutter.themeMode": 1])
        harness.keychain.statuses["openAiApiKey"] = errSecMissingEntitlement
        for attempt in 1...4 {
            let report = harness.run()
            #expect(report.credentialAttempts == attempt)
            #expect(report.step(.credentials).status == (attempt <= 3 ? .retryLater : .needsAttention))
            #expect(report.state == (attempt <= 3 ? .pendingRetry : .partial))
        }
        let queries = harness.keychain.queries
        let waiting = harness.run()
        #expect(waiting.step(.credentials).status == .needsAttention && harness.keychain.queries == queries)
        #expect(waiting.credentials.first?.status == .entitlementOrAccessError(errSecMissingEntitlement))
        let resolved = try #require(harness.runner().resolve(.credentials))
        #expect(resolved.state == .complete && resolved.step(.credentials).status == .resolved(nil))
        #expect(harness.keychain.mutations == 0)
    }

    @Test func lockedKeychainRetriesWithoutLimit() throws {
        let harness = try Harness(domain: ["flutter.themeMode": 1])
        harness.keychain.statuses["openAiApiKey"] = errSecInteractionNotAllowed
        for _ in 1...6 {
            let report = harness.run()
            #expect(report.step(.credentials).status == .retryLater && report.state == .pendingRetry)
            #expect(report.credentialAttempts == 0)
        }
    }

    @Test func invalidCredentialBytesAreReported() throws {
        let harness = try Harness(domain: ["flutter.themeMode": 1])
        harness.keychain.data["deepSeekApiKey"] = Data([0xFF, 0xFE])
        #expect(harness.run().credentials.last?.status == .invalidData)
    }

    @Test func noSecretReachesArchiveReportOrState() throws {
        let harness = try Harness(domain: ["flutter.openAiApiKey": fakePlaintextSecret, "flutter.showPinyin": true])
        let report = harness.run()
        #expect(report.obsoletePlaintextCredentialKeys == ["openAiApiKey"])
        #expect(report.credentials.first?.status == .found)
        let texts = [try encoded(report), try encoded(try #require(try harness.archive.load())),
                     try encoded(try #require(try harness.state.load())), report.logSummary]
        for text in texts {
            #expect(!text.contains(fakeOpenAiSecret) && !text.contains(fakePlaintextSecret))
        }
    }

    @Test func productionSourceReadsTheDomainAndLeavesItUntouched() throws {
        let suite = "migrationkit.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "flutter.parallelMode")
        defaults.set(1, forKey: "flutter.showPinyin")
        defaults.set(24.0, forKey: "flutter.fontSize")
        defaults.set(2, forKey: "flutter.themeMode")
        defaults.set(["光", "grace"], forKey: "flutter.searchHistory")
        defaults.set(fakePlaintextSecret, forKey: "flutter.openAiApiKey")
        defaults.set("x", forKey: "flutter.futureKey")
        defaults.set(Data([1]), forKey: "flutter.accent")
        defaults.set("unrelated", forKey: "elsewhere")
        let before = try #require(defaults.persistentDomain(forName: suite)).filter { $0.key.hasPrefix("flutter.") }

        let source = UserDefaultsLegacyPreferencesSource(domainName: suite)
        let snapshot = try source.snapshot()
        #expect(snapshot.values["parallelMode"] == .bool(true) && snapshot.values["showPinyin"] == .signedInteger(1))
        #expect(snapshot.values["fontSize"] == .number(24) && snapshot.values["elsewhere"] == nil)
        #expect(snapshot.obsoleteCredentialKeys == ["openAiApiKey"] && snapshot.values["openAiApiKey"] == nil)
        #expect(snapshot.unreadableKeys == ["accent"] && snapshot.otherKeyCount == 1)

        let runner = MigrationRunner(source: source, destinations: .userDefaults(defaults),
                                     state: UserDefaultsMigrationStateStore(key: MigrationRunner.stateKey, defaults: defaults),
                                     archive: InMemoryMigrationArchiveStore(), credentials: LegacyCredentialReader(client: FakeKeychain()),
                                     transcriptsDirectory: nil, bible: testBible)
        #expect(runner.run().state == .complete)
        let after = try #require(defaults.persistentDomain(forName: suite)).filter { $0.key.hasPrefix("flutter.") }
        #expect(NSDictionary(dictionary: after).isEqual(to: before))
        let reader = UserDefaultsSettingsStore(defaults: defaults).load()
        #expect(reader.showEnglish && !reader.showPinyin && reader.theme == .sepia && reader.font == .sans)
        #expect(try UserDefaultsSearchHistoryStore(key: SwiftStoreKeys.searchHistory, defaults: defaults).load()?.entries == ["光", "grace"])
        #expect(runner.run().lastRunAt == runner.currentReport()?.lastRunAt)
    }
}

/// Name to contents; a directory entry maps to empty data.
private func snapshot(_ directory: URL) throws -> [String: Data] {
    Dictionary(uniqueKeysWithValues: try FileManager.default.contentsOfDirectory(atPath: directory.path).map {
        ($0, (try? Data(contentsOf: directory.appendingPathComponent($0))) ?? Data())
    })
}

private func mergedFixture(_ extra: [String: Any]) throws -> SerializedLegacyPreferencesSource {
    let base = try PropertyListSerialization.propertyList(from: try fixtureData("plist"), format: nil) as! [String: Any]
    return try source(base.merging(extra) { _, new in new })
}

extension LegacyPreferencesSnapshot {
    struct Empty: LegacyPreferencesSource {
        func snapshot() throws -> LegacyPreferencesSnapshot { LegacyPreferencesSnapshot(domain: nil) }
    }
}

extension StoredValue {
    var objectText: String? { if case .object(let fields) = self { fields["text"]?.string } else { nil } }
}
