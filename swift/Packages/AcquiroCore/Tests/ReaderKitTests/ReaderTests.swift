import BibleKit
import Foundation
import LibraryKit
import SearchKit
import SettingsKit
import Testing
@testable import ReaderKit

private let assets: URL = {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("assets/data")
}()

private let library = Library(chinese: try! Bible(contentsOf: assets.appendingPathComponent("CUVS.txt"), version: .cuv, parser: CUVParser()))

/// The bundled texts without the BSB, so choosing it fails to load.
private let textsWithoutBSB: DirectoryBibleTexts = {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ReaderKitTests-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    for name in ["CUVS", "kjv", "kjv-apocrypha"] {
        try! FileManager.default.createSymbolicLink(at: directory.appendingPathComponent("\(name).txt"),
                                                    withDestinationURL: assets.appendingPathComponent("\(name).txt"))
    }
    return DirectoryBibleTexts(directory: directory)
}()

@MainActor private final class Harness {
    let preferences: Preferences
    let search = SearchSession(history: InMemorySearchHistoryStore())
    var pageChanges = 0
    private(set) var reader: Reader!

    init(texts: any BibleTexts = DirectoryBibleTexts(directory: assets), choices: PreferenceChoices = PreferenceChoices(),
         library: Library = library) {
        preferences = Preferences(storage: InMemoryPreferencesStorage(choices))
        reader = Reader(library: library, texts: texts, preferences: preferences, search: search,
                                studyTabs: InMemoryStudyTabsStore(), didChangePage: { [weak self] in self?.pageChanges += 1 })
    }

    func verse(_ book: BookID, _ chapter: Int, _ number: Int) throws -> VerseReference {
        try #require(library.chinese.verseReference(book: book, chapter: chapter, number: number))
    }

    func chapter(_ book: BookID, _ number: Int) throws -> Chapter {
        let reference = try #require(library.chinese.chapterReference(book: book, number: number))
        return try #require(library.chinese.chapter(reference))
    }
}

@MainActor private func eventually(_ condition: () -> Bool) async {
    for _ in 0..<3000 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
}

