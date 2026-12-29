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

// MARK: - The KJV Apocrypha (issue 178)

private let texts = DirectoryBibleTexts(directory: assets)

private func chapter(_ bible: Bible, _ book: BookID, _ number: Int) throws -> Chapter {
    try #require(bible.chapterReference(book: book, number: number).flatMap(bible.chapter))
}

private func deuterocanonChapters(_ bible: Bible) -> [Chapter] {
    bible.books.filter { $0.metadata.group == .deuterocanon }.flatMap(\.chapters)
}

@Test func theKJVGainsTheDeuterocanonFromItsOwnFile() async throws {
    let kjv = try await Library.loadEnglish(.kjv, from: texts)
    #expect(kjv.version == .kjv)
    // The Rest of Esther is held back: the KJV numbers it 10:4 to 16:24, and a Bible's chapters
    // start at 1. Every one of its Chinese chapters is divergent anyway.
    #expect(kjv.books.filter { $0.metadata.group == .deuterocanon }.map(\.id.rawValue)
        == deuterocanon.filter { $0 != "AddEsth" })
    #expect(try chapter(kjv, .tob, 1).verses.first?.text.hasPrefix("The book of the words of Tobit") == true)
    #expect(try chapter(kjv, .bar, 6).verses.count == 73)
    // kjv.txt is read as before.
    #expect(kjv.books.filter { $0.metadata.group != .deuterocanon }.count == 66)
    #expect(try chapter(kjv, .gen, 1).verses.first?.text == "In the beginning God created the heaven and the earth.")
    #expect(try chapter(kjv, .mal, 4).verses.count == 6)
}

@Test func everyChapterWhoseVerseNumbersDifferIsNeverPairedByNumber() async throws {
    let chinese = try await Library.load(from: texts).chinese
    let kjv = try await Library.loadEnglish(.kjv, from: texts)
    var sameNumbersButDivergent: [String] = []
    for zh in deuterocanonChapters(chinese) {
        let en = kjv.chapter(zh.reference)
        let same = Set(zh.verses.map(\.reference.number)) == Set(en?.verses.map(\.reference.number) ?? [])
        let name = "\(zh.reference.book.rawValue) \(zh.reference.number)"
        if !same { #expect(EnglishBibles.isDivergent(zh.reference), "\(name) is numbered differently") }
        if same, EnglishBibles.isDivergent(zh.reference) { sameNumbersButDivergent.append(name) }
    }
    // Numbered alike, but the text runs a verse off or is divided differently; found by reading
    // both texts (docs/data-sources/deuterocanon-versification.md).
    #expect(sameNumbersButDivergent == ["Jdt 16", "Sir 21", "Sir 42", "Bel 1", "PrMan 1", "1Macc 13"])
    #expect(EnglishBibles.divergentChapters.count == 50)
    #expect(EnglishBibles.divergentChapters.allSatisfy { $0.book.metadata.group == .deuterocanon })
}

@Test func anAlignedChapterShowsTheKJV() async throws {
    let chinese = try await Library.load(from: texts).chinese
    let kjv = try await Library.loadEnglish(.kjv, from: texts)
    let rows = EnglishBibles(chosen: kjv).pairs(for: try chapter(chinese, .tob, 1))
    #expect(rows.count == 22)
    #expect(rows.allSatisfy { $0.line?.version == .kjv && $0.line?.isFallback == false })
    #expect(rows.allSatisfy { $0.line?.verse.reference == $0.verse.reference })
    // 多比 and Tobit, 尼尼微 and Nineve.
    #expect(rows[0].line?.verse.text.hasPrefix("The book of the words of Tobit") == true)
    #expect(rows[21].verse.text.contains("尼尼微") && rows[21].line?.verse.text.contains("Nineve") == true)
    // Every chapter not on the list pairs every verse.
    for zh in deuterocanonChapters(chinese) where !EnglishBibles.isDivergent(zh.reference) {
        #expect(EnglishBibles(chosen: kjv).pairs(for: zh).allSatisfy { $0.line != nil },
                "\(zh.reference.book.rawValue) \(zh.reference.number)")
    }
}

@Test func aDivergentChapterShowsNoEnglishWhicheverVersionIsChosen() async throws {
    let chinese = try await Library.load(from: texts).chinese
    let kjv = try await Library.loadEnglish(.kjv, from: texts)
    let bsb = try await Library.loadEnglish(.bsb, from: texts)
    for english in [EnglishBibles(chosen: kjv), EnglishBibles(chosen: bsb, fallback: kjv)] {
        for (book, number) in [(BookID.book1Esd, 1), (.jdt, 16), (.sir, 21), (.addEsth, 1), (.prMan, 1)] {
            let zh = try chapter(chinese, book, number)
            #expect(EnglishBibles.isDivergent(zh.reference))
            let rows = english.pairs(for: zh)
            #expect(rows.count == zh.verses.count)
            #expect(rows.allSatisfy { $0.line == nil }, "\(book.rawValue) \(number) under \(english.chosen.version.rawValue)")
        }
    }
    // 1 Esdras 1:1 has a KJV verse 1, about the same Passover, yet the chapter is not paired.
    #expect(kjv.chapter(try chapter(chinese, .book1Esd, 1).reference)?.verses.count == 58)
}

@Test func withTheBSBChosenTheKJVFillsInTheDeuterocanonTaggedKJV() async throws {
    let chinese = try await Library.load(from: texts).chinese
    let kjv = try await Library.loadEnglish(.kjv, from: texts)
    let bsb = try await Library.loadEnglish(.bsb, from: texts)
    let rows = EnglishBibles(chosen: bsb, fallback: kjv).pairs(for: try chapter(chinese, .tob, 1))
    let first = try #require(rows.first?.line)
    #expect(first.isFallback && first.version == .kjv && first.tag == "KJV")
    #expect(first.verse.text.hasPrefix("The book of the words of Tobit"))
    #expect(rows.allSatisfy { $0.line?.isFallback == true && $0.line?.version == .kjv })
    // Under every verse and on a tapped-open verse alike, the line names the KJV.
    #expect(EnglishVersion.bsb.tag(for: first, underEveryVerse: true) == "KJV")
    #expect(EnglishVersion.bsb.tag(for: first, underEveryVerse: false) == "KJV")
}
