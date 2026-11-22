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
            (1...3).flatMap { chapter in
                (1...4).map { ParsedVerse(book: book, chapter: chapter, number: $0, rawText: "text", text: "text") }
            }
        }
    }
}
private func contextBible() throws -> Bible { try Bible(data: Data(), version: .cuv, parser: ContextParser()) }
private func cp(_ chapter: Int, verse: Int = 1) -> ReaderPlace { ReaderPlace(bookAbbr: "John", chapter: chapter, verse: verse) }

@Test @MainActor func contextsSeedOnlyFillsMissingReading() throws {
    let store = InMemoryStudyTabsStore()
    let contexts = ReadingContexts(bible: try contextBible(), store: store,
                                   readingPosition: ReadingPosition(bookAbbr: "John", chapter: 2))
    #expect(contexts.currentPlace == cp(2))
    #expect(contexts.target?.verse.number == 1)
    contexts.open(try #require(try contextBible().chapterReference(book: .john, number: 3)), verse: 3)
    let relaunched = ReadingContexts(bible: try contextBible(), store: store,
                                     readingPosition: ReadingPosition(bookAbbr: "John", chapter: 1))
    #expect(relaunched.currentPlace == cp(3, verse: 3))
}

@Test @MainActor func contextsSwitchCommitsLiveAndExternalJumpKeepsTab() throws {
    let bible = try contextBible()
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore(StudyTabs(reading: cp(1))))
    contexts.arrived(at: try #require(contexts.target))
    contexts.reportScroll(topRow: [try #require(bible.verseReference(book: .john, chapter: 1, number: 3))], fraction: 0.4)
    contexts.pin(cp(2))
    let id = try #require(contexts.state.tabs.first?.id)
    contexts.perform(.select(id))
    #expect(contexts.state.reading?.verse == 3)
    #expect(contexts.state.reading?.verseOffset == 0.4)
    contexts.open(try #require(bible.chapterReference(book: .john, number: 3)), verse: 4, inReading: true)
    #expect(contexts.state.active == nil)
    #expect(contexts.state.tabs.first?.place == cp(2))
    #expect(contexts.currentPlace == cp(3, verse: 4))
}

@Test @MainActor func contextsUnavailableSurvivesAllNonMoves() throws {
    let bible = try contextBible()
    for unavailable in [ReaderPlace(bookAbbr: "Missing", chapter: 1), cp(99), cp(1, verse: 99)] {
        let store = InMemoryStudyTabsStore(StudyTabs(reading: unavailable))
        let contexts = ReadingContexts(bible: bible, store: store)
        contexts.pin(cp(2))
        let id = try #require(contexts.state.tabs.first?.id)
        if let target = contexts.target { contexts.arrived(at: target) }
        contexts.reportScroll(topRow: [try #require(bible.verseReference(book: .john, chapter: 1, number: 2))], fraction: 0.8)
        contexts.perform(.close(id))
        contexts.perform(.undo)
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
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore(StudyTabs(reading: cp(1, verse: 99))), didMove: { moves.append($0) })
    contexts.turnPage(to: try #require(contexts.page))
    #expect(contexts.currentPlace == cp(1, verse: 99))
    contexts.open(try #require(bible.chapterReference(book: .john, number: 1)))
    #expect(contexts.currentPlace == cp(1))
    #expect(moves == [.openedPassage])
}

@Test @MainActor func contextsUndoAndDelayedRequestUsePresentState() throws {
    let contexts = ReadingContexts(bible: try contextBible(), store: InMemoryStudyTabsStore(StudyTabs(reading: cp(1))))
    contexts.pin(cp(2)); contexts.pin(cp(3))
    let ids = contexts.state.tabs.map(\.id)
    let request = ReadingContexts.Request.close(ids[0])
    #expect(!contexts.movesReader(request))
    contexts.perform(.select(ids[0]))
    contexts.perform(request)
    #expect(contexts.state.active == nil)
    #expect(contexts.undo?.text == "Closed 约翰福音 2")
    contexts.perform(.select(ids[1]))
    #expect(contexts.movesReader(.undo))
    contexts.perform(.undo)
    #expect(contexts.state.active == ids[0])
    #expect(contexts.currentPlace == cp(2))
    contexts.perform(.select(nil))
    contexts.replace(ids[0], with: cp(1))
    contexts.perform(.select(ids[0]))
    #expect(contexts.movesReader(.undo))
    contexts.perform(.undo)
    #expect(contexts.state.tabs.first?.place == cp(2))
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
    let store = InMemoryStudyTabsStore(StudyTabs(reading: cp(1)))
    let contexts = ReadingContexts(bible: bible, store: store, wait: { try await wait.wait($0) })
    contexts.pin(cp(2))
    let id = try #require(contexts.state.tabs.first?.id)
    contexts.arrived(at: try #require(contexts.target))
    contexts.reportScroll(topRow: [try #require(bible.verseReference(book: .john, chapter: 1, number: 4))], fraction: 0.3)
    for _ in 0..<10 { await Task.yield() }
    contexts.perform(.select(id))
    wait.release(.milliseconds(500)); wait.release(.seconds(2))
    for _ in 0..<10 { await Task.yield() }
    #expect(contexts.currentPlace == cp(2))
    #expect(contexts.state.reading?.verse == 4)
    let reloaded = ReadingContexts(bible: bible, store: store)
    #expect(reloaded.currentPlace == cp(2))
}

@Test @MainActor func contextsArrivalLayoutAndScrollSaving() async throws {
    let bible = try contextBible()
    let wait = ContextWait()
    let store = InMemoryStudyTabsStore(StudyTabs(reading: cp(1, verse: 3)))
    let contexts = ReadingContexts(bible: bible, store: store, wait: { try await wait.wait($0) })
    let row = (1...4).map { bible.verseReference(book: .john, chapter: 1, number: $0)! }
    contexts.reportScroll(topRow: row, fraction: 0.8)
    #expect(contexts.currentPlace?.verseOffset == 0)
    contexts.arrived(at: try #require(contexts.target))
    contexts.reportScroll(topRow: row, fraction: 0.8)
    #expect(contexts.currentPlace?.verse == 3)
    for _ in 0..<10 { await Task.yield() }
    wait.release(.milliseconds(500))
    for _ in 0..<10 { await Task.yield() }
    #expect(ReadingContexts(bible: bible, store: store).currentPlace?.verseOffset == 0.8)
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
@Test @MainActor func contextsUnreadableStoreIgnoresSeedAndNeverWrites() throws {
    let store = UnreadableContextsStore()
    let contexts = ReadingContexts(bible: try contextBible(), store: store,
                                   readingPosition: ReadingPosition(bookAbbr: "John", chapter: 1))
    #expect(contexts.page == nil)
    contexts.pin(cp(2))
    contexts.perform(.select(contexts.state.tabs[0].id))
    contexts.flush()
    contexts.perform(.closeAll)
    contexts.perform(.undo)
    #expect(store.writes == 0)
}

@Test @MainActor func contextsPinChoicesReplacementAndReorder() throws {
    let contexts = ReadingContexts(bible: try contextBible(), store: InMemoryStudyTabsStore())
    #expect(contexts.pinChoices(for: cp(1)) == .pin)
    for chapter in 1...8 { contexts.pin(cp(chapter)) }
    let ids = contexts.state.tabs.map(\.id)
    contexts.perform(.select(ids[0]))
    #expect(contexts.pinChoices(for: cp(1)) == .goTo(ids[0], isActive: true))
    #expect(contexts.pinChoices(for: cp(2)) == .goTo(ids[1], isActive: false))
    guard case .replace(let choices) = contexts.pinChoices(for: cp(9)) else { Issue.record("Expected replacements"); return }
    #expect(choices.map(\.available) == [false, true, true, true, true, true, true, true])
    contexts.replace(ids[0], with: cp(9))
    #expect(contexts.state.tabs[0].place == cp(1))
    contexts.move(ids[0], by: 3)
    #expect(contexts.state.tabs.map(\.id) == [ids[1], ids[2], ids[3], ids[0], ids[4], ids[5], ids[6], ids[7]])
}

@Test @MainActor func contextsContinuousScrollPersistsLatestAnchorAtTwoSeconds() async throws {
    let bible = try contextBible()
    let wait = ContextWait()
    let store = InMemoryStudyTabsStore(StudyTabs(reading: cp(1)))
    let contexts = ReadingContexts(bible: bible, store: store, wait: { try await wait.wait($0) })
    contexts.arrived(at: try #require(contexts.target))
    for verse in 2...4 {
        contexts.reportScroll(topRow: [try #require(bible.verseReference(book: .john, chapter: 1, number: verse))], fraction: 0.2)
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
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore(StudyTabs(reading: cp(1, verse: 3))))
    #expect(contexts.target?.verse.number == 3)
    contexts.turnPage(to: .chapter(try #require(bible.chapterReference(book: .john, number: 2))))
    #expect(contexts.target == nil)
    // A page kept from earlier comes back scrolled; its place is wherever it shows.
    contexts.reportScroll(topRow: [try #require(bible.verseReference(book: .john, chapter: 2, number: 4))], fraction: 0.5)
    var expected = cp(2, verse: 4)
    expected.verseOffset = 0.5
    #expect(contexts.currentPlace == expected)
}

@Test @MainActor func contextsOpeningAVerseTheBibleLacksIsNotAnUnavailablePlace() throws {
    let bible = try contextBible()
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore())
    contexts.open(try #require(bible.chapterReference(book: .john, number: 2)), verse: 99)
    #expect(contexts.currentPlace == cp(2))
    contexts.arrived(at: try #require(contexts.target))
    contexts.reportScroll(topRow: [try #require(bible.verseReference(book: .john, chapter: 2, number: 3))], fraction: 0)
    #expect(contexts.currentPlace == cp(2, verse: 3))
}

@Test @MainActor func contextsClosingTheActiveTabWithNoReadingPlaceOpensGenesis() throws {
    let bible = try contextBible()
    var tabs = StudyTabs()
    tabs.pin(cp(2))
    tabs.select(tabs.tabs[0].id)
    let contexts = ReadingContexts(bible: bible, store: InMemoryStudyTabsStore(tabs))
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
    let store = CountingContextsStore(StudyTabs(reading: cp(1, verse: 2)))
    let contexts = ReadingContexts(bible: bible, store: store, wait: { try await wait.wait($0) })
    contexts.arrived(at: try #require(contexts.target))
    contexts.reportScroll(topRow: [try #require(bible.verseReference(book: .john, chapter: 1, number: 2))], fraction: 0)
    for _ in 0..<10 { await Task.yield() }
    wait.release(.milliseconds(500)); wait.release(.seconds(2))
    for _ in 0..<10 { await Task.yield() }
    #expect(store.writes == 0)
}

@Test @MainActor func contextsLayoutChangeSavesTheScrollItCommits() throws {
    let bible = try contextBible()
    let store = InMemoryStudyTabsStore(StudyTabs(reading: cp(1)))
    let contexts = ReadingContexts(bible: bible, store: store)
    contexts.arrived(at: try #require(contexts.target))
    contexts.reportScroll(topRow: [try #require(bible.verseReference(book: .john, chapter: 1, number: 4))], fraction: 0.6)
    contexts.layoutChanged()
    #expect(try store.load()?.reading == cp(1, verse: 4))
}