@MainActor @Suite struct ReaderTests {
    @Test func aSearchResultIsHighlightedUntilTheReaderMovesOnOrCloses() throws {
        let harness = Harness()
        let reader = harness.reader!
        let john316 = try harness.verse(.john, 3, 16)
        #expect(reader.open(.searchResult(john316, query: "神")))
        #expect(reader.searchScope == SearchMatchScope(query: "神", verse: john316))
        #expect(reader.contexts.currentPlace?.verse == 16)

        let page = try #require(reader.contexts.page)
        let next = try #require(library.sequence.page(after: page))
        reader.contexts.turnPage(to: next)
        #expect(reader.searchScope != nil)

        reader.open(.chapter(try #require(library.chinese.chapterReference(book: .gen, number: 1)), verse: 1))
        #expect(reader.searchScope == nil)

        reader.open(.searchResult(john316, query: "神"))
        reader.leftReader()
        #expect(reader.searchScope == nil)
    }

    @Test func aMatchOnlyInTheEnglishOpensInTheVerseLayout() throws {
        let harness = Harness()
        let reader = harness.reader!
        let john3 = try harness.chapter(.john, 3)
        reader.open(.searchResult(try harness.verse(.john, 3, 16), query: "God"))
        #expect(reader.layout(for: john3, preferred: .paragraph) == .verse)
        #expect(reader.layout(for: try harness.chapter(.john, 4), preferred: .paragraph) == .paragraph)
        reader.open(.searchResult(try harness.verse(.john, 3, 16), query: "神"))
        #expect(reader.layout(for: john3, preferred: .paragraph) == .paragraph)
        #expect(reader.layout(for: john3, preferred: .verse) == .verse)
    }

    @Test func goToOpensReadingAtTheVerseOrChapterTopAndRecordsTheQuery() async throws {
        let harness = Harness()
        let reader = harness.reader!
        await harness.search.prepare { SearchIndex(reading: library.chinese) }
        harness.search.search("Jn 3:16")
        await eventually { harness.search.results?.query == "Jn 3:16" }
        let target = try #require(harness.search.results?.goTo)
        harness.search.clearHistory()

        #expect(reader.open(.passage(target)))
        #expect(harness.search.history == ["Jn 3:16"])
        #expect(reader.contexts.page == .chapter(target.chapter))
        #expect(reader.contexts.currentPlace?.verse == 16)
        #expect(reader.searchScope == nil)

        let genesis2 = try harness.chapter(.gen, 2).reference
        reader.open(.passage(.chapter(genesis2)))
        #expect(reader.contexts.page == .chapter(genesis2))
        #expect(reader.contexts.currentPlace?.verse == 1)
        #expect(reader.contexts.currentPlace?.verseOffset == 0)
    }

    @Test func aSavedVerseTheBibleLacksDoesNotOpen() {
        let reader = Harness().reader!
        #expect(!reader.open(.savedVerse(SavedVerseRow.Location(book: .john, chapter: 99, verse: 1))))
        #expect(reader.contexts.page == nil)
        #expect(reader.open(.savedVerse(SavedVerseRow.Location(book: .john, chapter: 3, verse: 16))))
        #expect(reader.contexts.currentPlace?.verse == 16)
    }

    @Test func theToolbarHidesScrollingDownAndShowsAgainUpAtTheTopOrOnANewPage() throws {
        let harness = Harness()
        let reader = harness.reader!
        reader.open(.chapter(try #require(library.chinese.chapterReference(book: .john, number: 1)), verse: 1))
        #expect(harness.pageChanges == 1)
        reader.scrolled(by: 4, offset: 200)
        #expect(reader.toolbarVisible)
        reader.scrolled(by: 12, offset: 212)
        #expect(!reader.toolbarVisible)
        reader.scrolled(by: -3, offset: 209)
        #expect(!reader.toolbarVisible)
        reader.scrolled(by: -8, offset: 201)
        #expect(reader.toolbarVisible)
        reader.scrolled(by: 30, offset: 231)
        reader.scrolled(by: 2, offset: 0)
        #expect(reader.toolbarVisible)

        reader.scrolled(by: 30, offset: 231)
        reader.open(.chapter(try #require(library.chinese.chapterReference(book: .john, number: 1)), verse: 5))
        #expect(!reader.toolbarVisible && harness.pageChanges == 1)
        reader.open(.chapter(try #require(library.chinese.chapterReference(book: .john, number: 2)), verse: 1))
        #expect(reader.toolbarVisible && harness.pageChanges == 2)
    }

    @Test func theKJVLoadsByDefaultAndTheBSBBringsTheKJVToFillIn() async throws {
        let harness = Harness()
        let reader = harness.reader!
        await eventually { reader.english != nil }
        #expect(reader.englishVersion == .kjv && reader.english?.version == .kjv && reader.englishFallback == nil)
        await eventually { harness.search.isReady }
        #expect(harness.search.isReady)

        reader.chooseEnglish(.bsb)
        #expect(reader.englishVersion == .bsb && harness.preferences.choices.readerEnglish == .bsb)
        await eventually { reader.english?.version == .bsb }
        #expect(reader.englishFallback?.version == .kjv)
    }

    @Test func withTheBSBChosenSearchFindsTheKJVDeuterocanon() async throws {
        let texts = DirectoryBibleTexts(directory: assets)
        var choices = PreferenceChoices()
        choices.chooseEnglish(.bsb)
        let harness = Harness(texts: texts, choices: choices, library: try await Library.load(from: texts))
        await eventually { harness.reader.englishFallback != nil && harness.search.isReady }
        harness.search.search("The book of the words of Tobit")
        await eventually { harness.search.results?.query == "The book of the words of Tobit" }
        let hit = try #require(harness.search.results?.results.first)
        #expect(hit.reference.chapter.book == .tob && hit.english?.version == .kjv)
    }

    @Test func aVersionThatFailsToLoadLeavesTheOneShowingAndCanBeTriedAgain() async throws {
        let harness = Harness(texts: textsWithoutBSB)
        let reader = harness.reader!
        await eventually { reader.english != nil }
        reader.chooseEnglish(.bsb)
        #expect(reader.englishVersion == .bsb)
        await eventually { reader.englishVersion == .kjv }
        #expect(reader.englishVersion == .kjv && reader.english?.version == .kjv)
        #expect(harness.preferences.choices.readerEnglish == .bsb)

        reader.chooseEnglish(.bsb)
        #expect(reader.englishVersion == .bsb)
    }

    @Test func anEnglishChoiceStoredElsewhereIsShownWithoutAReload() async throws {
        let harness = Harness()
        let reader = harness.reader!
        await eventually { reader.english != nil }
        var imported = PreferenceChoices()
        imported.englishVersions = [.bsb]
        try harness.preferences.fillNeverChosen(from: imported)
        await eventually { reader.english?.version == .bsb }
        #expect(reader.englishVersion == .bsb && reader.english?.version == .bsb)
    }

    @Test func aStoredChoiceIsTheEnglishAtLaunch() async {
        var choices = PreferenceChoices()
        choices.englishVersions = [.bsb]
        let reader = Harness(choices: choices).reader!
        #expect(reader.englishVersion == .bsb)
        await eventually { reader.english != nil }
        #expect(reader.english?.version == .bsb)
    }

    @Test func turningTheDeuterocanonOffTakesItOutOfSearchButItsVersesStillOpen() async throws {
        let texts = DirectoryBibleTexts(directory: assets)
        let library = try await Library.load(from: texts)
        let harness = Harness(texts: texts, library: library)
        let reader = harness.reader!
        await eventually { harness.search.isReady }
        let query = "这书是多比的自述"
        harness.search.search(query)
        await eventually { harness.search.results?.results.isEmpty == false }
        #expect(harness.search.results?.results.first?.reference.chapter.book == .tob)

        try harness.preferences.update { $0.reader.showDeuterocanon = false }
        await eventually { harness.search.results?.results.isEmpty == true }
        #expect(harness.search.results?.query == query && harness.search.results?.results.isEmpty == true)

        #expect(reader.open(.savedVerse(SavedVerseRow.Location(book: .tob, chapter: 1, verse: 1))))
        #expect(reader.contexts.page == .chapter(try #require(library.chinese.chapterReference(book: .tob, number: 1))))
        let sirach3 = try #require(library.chinese.chapterReference(book: .sir, number: 3))
        reader.open(.chapter(sirach3, verse: 4))
        #expect(reader.contexts.currentPlace?.verse == 4 && reader.contexts.page == .chapter(sirach3))
    }

    @Test func aStudyTabInTheDeuterocanonStillOpensWhenItIsHidden() async throws {
        let texts = DirectoryBibleTexts(directory: assets)
        let harness = Harness(texts: texts, library: try await Library.load(from: texts))
        let contexts = harness.reader!.contexts
        let place = ReaderPlace(bookAbbr: "Sir", chapter: 3, verse: 4)
        guard case .pin = contexts.pinChoices(for: place) else { Issue.record("Sirach 3:4 cannot be pinned"); return }
        contexts.perform(.pin(place))
        let tab = try #require(contexts.state.tabs.first { $0.place == place })
        contexts.perform(.select(nil))

        try harness.preferences.update { $0.reader.showDeuterocanon = false }
        contexts.perform(.select(tab.id))
        #expect(contexts.currentPlace == place)
    }

    @Test func aDeuterocanonTurnedOffBeforeLaunchIsLeftOutOfTheFirstIndex() async throws {
        let texts = DirectoryBibleTexts(directory: assets)
        var choices = PreferenceChoices()
        choices.showDeuterocanon = false
        let harness = Harness(texts: texts, choices: choices, library: try await Library.load(from: texts))
        await eventually { harness.search.isReady }
        harness.search.search("Tobit 1")
        await eventually { harness.search.results?.query == "Tobit 1" }
        #expect(harness.search.results?.goTo == nil)
    }
}
