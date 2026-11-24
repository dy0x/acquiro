import Foundation
import Security
import BibleKit
import SettingsKit
import LibraryKit
import CredentialsKit
@testable import MigrationKit

let fakeOpenAiSecret = "FAKE-MIGRATION-OPENAI-NOT-A-KEY"
let fakePlaintextSecret = "FAKE-MIGRATION-PLAINTEXT-NOT-A-KEY"

func fixtureData(_ format: String) throws -> Data {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("SettingsKitTests/Fixtures/migration/flutter-observer.\(format)")
    return try Data(contentsOf: url)
}

func source(_ domain: [String: Any]) throws -> SerializedLegacyPreferencesSource {
    SerializedLegacyPreferencesSource(
        data: try PropertyListSerialization.data(fromPropertyList: domain, format: .binary, options: 0), format: .propertyList)
}

func json(_ object: Any) throws -> String {
    String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
}

let testBible: Bible = {
    struct Parser: BibleParser {
        func parse(_ data: Data) throws -> [ParsedVerse] {
            BookID.allCases.map { ParsedVerse(book: $0, chapter: 1, number: 1, rawText: "", text: "") }
                + [ParsedVerse(book: .john, chapter: 2, number: 1, rawText: "", text: "")]
                + (1...16).map { ParsedVerse(book: .john, chapter: 3, number: $0, rawText: "", text: "") }
        }
    }
    return try! Bible(data: Data(), version: .cuv, parser: Parser())
}()

final class FakeKeychain: KeychainClient {
    var statuses: [String: OSStatus] = [:]
    var data: [String: Data] = ["openAiApiKey": Data(fakeOpenAiSecret.utf8)]
    var queries = 0
    var mutations = 0
    func copyMatching(_ query: [CFString: Any]) -> (OSStatus, Any?) {
        queries += 1
        let account = query[kSecAttrAccount] as? String ?? ""
        if let status = statuses[account] { return (status, nil) }
        guard let value = data[account] else { return (errSecItemNotFound, nil) }
        return (errSecSuccess, value)
    }
    func add(_ attributes: [CFString: Any]) -> OSStatus { mutations += 1; return errSecSuccess }
    func update(_ query: [CFString: Any], attributes: [CFString: Any]) -> OSStatus { mutations += 1; return errSecSuccess }
    func delete(_ query: [CFString: Any]) -> OSStatus { mutations += 1; return errSecSuccess }
}

@MainActor final class FaultyStore<Value: Codable & Sendable>: CodableStore {
    let inner: InMemoryCodableStore<Value>
    var failSaves = 0
    var writeThenFail = 0
    var saves = 0
    init(_ value: Value? = nil) { inner = InMemoryCodableStore(value) }
    func load() throws -> Value? { try inner.load() }
    func save(_ value: Value) throws {
        if failSaves > 0 { failSaves -= 1; throw CocoaError(.fileWriteUnknown) }
        try inner.save(value); saves += 1
        if writeThenFail > 0 { writeThenFail -= 1; throw CocoaError(.fileWriteUnknown) }
    }
}

@MainActor final class Harness {
    var source: any LegacyPreferencesSource
    let preferencesStorage: InMemoryPreferencesStorage
    let preferences: Preferences
    let saved = FaultyStore<ReferenceCollection>()
    let tabs = FaultyStore<ReferenceCollection>()
    let history = FaultyStore<SearchHistory>()
    var state: any CodableStore<MigrationReport> = InMemoryMigrationStateStore()
    var archive: any CodableStore<MigrationArchive> = InMemoryMigrationArchiveStore()
    let keychain = FakeKeychain()
    var transcripts: URL?
    var bible: Bible? = testBible

    init(_ source: any LegacyPreferencesSource, preferences seed: PreferenceChoices? = nil) {
        self.source = source
        preferencesStorage = seed.map(InMemoryPreferencesStorage.init) ?? InMemoryPreferencesStorage()
        preferences = Preferences(storage: preferencesStorage)
    }
    convenience init(domain: [String: Any]) throws { self.init(try MigrationKitTests.source(domain)) }

    var destinations: MigrationDestinations {
        MigrationDestinations(preferences: preferences, savedVerses: saved, studyTabs: tabs, searchHistory: history)
    }
    func runner() -> MigrationRunner {
        MigrationRunner(source: source, destinations: destinations, state: state, archive: archive,
                        credentials: LegacyCredentialReader(client: keychain), transcriptsDirectory: transcripts,
                        bible: bible, now: { Date(timeIntervalSince1970: 1_800_000_000) })
    }
    @discardableResult func run() -> MigrationReport { runner().run() }

    var choices: PreferenceChoices { preferences.choices }
    var readerSettings: ReaderSettings { ReaderSettings(choices) }
    var readerUntouched: Bool { LegacyReaderValues.fields.allSatisfy { !$0.field.isChosen(in: choices) } }
    var extendedUntouched: Bool { LegacyExtendedValues.fields.values.allSatisfy { !$0.isChosen(in: choices) } }
    var preferencesWritten: Bool { preferencesStorage.data != nil }
}

extension MigrationReport {
    func counts(_ step: MigrationStep) -> StoreCounts { self.step(step).counts }
}

func encoded(_ value: some Encodable) throws -> String {
    String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
}
