import Foundation
import Testing
import BibleKit
import SettingsKit
import LibraryKit

private func place(_ chapter: Int, verse: Int = 1) -> ReaderPlace {
    ReaderPlace(bookAbbr: "John", chapter: chapter, verse: verse, verseOffset: 0.4)
}

@Test func studyTabOperations() throws {
    var tabs = StudyTabs(reading: place(1))
    tabs.pin(place(1))
    let id = try #require(tabs.tabs.first?.id)
    #expect(tabs.active == nil)
    let duplicate = tabs.pin(place(1, verse: 10))
    #expect(duplicate == .alreadyPinned(id))
    for chapter in 2...8 { tabs.pin(place(chapter)) }
    let full = tabs.pin(place(9))
    #expect(tabs.tabs.count == 8 && full == .full)
    let duplicateAtLimit = tabs.pin(place(1))
    #expect(duplicateAtLimit == .alreadyPinned(id))
    tabs.select(id, saving: place(1, verse: 12))
    #expect(tabs.reading == place(1, verse: 12))
    tabs.select(tabs.tabs[1].id, saving: place(10))
    #expect(tabs.tabs[0].place == place(10))
    tabs.select(id)
    let before = tabs
    let replaced = tabs.replace(id, with: place(20))
    let replacement = try #require(replaced)
    #expect(tabs.tabs.first?.id == id && tabs.tabs.first?.place == place(20))
    #expect(replacement.entries.first?.index == 0 && replacement.previousActive == id)
    tabs.restore(replacement)
    #expect(tabs == before)
    let closedActive = tabs.close(id)
    let active = try #require(closedActive)
    #expect(tabs.active == nil && tabs.activePlace == tabs.reading)
    tabs.restore(active)
    #expect(tabs == before)
    let closedInactive = tabs.close(tabs.tabs[3].id)
    let inactive = try #require(closedInactive)
    #expect(tabs.active == id)
    tabs.restore(inactive)
    #expect(tabs == before)
    let all = tabs.closeAll()
    #expect(tabs.tabs.isEmpty && tabs.active == nil)
    tabs.restore(all)
    #expect(tabs == before)
    let ids = tabs.tabs.map(\.id)
    tabs.move(ids[0], by: -1); tabs.move(ids[7], by: 1)
    #expect(tabs == before)
    tabs.move(ids[0], by: 1)
    #expect(tabs.tabs[1].id == ids[0])
    tabs.select(nil, saving: place(15))
    #expect(tabs.tabs[1].place == place(15))
    tabs.updateActivePlace(ReaderPlace(bookAbbr: "Unavailable", chapter: nil))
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
