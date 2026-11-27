import BibleKit
import Foundation
import LibraryKit
import SettingsKit
import Testing

@Test @MainActor func contextsCleanInstallHasNoPage() throws {
    let bible = try contextBible()
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore())
    #expect(contexts.page == nil)
}

private struct ContextParser: BibleParser {
    func parse(_ data: Data) throws -> [ParsedVerse] {
        BookID.allCases.flatMap { book in
            (1...9).flatMap { chapter in
                (1...4).map { ParsedVerse(book: book, chapter: chapter, number: $0, rawText: "text", text: "text") }
            }
        }
    }
}
private func contextBible() throws -> Bible { try Bible(data: Data(), version: .cuv, parser: ContextParser()) }
@MainActor private func report(_ contexts: ReadingContexts, _ verses: [VerseReference], fraction: Double) {
    contexts.reportScroll([ReaderRow(verses: verses, minY: 0, maxY: 100)], top: fraction * 100)
}
@MainActor private func undoNow(_ contexts: ReadingContexts) throws -> ReadingContexts.UndoNotice { try #require(contexts.undo) }
private func john(_ chapter: Int, verse: Int = 1) -> ReaderPlace { ReaderPlace(bookAbbr: "John", chapter: chapter, verse: verse) }

@Test @MainActor func contextsSwitchCommitsLiveAndExternalJumpKeepsTab() throws {
    let bible = try contextBible()
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore(StudyTabs(reading: john(1))))
    contexts.arrived(at: try #require(contexts.target))
    report(contexts, [try #require(bible.verseReference(book: .john, chapter: 1, number: 3))], fraction: 0.4)
    contexts.perform(.pin(john(2)))
    let id = try #require(contexts.state.tabs.first?.id)
    contexts.perform(.select(id))
    #expect(contexts.state.reading?.verse == 3)
    #expect(contexts.state.reading?.verseOffset == 0.4)
    contexts.open(try #require(bible.chapterReference(book: .john, number: 3)), verse: 4, inReading: true)
    #expect(contexts.state.active == nil)
    #expect(contexts.state.tabs.first?.place == john(2))
    #expect(contexts.currentPlace == john(3, verse: 4))
}

@Test @MainActor func contextsUnavailableSurvivesAllNonMoves() throws {
    let bible = try contextBible()
    for unavailable in [ReaderPlace(bookAbbr: "Missing", chapter: 1), john(99), john(1, verse: 99)] {
        let store = InMemoryStudyTabsStore(StudyTabs(reading: unavailable))
        let contexts = ReadingContexts(bible: bible, store: store)
        contexts.perform(.pin(john(2)))
        let id = try #require(contexts.state.tabs.first?.id)
        if let target = contexts.target { contexts.arrived(at: target) }
        report(contexts, [try #require(bible.verseReference(book: .john, chapter: 1, number: 2))], fraction: 0.8)
        contexts.perform(.close(id))
        contexts.perform(.undo(try undoNow(contexts)))
        contexts.layoutChanged()
        contexts.flush()
        #expect(contexts.currentPlace == unavailable)
        contexts.perform(.select(id))
        contexts.perform(.select(nil))
        #expect(contexts.currentPlace == unavailable)
        let relaunched = ReadingContexts(bible: bible, store: store)
        #expect(relaunched.currentPlace == unavailable)
    }
}

@Test @MainActor func contextsSamePageTurnDoesNothingButOpenReleasesFallback() throws {
    let bible = try contextBible()
    var moves: [ReadingContexts.Move] = []
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore(StudyTabs(reading: john(1, verse: 99))), didMove: { moves.append($0) })
    contexts.turnPage(to: try #require(contexts.page))
    #expect(contexts.currentPlace == john(1, verse: 99))
    contexts.open(try #require(bible.chapterReference(book: .john, number: 1)))
    #expect(contexts.currentPlace == john(1))
    #expect(moves == [.openedPassage])
}

@Test @MainActor func contextsUndoAndDelayedRequestUsePresentState() throws {
    let contexts = ReadingContexts(bible: try contextBible(), store: InMemoryStudyTabsStore(StudyTabs(reading: john(1))))
    contexts.perform(.pin(john(2))); contexts.perform(.pin(john(3)))
    let ids = contexts.state.tabs.map(\.id)
    let request = ReadingContexts.Request.close(ids[0])
    #expect(!contexts.movesReader(request))
    contexts.perform(.select(ids[0]))
    contexts.perform(request)
    #expect(contexts.state.active == nil)
    #expect(contexts.undo?.text == "Closed 约翰福音 2")
    contexts.perform(.select(ids[1]))
    #expect(try contexts.movesReader(.undo(undoNow(contexts))))
    contexts.perform(.undo(try undoNow(contexts)))
    #expect(contexts.state.active == ids[0])
    #expect(contexts.currentPlace == john(2))
    contexts.perform(.select(nil))
    contexts.perform(.replace(ids[0], with: john(1)))
    contexts.perform(.select(ids[0]))
    #expect(try contexts.movesReader(.undo(undoNow(contexts))))
    contexts.perform(.undo(try undoNow(contexts)))
    #expect(contexts.state.tabs.first?.place == john(2))
    #expect(contexts.page == .chapter(try #require(try contextBible().chapterReference(book: .john, number: 2))))
}

@MainActor private final class ContextWait {
    var pending: [(Duration, CheckedContinuation<Void, any Error>)] = []
    func wait(_ duration: Duration) async throws {
        try await withCheckedThrowingContinuation { pending.append((duration, $0)) }
    }
    func release(_ duration: Duration) {
        let matching = pending.filter { $0.0 == duration }
        pending.removeAll { $0.0 == duration }
        for (_, continuation) in matching { continuation.resume() }
    }
}

@Test @MainActor func contextsSettleCannotWriteIntoNextContext() async throws {
    let bible = try contextBible()
    let wait = ContextWait()
    let store = InMemoryStudyTabsStore(StudyTabs(reading: john(1)))
    let contexts = ReadingContexts(bible: bible, store: store, wait: { try await wait.wait($0) })
    contexts.perform(.pin(john(2)))
    let id = try #require(contexts.state.tabs.first?.id)
    contexts.arrived(at: try #require(contexts.target))
    report(contexts, [try #require(bible.verseReference(book: .john, chapter: 1, number: 4))], fraction: 0.3)
    for _ in 0..<10 { await Task.yield() }
    contexts.perform(.select(id))
    wait.release(.milliseconds(500)); wait.release(.seconds(2))
    for _ in 0..<10 { await Task.yield() }
    #expect(contexts.currentPlace == john(2))
    #expect(contexts.state.reading?.verse == 4)
    let reloaded = ReadingContexts(bible: bible, store: store)
    #expect(reloaded.currentPlace == john(2))
}

@Test @MainActor func contextsArrivalLayoutAndScrollSaving() async throws {
    let bible = try contextBible()
    let wait = ContextWait()
    let store = InMemoryStudyTabsStore(StudyTabs(reading: john(1, verse: 3)))
    let contexts = ReadingContexts(bible: bible, store: store, wait: { try await wait.wait($0) })
    let row = (1...4).map { bible.verseReference(book: .john, chapter: 1, number: $0)! }
    report(contexts, row, fraction: 0.8)
    #expect(contexts.currentPlace?.verseOffset == 0)
    contexts.arrived(at: try #require(contexts.target))
    report(contexts, row, fraction: 0.8)
    #expect(contexts.currentPlace?.verse == 3)
    for _ in 0..<10 { await Task.yield() }
    wait.release(.milliseconds(500))
    for _ in 0..<10 { await Task.yield() }
    #expect(ReadingContexts(bible: bible, store: store).currentPlace?.verseOffset == 0)
    contexts.layoutChanged()
    #expect(contexts.target?.verse.number == 3)
    #expect(contexts.target?.fraction == 0)
    wait.release(.seconds(2))
    contexts.turnPage(to: .title(.john))
    #expect(contexts.target == nil)
}

@MainActor private final class UnreadableContextsStore: CodableStore {
    enum Failure: Error { case unreadable }
    var writes = 0
    func load() throws -> StudyTabs? { throw Failure.unreadable }
    func save(_ value: StudyTabs) throws { writes += 1 }
}
@Test @MainActor func contextsUnreadableStoreNeverWrites() throws {
    let store = UnreadableContextsStore()
    let contexts = ReadingContexts(bible: try contextBible(), store: store)
    #expect(contexts.page == nil)
    contexts.perform(.pin(john(2)))
    contexts.perform(.select(contexts.state.tabs[0].id))
    contexts.flush()
    contexts.perform(.closeAll)
    contexts.perform(.undo(try undoNow(contexts)))
    #expect(store.writes == 0)
}

@Test @MainActor func contextsPinChoicesReplacementAndReorder() throws {
    let contexts = ReadingContexts(bible: try contextBible(), store: InMemoryStudyTabsStore())
    #expect(contexts.pinChoices(for: john(1)) == .pin)
    for chapter in 1...8 { contexts.perform(.pin(john(chapter))) }
    let ids = contexts.state.tabs.map(\.id)
    contexts.perform(.select(ids[0]))
    #expect(contexts.pinChoices(for: john(1)) == .goTo(ids[0], isActive: true))
    #expect(contexts.pinChoices(for: john(2)) == .goTo(ids[1], isActive: false))
    guard case .replace(let choices) = contexts.pinChoices(for: john(9)) else { Issue.record("Expected replacements"); return }
    #expect(choices.map(\.tab.id) == ids)
    #expect(choices.map(\.available) == [false, true, true, true, true, true, true, true])
    contexts.perform(.replace(ids[0], with: john(9)))
    #expect(contexts.state.tabs[0].place == john(1))
    contexts.perform(.move(ids[0], by: 3))
    #expect(contexts.state.tabs.map(\.id) == [ids[1], ids[2], ids[3], ids[0], ids[4], ids[5], ids[6], ids[7]])
}

@Test @MainActor func contextsContinuousScrollPersistsLatestAnchorAtTwoSeconds() async throws {
    let bible = try contextBible()
    let wait = ContextWait()
    let store = InMemoryStudyTabsStore(StudyTabs(reading: john(1)))
    let contexts = ReadingContexts(bible: bible, store: store, wait: { try await wait.wait($0) })
    contexts.arrived(at: try #require(contexts.target))
    for verse in 2...4 {
        report(contexts, [try #require(bible.verseReference(book: .john, chapter: 1, number: verse))], fraction: 0.2)
        for _ in 0..<10 { await Task.yield() }
    }
    #expect(ReadingContexts(bible: bible, store: store).currentPlace?.verse == 1)
    wait.release(.seconds(2))
    for _ in 0..<10 { await Task.yield() }
    #expect(ReadingContexts(bible: bible, store: store).currentPlace?.verse == 4)
    wait.release(.milliseconds(500))
}

@Test @MainActor func contextsTurningAPageLeavesItsScrollAlone() throws {
    let bible = try contextBible()
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore(StudyTabs(reading: john(1, verse: 3))))
    #expect(contexts.target?.verse.number == 3)
    contexts.turnPage(to: .chapter(try #require(bible.chapterReference(book: .john, number: 2))))
    #expect(contexts.target == nil)
    report(contexts, [try #require(bible.verseReference(book: .john, chapter: 2, number: 4))], fraction: 0.5)
    var expected = john(2, verse: 4)
    expected.verseOffset = 0.5
    #expect(contexts.currentPlace == expected)
}

@Test @MainActor func contextsOpeningAVerseTheBibleLacksIsNotAnUnavailablePlace() throws {
    let bible = try contextBible()
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore())
    contexts.open(try #require(bible.chapterReference(book: .john, number: 2)), verse: 99)
    #expect(contexts.currentPlace == john(2))
    contexts.arrived(at: try #require(contexts.target))
    report(contexts, [try #require(bible.verseReference(book: .john, chapter: 2, number: 3))], fraction: 0)
    #expect(contexts.currentPlace == john(2, verse: 3))
}

@Test @MainActor func contextsClosingTheActiveTabWithNoReadingPlaceOpensGenesis() throws {
    let bible = try contextBible()
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore())
    contexts.perform(.pin(john(2)))
    contexts.perform(.select(contexts.state.tabs[0].id))
    contexts.perform(.closeAll)
    #expect(contexts.page == .chapter(try #require(bible.chapterReference(book: .gen, number: 1))))
}

@MainActor private final class CountingContextsStore: CodableStore {
    var value: StudyTabs?
    var writes = 0
    init(_ value: StudyTabs?) { self.value = value }
    func load() throws -> StudyTabs? { value }
    func save(_ value: StudyTabs) throws { self.value = value; writes += 1 }
}

@Test @MainActor func contextsSettlingWhereItAlreadyWasDoesNotSave() async throws {
    let bible = try contextBible()
    let wait = ContextWait()
    let store = CountingContextsStore(StudyTabs(reading: john(1, verse: 2)))
    let contexts = ReadingContexts(bible: bible, store: store, wait: { try await wait.wait($0) })
    contexts.arrived(at: try #require(contexts.target))
    report(contexts, [try #require(bible.verseReference(book: .john, chapter: 1, number: 2))], fraction: 0)
    for _ in 0..<10 { await Task.yield() }
    wait.release(.milliseconds(500)); wait.release(.seconds(2))
    for _ in 0..<10 { await Task.yield() }
    #expect(store.writes == 0)
}

@Test @MainActor func contextsLayoutChangeSavesTheScrollItCommits() throws {
    let bible = try contextBible()
    let store = InMemoryStudyTabsStore(StudyTabs(reading: john(1)))
    let contexts = ReadingContexts(bible: bible, store: store)
    contexts.arrived(at: try #require(contexts.target))
    report(contexts, [try #require(bible.verseReference(book: .john, chapter: 1, number: 4))], fraction: 0.6)
    contexts.layoutChanged()
    #expect(try store.load()?.reading == john(1, verse: 4))
}

@Test @MainActor func contextsOfferNoPinForAPlaceTheBibleLacks() throws {
    let contexts = ReadingContexts(bible: try contextBible(), store: InMemoryStudyTabsStore())
    let missing = [ReaderPlace(bookAbbr: "Missing", chapter: 1), john(99), john(2, verse: 99), ReaderPlace(bookAbbr: "John", chapter: nil)]
    for place in missing { #expect(contexts.pinChoices(for: place) == nil) }
    for chapter in 1...8 { contexts.perform(.pin(john(chapter))) }
    for place in missing where place.chapter != 2 { #expect(contexts.pinChoices(for: place) == nil) }
    #expect(contexts.pinChoices(for: john(2, verse: 99)) == .goTo(contexts.state.tabs[1].id, isActive: false))
}

@Test @MainActor func contextsARequestThatDoesNothingKeepsThePendingScrollSave() async throws {
    let bible = try contextBible()
    let wait = ContextWait()
    let store = InMemoryStudyTabsStore(StudyTabs(reading: john(1)))
    let contexts = ReadingContexts(bible: bible, store: store, wait: { try await wait.wait($0) })
    contexts.arrived(at: try #require(contexts.target))
    report(contexts, [try #require(bible.verseReference(book: .john, chapter: 1, number: 4))], fraction: 0)
    for _ in 0..<10 { await Task.yield() }
    contexts.perform(.select(nil))
    wait.release(.milliseconds(500))
    for _ in 0..<10 { await Task.yield() }
    #expect(try store.load()?.reading == john(1, verse: 4))
    wait.release(.seconds(2))
}

@Test @MainActor func contextsPinningKeepsTheReaderGoesToADuplicateAndRefusesANinthTab() throws {
    let contexts = ReadingContexts(bible: try contextBible(), store: InMemoryStudyTabsStore(StudyTabs(reading: john(1))))
    let pinned = contexts.perform(.pin(john(1)))
    #expect(!pinned.movedReader && pinned.notice == "Pinned as a tab")
    let id = try #require(contexts.state.tabs.first?.id)
    #expect(contexts.state.active == nil)
    let duplicate = contexts.perform(.pin(john(1, verse: 3)))
    #expect(duplicate.movedReader && duplicate.notice == nil)
    #expect(contexts.state.active == id && contexts.currentPlace == john(1))
    #expect(!contexts.perform(.pin(john(1, verse: 4))).movedReader)
    for chapter in 2...8 { contexts.perform(.pin(john(chapter))) }
    let ninth = contexts.perform(.pin(john(9)))
    #expect(!ninth.movedReader && ninth.notice == "Eight tabs are pinned")
    #expect(contexts.state.tabs.map(\.place) == (1...8).map { john($0) })
}

@MainActor private func threeTabs(moves: @escaping @MainActor (ReadingContexts.Move) -> Void = { _ in }) throws -> (ReadingContexts, [StudyTab.ID]) {
    let contexts = ReadingContexts(bible: try contextBible(), store: InMemoryStudyTabsStore(StudyTabs(reading: john(1))), didMove: moves)
    for chapter in 2...4 { contexts.perform(.pin(john(chapter))) }
    let ids = contexts.state.tabs.map(\.id)
    contexts.perform(.select(ids[0]))
    return (contexts, ids)
}

@Test @MainActor func contextsSayBeforehandWhichRequestsMoveTheReader() throws {
    typealias Make = @MainActor (ReadingContexts, [StudyTab.ID]) throws -> ReadingContexts.Request
    let cases: [(String, Bool, Make)] = [
        ("select the active tab", false, { _, ids in .select(ids[0]) }),
        ("select another tab", true, { _, ids in .select(ids[1]) }),
        ("select Reading", true, { _, _ in .select(nil) }),
        ("select a tab that is gone", false, { _, _ in .select(UUID()) }),
        ("pin a new chapter", false, { _, _ in .pin(john(5)) }),
        ("pin the active tab's chapter", false, { _, _ in .pin(john(2, verse: 3)) }),
        ("pin another tab's chapter", true, { _, _ in .pin(john(3, verse: 2)) }),
        ("replace another tab", false, { _, ids in .replace(ids[1], with: john(6)) }),
        ("replace the active tab", false, { _, ids in .replace(ids[0], with: john(6)) }),
        ("close the active tab", true, { _, ids in .close(ids[0]) }),
        ("close another tab", false, { _, ids in .close(ids[1]) }),
        ("close all from a tab", true, { _, _ in .closeAll }),
        ("close all from Reading", false, { contexts, _ in contexts.perform(.select(nil)); return .closeAll }),
        ("move", false, { _, ids in .move(ids[0], by: 1) }),
        ("move onto", false, { _, ids in .moveOnto(ids[2], target: ids[0]) }),
        ("undo closing the active tab", true, { contexts, ids in contexts.perform(.close(ids[0])); return .undo(try undoNow(contexts)) }),
        ("undo closing another tab", false, { contexts, ids in contexts.perform(.close(ids[1])); return .undo(try undoNow(contexts)) }),
        ("expire", false, { contexts, ids in contexts.perform(.close(ids[0])); return .expire(try undoNow(contexts)) }),
    ]
    for (name, moves, make) in cases {
        var changes = 0
        let (contexts, ids) = try threeTabs { if $0 == .contextChange { changes += 1 } }
        let request = try make(contexts, ids)
        let before = changes
        #expect(contexts.movesReader(request) == moves, "\(name)")
        #expect(contexts.perform(request).movedReader == moves, "\(name)")
        #expect((changes > before) == moves, "\(name)")
    }
}

@Test @MainActor func contextsShowNoticesOnlyForPinsAndKeepUndoUntilAnotherChange() throws {
    let (contexts, ids) = try threeTabs()
    let replaced = contexts.perform(.replace(ids[1], with: john(9)))
    #expect(replaced.notice == nil && contexts.undo?.text == "Replaced 约翰福音 3")
    #expect(contexts.perform(.move(ids[0], by: -1)).notice == nil && contexts.undo != nil)
    #expect(contexts.perform(.pin(john(2))).notice == nil && contexts.undo != nil)
    contexts.perform(.move(ids[0], by: 1))
    #expect(contexts.undo == nil)

    contexts.perform(.close(ids[2]))
    let closed = try undoNow(contexts)
    #expect(contexts.perform(.pin(john(5))).notice == "Pinned as a tab" && contexts.undo == nil)

    contexts.perform(.close(ids[1]))
    #expect(contexts.perform(.expire(closed)).notice == nil && contexts.undo?.text == "Closed 约翰福音 9")
    contexts.perform(.expire(try undoNow(contexts)))
    #expect(contexts.undo == nil)

    contexts.perform(.pin(john(6)))
    contexts.perform(.close(ids[0]))
    contexts.perform(.moveOnto(contexts.state.tabs[1].id, target: contexts.state.tabs[0].id))
    #expect(contexts.undo == nil)
}

@Test @MainActor func contextsUndoRestoresSlotsPlacesAndTheActiveTab() throws {
    let contexts = ReadingContexts(bible: try contextBible(), store: InMemoryStudyTabsStore(StudyTabs(reading: john(1))))
    for chapter in 2...6 { contexts.perform(.pin(john(chapter))) }
    let ids = contexts.state.tabs.map(\.id)
    contexts.perform(.select(ids[1]))
    let before = contexts.state

    contexts.perform(.replace(ids[2], with: john(9)))
    #expect(contexts.state.tabs[2].id == ids[2] && contexts.state.tabs[2].place == john(9))
    #expect(try contexts.undo?.text == "Replaced 约翰福音 4" && !contexts.movesReader(.undo(undoNow(contexts))))
    contexts.perform(.undo(try undoNow(contexts)))
    #expect(contexts.state == before)

    contexts.perform(.close(ids[3]))
    #expect(contexts.state.active == ids[1])
    contexts.perform(.undo(try undoNow(contexts)))
    #expect(contexts.state == before)

    contexts.perform(.close(ids[1]))
    #expect(contexts.state.active == nil && contexts.currentPlace == john(1))
    contexts.perform(.undo(try undoNow(contexts)))
    #expect(contexts.state == before)

    contexts.perform(.closeAll)
    #expect(contexts.state.tabs.isEmpty && contexts.state.active == nil && contexts.undo?.text == "Closed 5 tabs")
    contexts.perform(.undo(try undoNow(contexts)))
    #expect(contexts.state == before && contexts.currentPlace == john(3))
}

@Test @MainActor func contextsUndoKeepsPlacesMovedSinceTheClose() throws {
    let bible = try contextBible()
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore(StudyTabs(reading: john(1))))
    func read(_ chapter: Int, verse: Int) throws {
        contexts.open(try #require(bible.chapterReference(book: .john, number: chapter)), verse: verse)
    }
    for chapter in 2...4 { contexts.perform(.pin(john(chapter))) }
    let ids = contexts.state.tabs.map(\.id)
    contexts.perform(.select(ids[0]))
    contexts.perform(.close(ids[0]))
    try read(1, verse: 4)
    contexts.perform(.undo(try undoNow(contexts)))
    #expect(contexts.state.active == ids[0] && contexts.state.reading == john(1, verse: 4))
    #expect(contexts.state.tabs.map(\.id) == ids)

    contexts.perform(.close(ids[2]))
    try read(2, verse: 3)
    contexts.perform(.select(ids[1]))
    try read(5, verse: 2)
    #expect(try !contexts.movesReader(.undo(undoNow(contexts))))
    contexts.perform(.undo(try undoNow(contexts)))
    #expect(contexts.state.active == ids[1])
    #expect(contexts.state.tabs.map(\.place) == [john(2, verse: 3), john(5, verse: 2), john(4)])
}

@Test @MainActor func contextsMoveShiftsTheTabsBetweenAndStopsAtTheEnds() throws {
    let contexts = ReadingContexts(bible: try contextBible(), store: InMemoryStudyTabsStore(StudyTabs(reading: john(1))))
    for chapter in 2...6 { contexts.perform(.pin(john(chapter))) }
    var chapters: [Int?] { contexts.state.tabs.map(\.place.chapter) }
    let first = contexts.state.tabs[0].id, last = contexts.state.tabs[4].id
    contexts.perform(.select(first))
    contexts.perform(.move(first, by: -1)); contexts.perform(.move(last, by: 1))
    #expect(chapters == [2, 3, 4, 5, 6])
    contexts.perform(.move(first, by: 3))
    #expect(chapters == [3, 4, 5, 2, 6] && contexts.state.active == first)
    contexts.perform(.move(first, by: -2))
    #expect(chapters == [3, 2, 4, 5, 6])
    contexts.perform(.move(first, by: 4)); contexts.perform(.move(first, by: -2))
    #expect(chapters == [3, 2, 4, 5, 6] && contexts.state.active == first)
}

@Test @MainActor func contextsStateRoundTripsThroughTheStoredFormat() throws {
    let contexts = ReadingContexts(bible: try contextBible(), store: InMemoryStudyTabsStore(StudyTabs(reading: john(1))))
    contexts.perform(.pin(john(2))); contexts.perform(.pin(john(3, verse: 4)))
    contexts.perform(.select(contexts.state.tabs[1].id))
    #expect(try JSONDecoder().decode(StudyTabs.self, from: JSONEncoder().encode(contexts.state)) == contexts.state)
}

@Test @MainActor func contextsUndoPredictionCountsScrollingNotYetSaved() throws {
    let bible = try contextBible()
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore(StudyTabs(reading: john(3))))
    contexts.perform(.pin(john(1)))
    let id = try #require(contexts.state.tabs.first?.id)
    contexts.perform(.replace(id, with: john(2)))
    contexts.perform(.select(id))
    contexts.turnPage(to: .chapter(try #require(bible.chapterReference(book: .john, number: 1))))
    report(contexts, [try #require(bible.verseReference(book: .john, chapter: 1, number: 4))], fraction: 0)
    let undo = ReadingContexts.Request.undo(try #require(contexts.undo))
    #expect(contexts.movesReader(undo))
    contexts.perform(undo)
    #expect(contexts.target?.verse.number == 1 && contexts.currentPlace == john(1))
}

@Test @MainActor func contextsUndoOfAnUntouchedTabIgnoresScrollingNotYetSaved() throws {
    let bible = try contextBible()
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore(StudyTabs(reading: john(1))))
    contexts.perform(.pin(john(2)))
    contexts.arrived(at: try #require(contexts.target))
    contexts.perform(.close(try #require(contexts.state.tabs.first?.id)))
    report(contexts, [try #require(bible.verseReference(book: .john, chapter: 1, number: 4))], fraction: 0)
    #expect(try !contexts.movesReader(.undo(undoNow(contexts))))
}

@Test @MainActor func contextsDelayedUndoNeverUndoesANewerChange() throws {
    let contexts = ReadingContexts(bible: try contextBible(), store: InMemoryStudyTabsStore(StudyTabs(reading: john(1))))
    contexts.perform(.pin(john(2))); contexts.perform(.pin(john(3)))
    let ids = contexts.state.tabs.map(\.id)
    contexts.perform(.close(ids[0]))
    let delayed = ReadingContexts.Request.undo(try #require(contexts.undo))
    contexts.perform(.close(ids[1]))
    #expect(!contexts.movesReader(delayed))
    contexts.perform(delayed)
    #expect(contexts.state.tabs.isEmpty && contexts.undo?.text == "Closed 约翰福音 3")
}

@Test @MainActor func contextsOpeningTheSameVerseAgainIsANewTarget() throws {
    let bible = try contextBible()
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore())
    let chapter = try #require(bible.chapterReference(book: .john, number: 2))
    contexts.open(chapter, verse: 3)
    let first = try #require(contexts.target)
    contexts.open(chapter, verse: 3)
    contexts.arrived(at: first)
    #expect(contexts.target != nil)
    contexts.arrived(at: try #require(contexts.target))
    #expect(contexts.target == nil)
}

@Test @MainActor func contextsDropOntoATabTakesItsSlot() throws {
    let contexts = ReadingContexts(bible: try contextBible(), store: InMemoryStudyTabsStore(StudyTabs(reading: john(1))))
    contexts.perform(.pin(john(1))); contexts.perform(.pin(john(2))); contexts.perform(.pin(john(3)))
    let ids = contexts.state.tabs.map(\.id)
    contexts.perform(.moveOnto(ids[0], target: ids[2]))
    #expect(contexts.state.tabs.map(\.id) == [ids[1], ids[2], ids[0]])
    contexts.perform(.moveOnto(ids[0], target: ids[1]))
    #expect(contexts.state.tabs.map(\.id) == [ids[0], ids[1], ids[2]])
    contexts.perform(.moveOnto(ids[1], target: ids[1]))
    contexts.perform(.moveOnto(UUID(), target: ids[1]))
    #expect(contexts.state.tabs.map(\.id) == ids)
}

@MainActor private func settledContexts(_ bible: Bible) throws -> ReadingContexts {
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore(StudyTabs(reading: john(1))))
    contexts.arrived(at: try #require(contexts.target))
    return contexts
}

@Test @MainActor func contextsTopRowIsTheFirstWhoseBottomIsBelowTheTop() throws {
    let bible = try contextBible()
    let contexts = try settledContexts(bible)
    let verses = (1...4).map { bible.verseReference(book: .john, chapter: 1, number: $0)! }
    let rows = [ReaderRow(verses: [verses[0]], minY: 0, maxY: 100), ReaderRow(verses: [verses[1]], minY: 100, maxY: 300),
                ReaderRow(verses: [verses[2]], minY: 300, maxY: 320)]
    contexts.reportScroll(rows, top: 150)
    #expect(contexts.currentPlace == ReaderPlace(bookAbbr: "John", chapter: 1, verse: 2, verseOffset: 0.25))
    contexts.reportScroll(rows, top: 99.6)
    #expect(contexts.currentPlace?.verse == 2 && contexts.currentPlace?.verseOffset == 0)
    contexts.reportScroll(rows, top: 900)
    #expect(contexts.currentPlace == ReaderPlace(bookAbbr: "John", chapter: 1, verse: 3, verseOffset: 0.99))
}

@Test @MainActor func contextsKeepAPlaceDeepInARowTallerThanTheScreen() throws {
    let bible = try contextBible()
    let contexts = try settledContexts(bible)
    let verse = try #require(bible.verseReference(book: .john, chapter: 1, number: 2))
    contexts.reportScroll([ReaderRow(verses: [verse], minY: 400, maxY: 4400)], top: 3401)
    #expect(contexts.currentPlace == ReaderPlace(bookAbbr: "John", chapter: 1, verse: 2, verseOffset: 0.75))
}

@Test @MainActor func contextsRecordNoOffsetInAParagraphBlockAndKeepItsCurrentVerse() throws {
    let bible = try contextBible()
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore(StudyTabs(reading: john(1, verse: 3))))
    contexts.arrived(at: try #require(contexts.target))
    let block = (1...4).map { bible.verseReference(book: .john, chapter: 1, number: $0)! }
    contexts.reportScroll([ReaderRow(verses: block, minY: 0, maxY: 600)], top: 450)
    #expect(contexts.currentPlace == ReaderPlace(bookAbbr: "John", chapter: 1, verse: 3, verseOffset: 0))
}

@Test @MainActor func contextsIgnoreAReportWithNoRows() throws {
    let contexts = try settledContexts(try contextBible())
    let before = contexts.currentPlace
    contexts.reportScroll([], top: 200)
    #expect(contexts.currentPlace == before)
}

@Test @MainActor func contextsARequestThatDoesNothingStillSavesTheScrollItFlushes() async throws {
    let bible = try contextBible()
    let wait = ContextWait()
    let store = InMemoryStudyTabsStore(StudyTabs(reading: john(1)))
    let contexts = ReadingContexts(bible: bible, store: store, wait: { try await wait.wait($0) })
    contexts.arrived(at: try #require(contexts.target))
    report(contexts, [try #require(bible.verseReference(book: .john, chapter: 1, number: 4))], fraction: 0)
    contexts.perform(.select(nil))
    #expect(try store.load()?.reading == john(1, verse: 4))
    wait.release(.milliseconds(500)); wait.release(.seconds(2))
}
