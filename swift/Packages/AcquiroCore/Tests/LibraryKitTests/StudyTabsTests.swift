import Foundation
import Testing
import BibleKit
import SettingsKit
import LibraryKit

@Test func studyTabsCodableKeepsUnavailablePlaces() throws {
    let json = #"{"tabs":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","place":{"bookAbbr":"John","chapter":3,"verse":16,"verseOffset":0.4}}],"active":"6F9619FF-8B86-D011-B42D-00C04FC964FF","reading":{"bookAbbr":"Unavailable","verse":1,"verseOffset":0}}"#
    let tabs = try JSONDecoder().decode(StudyTabs.self, from: Data(json.utf8))
    #expect(tabs.activePlace == ReaderPlace(bookAbbr: "John", chapter: 3, verse: 16, verseOffset: 0.4))
    #expect(tabs.reading == ReaderPlace(bookAbbr: "Unavailable", chapter: nil))
    #expect(try JSONDecoder().decode(StudyTabs.self, from: JSONEncoder().encode(tabs)) == tabs)
}

private struct TabBibleParser: BibleParser {
    func parse(_ data: Data) throws -> [ParsedVerse] {
        BookID.allCases.flatMap { book in
            (1...6).map { .init(book: book, chapter: 1, number: $0, rawText: "", text: "") }
        }
    }
}

@MainActor @Test func studyTabSeedingAndPersistence() throws {
    let bible = try Bible(data: Data(), version: .cuv, parser: TabBibleParser())
    var legacy = ReferenceCollection(json: #"[{"bookAbbr":"Gen","chapter":1,"verse":1},{"bookAbbr":"Gen","chapter":1,"verse":2},{"bookAbbr":"Missing","chapter":1,"verse":1},{"bookAbbr":"John","chapter":1,"verse":1},{"bookAbbr":"Gen","chapter":1,"verse":3}]"#, kind: .studyTabs)
    legacy.reorder(ids: legacy.records.reversed().map(\.id))
    let old = InMemoryReferenceStore(legacy)
    let destination = InMemoryStudyTabsStore()
    let store = SeededStudyTabsStore(destination: destination, legacy: old, bible: bible)
    let seeded = try #require(try store.load())
    #expect(seeded.tabs.map(\.place.bookAbbr) == ["John", "Gen", "Gen"])
    #expect(seeded.tabs.map(\.place.verse) == [1, 2, 1])
    #expect(seeded.tabs.allSatisfy { $0.place.verseOffset == 0 })
    #expect(seeded.active == nil && seeded.reading == nil)
    #expect(try old.load() == legacy)
    #expect(try store.load() == seeded)
    try store.save(StudyTabs())
    #expect(try store.load()?.tabs.isEmpty == true)
    let suite = "StudyTabsTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let persisted = UserDefaultsStudyTabsStore(key: "library.studyTabs.v2", defaults: defaults)
    try persisted.save(seeded)
    #expect(try persisted.load() == seeded)
}
