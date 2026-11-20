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

/// A domain as plist data, so native Boolean, integer and real types survive.
func source(_ domain: [String: Any]) throws -> SerializedLegacyPreferencesSource {
    SerializedLegacyPreferencesSource(
        data: try PropertyListSerialization.data(fromPropertyList: domain, format: .binary, options: 0), format: .propertyList)
}

func json(_ object: Any) throws -> String {
    String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
}

/// Every book has 1:1; John also has chapters 2 and 3, with 3:1...16.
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

/// Fault injection: `writeThenFail` stores the value and then throws, as if the process died
/// before the checkpoint; `failSaves` throws without storing.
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
    let reader: InMemoryReaderSettingsDestination
    let extended = FaultyStore<ExtendedSettings>()
    let saved = FaultyStore<ReferenceCollection>()
    let tabs = FaultyStore<ReferenceCollection>()
    let history = FaultyStore<SearchHistory>()
    var state: any CodableStore<MigrationReport> = InMemoryMigrationStateStore()
    var archive: any CodableStore<MigrationArchive> = InMemoryMigrationArchiveStore()
    let keychain = FakeKeychain()
    var transcripts: URL?
    var bible: Bible? = testBible

    init(_ source: any LegacyPreferencesSource, reader: InMemoryReaderSettingsDestination = .init()) {
        self.source = source; self.reader = reader
    }
    convenience init(domain: [String: Any]) throws { self.init(try MigrationKitTests.source(domain)) }

    var destinations: MigrationDestinations {
        MigrationDestinations(reader: reader, extendedSettings: extended, savedVerses: saved, studyTabs: tabs, searchHistory: history)
    }
    func runner() -> MigrationRunner {
        MigrationRunner(source: source, destinations: destinations, state: state, archive: archive,
                        credentials: LegacyCredentialReader(client: keychain), transcriptsDirectory: transcripts,
                        bible: bible, now: { Date(timeIntervalSince1970: 1_800_000_000) })
    }
    @discardableResult func run() -> MigrationReport { runner().run() }
}

extension MigrationReport {
    func counts(_ step: MigrationStep) -> StoreCounts { self.step(step).counts }
}

func encoded(_ value: some Encodable) throws -> String {
    String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
}
