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
    let inactiveID = tabs.tabs[1].id
    let replaced = tabs.replace(inactiveID, with: place(20))
    let replacement = try #require(replaced)
    #expect(tabs.tabs[1].id == inactiveID && tabs.tabs[1].place == place(20))
    #expect(replacement.entries.first?.index == 1 && replacement.previousActive == id)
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

@Test func undoKeepsPlacesMovedSinceTheClose() throws {
    var tabs = StudyTabs(reading: place(1))
    tabs.pin(place(2)); tabs.pin(place(3)); tabs.pin(place(4))
    let ids = tabs.tabs.map(\.id)
    tabs.select(ids[0], saving: place(1, verse: 5))
    let closingActive = tabs.close(ids[0])
    let closedActive = try #require(closingActive)
    // Back in Reading after the close; reading on, then undo.
    tabs.updateActivePlace(place(1, verse: 9))
    tabs.restore(closedActive)
    #expect(tabs.active == ids[0] && tabs.reading == place(1, verse: 9))
    #expect(tabs.tabs.map(\.id) == ids)

    // Closing an inactive tab, then moving to another, must not pull the reader back.
    let closingInactive = tabs.close(ids[2])
    let closedInactive = try #require(closingInactive)
    tabs.select(ids[1], saving: place(2, verse: 3))
    tabs.updateActivePlace(place(3, verse: 7))
    tabs.restore(closedInactive)
    #expect(tabs.active == ids[1] && tabs.tabs[1].place == place(3, verse: 7))
    #expect(tabs.tabs[0].place == place(2, verse: 3) && tabs.tabs[2].place == place(4))

    // Undo of a replace puts the old place back.
    let replacing = tabs.replace(ids[2], with: place(20))
    let replaced = try #require(replacing)
    tabs.restore(replaced)
    #expect(tabs.tabs[2].place == place(4))
}

@Test func readingPlaceFollowsTheRememberedChapter() throws {
    let remembered = try #require(ReadingPosition(bookAbbr: "John", chapter: 3))
    #expect(StudyTabs().readingPlace(remembered: nil) == nil)
    #expect(StudyTabs().readingPlace(remembered: remembered) == ReaderPlace(bookAbbr: "John", chapter: 3))
    let same = ReaderPlace(bookAbbr: "John", chapter: 3, verse: 16, verseOffset: 0.4)
    #expect(StudyTabs(reading: same).readingPlace(remembered: remembered) == same)
    // Written elsewhere (the import): the remembered chapter wins, at verse 1.
    #expect(StudyTabs(reading: place(9, verse: 4)).readingPlace(remembered: remembered) == ReaderPlace(bookAbbr: "John", chapter: 3))
    let title = ReaderPlace(bookAbbr: "Rom", chapter: nil)
    #expect(StudyTabs(reading: title).readingPlace(remembered: remembered) == title)
    #expect(StudyTabs(reading: same).readingPlace(remembered: nil) == same)
}

@Test func movingAStudyTabSeveralSlotsShiftsTheTabsBetween() {
    var tabs = StudyTabs(reading: place(1))
    for chapter in 2...6 { tabs.pin(place(chapter)) }
    var chapters: [Int?] { tabs.tabs.map(\.place.chapter) }
    let first = tabs.tabs[0].id
    tabs.select(first)

    tabs.move(first, by: 3)
    #expect(chapters == [3, 4, 5, 2, 6] && tabs.active == first)
    tabs.move(first, by: -2)
    #expect(chapters == [3, 2, 4, 5, 6] && tabs.active == first)

    tabs.move(first, by: 4)
    tabs.move(first, by: -2)
    #expect(chapters == [3, 2, 4, 5, 6])
}

@Test func activeStudyTabCannotBeReplaced() {
    var tabs = StudyTabs(reading: place(1))
    tabs.pin(place(2)); tabs.pin(place(3))
    let ids = tabs.tabs.map(\.id)
    tabs.select(ids[0])
    let before = tabs

    let refused = tabs.replace(ids[0], with: place(20))
    #expect(refused == nil && tabs == before)

    let allowed = tabs.replace(ids[1], with: place(20))
    #expect(allowed != nil && tabs.tabs.map(\.place.chapter) == [2, 20])
}
