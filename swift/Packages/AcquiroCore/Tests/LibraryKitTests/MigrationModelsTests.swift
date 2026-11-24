import Foundation
import Testing
import BibleKit
import SettingsKit
import LibraryKit

private func fixture(_ suffix: String) throws -> [String: StoredValue] {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("SettingsKitTests/Fixtures/migration/flutter-observer.\(suffix)")
    let data = try Data(contentsOf: url)
    let object = try suffix == "json" ? JSONSerialization.jsonObject(with: data) : PropertyListSerialization.propertyList(from: data, format: nil)
    return try (object as! [String: Any]).reduce(into: [:]) { result, pair in
        result[String(pair.key.dropFirst("flutter.".count))] = try StoredValue(pair.value)
    }
}
@Test(arguments: ["json", "plist"]) func observerFixture(format: String) throws {
    let values = try fixture(format)
    let saved = ReferenceCollection(json: try #require(values["savedVerses"]?.string), kind: .savedVerses)
    #expect(saved.records.map(\.id) == ["Gen:1:1", "John:3:16"])
    #expect(saved.records.map(\.originalText) == ["Synthetic Chinese sample 中文", "Synthetic original text"])
    let tabs = ReferenceCollection(json: try #require(values["readerBookmarks"]?.string), kind: .studyTabs)
    #expect(tabs.records.map(\.id) == ["John:3:16", "Gen:1:1"])
    guard case .array(let history) = values["searchHistory"] else { Issue.record("missing history"); return }
    #expect(SearchHistory(history.compactMap(\.string)).entries == ["光", "grace"])
}
@Test func mixedRecordsAndFirstText() throws {
    let json = #"[{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"中文 👨‍👩‍👧 é"},{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"replacement"},null,{"bookAbbr":"Foreign","chapter":2,"verse":3,"text":""},{"bookAbbr":"John","chapter":3.5,"verse":16,"text":"x"},{"bookAbbr":"Gen","chapter":0,"verse":1,"text":""}]"#
    let result = ReferenceCollection(json: json, kind: .savedVerses)
    #expect(result.records.count == 5)
    #expect(result.records[0].originalText == "中文 👨‍👩‍👧 é")
    #expect(result.records[2].originalText == "")
    #expect(result.records[2].reason == .unknownBook)
    #expect(result.records[2].raw == .object(["bookAbbr": .string("Foreign"), "chapter": .signedInteger(2), "verse": .signedInteger(3), "text": .string("")]))
    #expect(result.records[3].reason == .wrongType && result.records[4].reason == .invalidCoordinate)
    #expect(result.diagnostics.first?.reason == .duplicate)
    #expect(ReferenceCollection(json: "[broken", kind: .savedVerses).source == .string("[broken"))
}
@Test func tabLimitsReorderAndBibleValidation() throws {
    let source: StoredValue = .array((1...6).map { .object(["bookAbbr": .string("Gen"), "chapter": .number(1), "verse": .number(Double($0))]) })
    var tabs = ReferenceCollection(source: source, kind: .studyTabs)
    #expect(tabs.records.count == 4 && tabs.diagnostics.count == 2)
    tabs.reorder(ids: tabs.records.reversed().map(\.id))
    #expect(tabs.records.first?.reference?.verse == 4)
    tabs.reorder(ids: ["missing"])
    #expect(tabs.records.count == 4)
    struct Parser: BibleParser {
        func parse(_ data: Data) throws -> [ParsedVerse] {
            BookID.allCases.map { .init(book: $0, chapter: 1, number: 1, rawText: "", text: "") }
        }
    }
    let bible = try Bible(data: Data(), version: .cuv, parser: Parser())
    let checked = ReferenceCollection(source: source, kind: .studyTabs, bible: bible)
    #expect(checked.records[0].reason == nil)
    #expect(checked.records[1].reason == .unavailableCoordinate)
}
@Test func foldingAndHistoryLimits() {
    let raw = ["  Jacob’s  ", "JACOB'S", "‘光’", "ʼ光ʼ", "“Grace”", "\"grace\"", "É", "e", "İ", "i", " "]
    #expect(SearchHistory(raw).entries == ["Jacob’s", "‘光’", "“Grace”", "É", "e", "İ", "i"])
    #expect(SearchHistory((1...25).map(String.init)).entries == (1...20).map(String.init))
    #expect(SearchHistory(["old", "new"]).adding(" NEW ").entries == ["NEW", "old"])
    #expect(SearchHistory(["c", "Jacob’s", "a"]).removing(" jacob's ").entries == ["c", "a"])
}
@Test @MainActor func persistenceAndIsolation() throws {
    let name = "acquiro13.\(UUID())", otherName = "acquiro13.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name)), other = try #require(UserDefaults(suiteName: otherName))
    defer { defaults.removePersistentDomain(forName: name); other.removePersistentDomain(forName: otherName) }
    let store = UserDefaultsReferenceStore(key: "library.savedVerses.v1", defaults: defaults)
    let value = ReferenceCollection(json: #"[{"bookAbbr":"Unknown","chapter":1,"verse":1,"text":""}]"#, kind: .savedVerses)
    try store.save(value)
    #expect(try store.load() == value)
    #expect(try UserDefaultsReferenceStore(key: "library.savedVerses.v1", defaults: other).load() == nil)
    let memory = InMemorySearchHistoryStore()
    try memory.save(SearchHistory(["光", "Grace"]))
    #expect(try memory.load()?.entries == ["光", "Grace"])
    defaults.set(Data("bad".utf8), forKey: "library.savedVerses.v1")
    #expect(throws: (any Error).self) { try store.load() }
    #expect(defaults.data(forKey: "library.savedVerses.v1") == Data("bad".utf8))
}

@Test func wrongPrimitiveTypesAndRecordEdges() throws {
    let bool = try StoredValue(NSNumber(value: true))
    let number = try StoredValue(NSNumber(value: 1))
    #expect(bool == .bool(true) && number == .signedInteger(1))
    let saved = ReferenceCollection(json: #"[{"bookAbbr":"Gen","chapter":1,"verse":1,"text":""},{"bookAbbr":"Gen","chapter":true,"verse":2,"text":"x"}]"#, kind: .savedVerses)
    #expect(saved.records[0].originalText == "" && saved.records[1].reason == .wrongType)
    let persisted = try JSONDecoder().decode(ReferenceCollection.self, from: JSONEncoder().encode(saved))
    #expect(persisted == saved)
}

@Test func dartCodeUnitEqualityAndTrimming() {
    #expect(SearchHistory(["é", "e\u{301}"]).entries.count == 2)
    #expect(SearchHistory(["\u{FEFF}grace\u{FEFF}", "GRACE"]).entries == ["grace"])
    #expect(SearchHistory.fold("’\u{301}") == "'\u{301}")
}

@Test @MainActor func stringSourceQuarantineSurvivesPersistence() throws {
    let name = "acquiro13.strings.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = UserDefaultsReferenceStore(key: "references", defaults: defaults)
    let json = #"[{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"original"}]"#
    let quotedJSON = String(decoding: try JSONEncoder().encode(json), as: UTF8.self)
    let wrongType = ReferenceCollection(json: quotedJSON, kind: .savedVerses)
    #expect(wrongType.records.isEmpty && wrongType.diagnostics.first?.reason == .wrongType)
    try store.save(wrongType)
    #expect(try store.load() == wrongType)

    let legitimate = ReferenceCollection(json: json, kind: .savedVerses)
    try store.save(legitimate)
    #expect(try store.load() == legitimate)
    #expect(try store.load()?.records.first?.originalText == "original")

    let malformed = ReferenceCollection(json: "[broken", kind: .savedVerses)
    try store.save(malformed)
    #expect(try store.load() == malformed)
}

@Test func largeIntegerReferencesStayDistinct() throws {
    let json = #"[{"bookAbbr":"Gen","chapter":9007199254740992,"verse":1,"text":"first"},{"bookAbbr":"Gen","chapter":9007199254740993,"verse":1,"text":"second"}]"#
    let collection = ReferenceCollection(json: json, kind: .savedVerses)
    #expect(collection.records.count == 2 && collection.diagnostics.isEmpty)
    #expect(collection.records.map(\.reason) == [.invalidCoordinate, .invalidCoordinate])
    #expect(collection.records.map { $0.reference?.chapter } == [9007199254740992, 9007199254740993])
    guard case .object(let fields) = collection.records[1].raw else { Issue.record("missing source"); return }
    #expect(fields["chapter"] == .signedInteger(9007199254740993))
    let loaded = try JSONDecoder().decode(ReferenceCollection.self, from: JSONEncoder().encode(collection))
    #expect(loaded == collection)
    #expect(try StoredValue(NSNumber(value: UInt64.max)) == .unsignedInteger(UInt64.max))
}
@Test func savedVerseRowsAndRemoval() throws {
    let json = #"[{"bookAbbr":"John","chapter":3,"verse":16,"text":"神爱世人"},null,{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"起初"},{"bookAbbr":"John","chapter":3,"verse":16,"text":"copy"},{"bookAbbr":"Foreign","chapter":1,"verse":1,"text":"x"}]"#
    var saved = ReferenceCollection(json: json, kind: .savedVerses)
    saved.reorder(ids: ["Gen:1:1", "unresolved:1", "Foreign:1:1", "John:3:16"])
    let rows = saved.savedVerseRows
    #expect(rows.map(\.title) == ["创世记 1:1", "Foreign 1:1", "约翰福音 3:16"])
    #expect(rows.map(\.text) == ["起初", "x", "神爱世人"])
    #expect(rows[0].location == .init(book: .gen, chapter: 1, verse: 1))
    #expect(rows[1].location == nil && rows[1].note == "Unknown book")

    let (removed, removal) = try #require(saved.removing(id: "John:3:16"))
    #expect(removed.records.map(\.id) == ["Gen:1:1", "unresolved:0", "Foreign:1:1"])
    #expect(removed.diagnostics.isEmpty)
    let reloaded = try JSONDecoder().decode(ReferenceCollection.self, from: JSONEncoder().encode(removed))
    #expect(reloaded.records.map(\.id) == removed.records.map(\.id))
    #expect(saved.removing(id: "Exod:1:1") == nil)

    let restored = removed.restoring(removal)
    #expect(restored.source == saved.source)
    #expect(restored.records.map(\.id) == saved.records.map(\.id))
}

@Test func removalNeverDropsUnresolvedEntries() throws {
    let json = #"[7,{"bookAbbr":"John","chapter":3,"verse":16},{"bookAbbr":"John","chapter":3,"verse":16,"text":"神爱世人"},{"bookAbbr":"John","chapter":3,"verse":16},{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"起初"}]"#
    var saved = ReferenceCollection(json: json, kind: .savedVerses)
    saved.reorder(ids: ["Gen:1:1", "unresolved:3", "John:3:16", "unresolved:0", "unresolved:1"])
    let (removed, removal) = try #require(saved.removing(id: "John:3:16"))
    #expect(removed.records.map(\.id) == ["Gen:1:1", "unresolved:2", "unresolved:0", "unresolved:1"])
    guard case .array(let values) = removed.source else { Issue.record("not an array"); return }
    #expect(values.count == 4)
    let restored = removed.restoring(removal)
    #expect(restored.source == saved.source)
    #expect(restored.records.map(\.id) == saved.records.map(\.id))
}

@Test func undoKeepsVersesSavedSinceTheRemoval() throws {
    let json = #"[{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"起初"},{"bookAbbr":"John","chapter":3,"verse":16,"text":"神爱世人"}]"#
    let saved = ReferenceCollection(json: json, kind: .savedVerses)
    let (removed, removal) = try #require(saved.removing(id: "Gen:1:1"))
    guard case .array(var values) = removed.source else { Issue.record("not an array"); return }
    values.append(.object(["bookAbbr": .string("Ps"), "chapter": .signedInteger(23), "verse": .signedInteger(1), "text": .string("耶和华是我的牧者")]))
    let current = ReferenceCollection(source: .array(values), kind: .savedVerses)
    let restored = current.restoring(removal)
    #expect(restored.records.map(\.id) == ["Gen:1:1", "John:3:16", "Ps:23:1"])
    #expect(saved.restoring(removal) == saved)
}
