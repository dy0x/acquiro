import BibleKit
import Foundation
import LibraryKit
import SettingsKit
import Testing
@testable import ReaderKit

private let assets: URL = {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("assets/data")
}()

private let deuterocanon = "1Esd 2Esd Tob Jdt AddEsth Wis Sir Bar SgThree Sus Bel PrMan 1Macc 2Macc"
    .split(separator: " ").map(String.init)
// The chapters of the 1933 edition, from its table of contents, with the Letter of Jeremiah
// as Baruch 6. 1 Esdras has five because the print gives chapters 6 to 9 only as references.
private let deuterocanonChapters = [5, 16, 14, 16, 6, 19, 51, 6, 1, 1, 1, 1, 16, 15]

@Test func theDeuterocanonSitsBetweenTheTestamentsInKJVOrder() async throws {
    let bible = try await Library.load(from: DirectoryBibleTexts(directory: assets)).chinese
    #expect(bible.books.count == 80)
    #expect(bible.books.map(\.metadata.group) == Array(repeating: .oldTestament, count: 39)
        + Array(repeating: .deuterocanon, count: 14) + Array(repeating: .newTestament, count: 27))
    let books = bible.books.filter { $0.metadata.group == .deuterocanon }
    #expect(books.map(\.id.rawValue) == deuterocanon)
    #expect(books.map(\.chapterCount) == deuterocanonChapters)
    #expect(books.allSatisfy { $0.chapterCount == $0.id.canonicalChapterCount })
    #expect(books.map(\.metadata.englishName) == ["1 Esdras", "2 Esdras", "Tobit", "Judith", "Rest of Esther",
        "Wisdom", "Sirach", "Baruch", "Song of the Three Children", "Susanna", "Bel and the Dragon",
        "Prayer of Manasses", "1 Maccabees", "2 Maccabees"])
    #expect(books.map(\.metadata.chineseName) == ["以斯拉续编上卷", "以斯拉续编下卷", "多比传", "犹滴传", "以斯帖补编",
        "所罗门智训", "便西拉智训", "巴录书", "三童歌", "苏撒拿传", "彼勒与大龙", "玛拿西祷言", "玛喀比传上卷", "玛喀比传下卷"])
}

@Test func deuterocanonVersesReadInSimplifiedChinese() async throws {
    let bible = try await Library.load(from: DirectoryBibleTexts(directory: assets)).chinese
    func text(_ book: BookID, _ chapter: Int, _ verse: Int) throws -> String {
        let reference = try #require(bible.verseReference(book: book, chapter: chapter, number: verse))
        return try #require(bible.verse(reference)).text
    }
    // Checked against the archive.org scan of the 1933 print.
    #expect(try text(.tob, 1, 1) == "这书是多比的自述。他是多比尔的儿子、多比尔是哈楠业的儿子、哈楠业是爱图尔的儿子、爱图尔是加百尔的儿子、加百尔是亚薛的后裔、属于拿弗他利支派。")
    #expect(try text(.sus, 1, 1) == "有位名叫约亚金的、住在巴比伦、")
    #expect(try text(.bar, 6, 1) == "这是耶利米遵照上帝的吩咐、致被巴比伦王掳到巴比伦去的人的一封信的抄本。")
    // The print gives Sirach 24:5-8 as one verse.
    #expect(bible.verseReference(book: .sir, chapter: 24, number: 6) == nil)
    #expect(bible.verseReference(book: .sir, chapter: 24, number: 9) != nil)
}

@Test func chapterNavigationCrossesIntoAndOutOfTheDeuterocanon() async throws {
    let library = try await Library.load(from: DirectoryBibleTexts(directory: assets))
    let bible = library.chinese
    let malachi4 = try #require(bible.chapterReference(book: .mal, number: 4))
    let esdras1 = try #require(bible.chapterReference(book: .book1Esd, number: 1))
    let maccabees15 = try #require(bible.chapterReference(book: .book2Macc, number: 15))
    let matthew1 = try #require(bible.chapterReference(book: .matt, number: 1))
    #expect(bible.nextChapter(after: malachi4) == esdras1)
    #expect(bible.previousChapter(before: esdras1) == malachi4)
    #expect(bible.nextChapter(after: maccabees15) == matthew1)
    #expect(bible.previousChapter(before: matthew1) == maccabees15)
    #expect(library.sequence.page(after: .chapter(malachi4)) == .title(.book1Esd))
    #expect(library.sequence.page(after: .chapter(maccabees15)) == .title(.matt))
}

@MainActor @Test func deuterocanonVersesSaveShareAndPinLikeAnyOther() async throws {
    let bible = try await Library.load(from: DirectoryBibleTexts(directory: assets)).chinese
    let reference = try #require(bible.verseReference(book: .tob, chapter: 1, number: 1))
    let verse = ReaderVerse(try #require(bible.verse(reference)))
    let (saved, change) = try #require(ReferenceCollection.emptySavedVerses.togglingSaved(verse, bible: bible))
    #expect(change == .saved)
    let suite = "DeuterocanonTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    try UserDefaultsReferenceStore(key: "library.savedVerses.v1", defaults: defaults).save(saved)
    let stored = try #require(try UserDefaultsReferenceStore(key: "library.savedVerses.v1", defaults: defaults).load())
    let reloaded = ReferenceCollection(source: stored.source, kind: .savedVerses, bible: bible)
    #expect(reloaded.records.map(\.reason) == [nil])
    #expect(reloaded.savedVerseRows.map(\.title) == ["多比传 1:1"])
    #expect(verse.clipboardText.hasPrefix("多比传 1:1\n这书是多比的自述。"))
    let place = ReaderPlace(.chapter(try #require(bible.chapterReference(book: .sir, number: 3))))
    #expect(place.chipBook == "便")
    #expect(place.englishTitle == "Sirach 3")
}

@MainActor @Test func aStudyTabInTheDeuterocanonSurvivesARelaunch() async throws {
    let bible = try await Library.load(from: DirectoryBibleTexts(directory: assets)).chinese
    let suite = "DeuterocanonTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let place = ReaderPlace(bookAbbr: "Sir", chapter: 3, verse: 4)
    let contexts = ReadingContexts(bible: bible, store: UserDefaultsStudyTabsStore(key: "library.studyTabs.v2", defaults: defaults))
    guard case .pin = contexts.pinChoices(for: place) else { Issue.record("Sirach 3:4 cannot be pinned"); return }
    contexts.perform(.pin(place))
    let relaunched = ReadingContexts(bible: bible, store: UserDefaultsStudyTabsStore(key: "library.studyTabs.v2", defaults: defaults))
    let tab = try #require(relaunched.state.tabs.first)
    #expect(tab.place == place)
    relaunched.perform(.select(tab.id))
    #expect(relaunched.currentPlace == place)
}
