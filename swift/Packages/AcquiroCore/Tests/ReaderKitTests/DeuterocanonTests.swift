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

@Test func aHiddenDeuterocanonIsSkippedWhenPagingExceptTheBookBeingRead() async throws {
    let library = try await Library.load(from: DirectoryBibleTexts(directory: assets))
    let bible = library.chinese
    let malachi4 = ReaderPage.chapter(try #require(bible.chapterReference(book: .mal, number: 4)))
    let tobit14 = ReaderPage.chapter(try #require(bible.chapterReference(book: .tob, number: 14)))
    #expect(library.sequence.showing(deuterocanon: true, keeping: .mal).page(after: malachi4) == .title(.book1Esd))

    let hidden = library.sequence.showing(deuterocanon: false, keeping: .mal)
    #expect(hidden.page(after: malachi4) == .title(.matt))
    #expect(hidden.page(before: .title(.matt)) == malachi4)
    #expect(!hidden.pages.contains { $0.book.isDeuterocanon })

    let inTobit = library.sequence.showing(deuterocanon: false, keeping: .tob)
    #expect(inTobit.page(after: malachi4) == .title(.tob))
    #expect(inTobit.page(after: tobit14) == .title(.matt))
    #expect(inTobit.pages.filter { $0.book.isDeuterocanon }.allSatisfy { $0.book == .tob })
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

// MARK: - The KJV Apocrypha (issues 178 and 179)

private let texts = DirectoryBibleTexts(directory: assets)

private func chapter(_ bible: Bible, _ book: BookID, _ number: Int) throws -> Chapter {
    try #require(bible.chapterReference(book: book, number: number).flatMap(bible.chapter))
}

private func deuterocanonChapters(_ bible: Bible) -> [Chapter] {
    bible.books.filter { $0.metadata.group == .deuterocanon }.flatMap(\.chapters)
}

/// "16:2 16:3" for a line's KJV verses.
private func numbers(_ line: EnglishLine?) -> String {
    line?.verses.map { "\($0.reference.chapter.number):\($0.reference.number)" }.joined(separator: " ") ?? "-"
}

private struct Texts: Sendable {
    let chinese: Bible, kjv: Bible, bsb: Bible
    static func load() async throws -> Texts {
        try await Texts(chinese: Library.load(from: texts).chinese, kjv: Library.loadEnglish(.kjv, from: texts),
                        bsb: Library.loadEnglish(.bsb, from: texts))
    }
}

@Test func theKJVGainsTheDeuterocanonFromItsOwnFile() async throws {
    let kjv = try await Library.loadEnglish(.kjv, from: texts)
    #expect(kjv.version == .kjv)
    #expect(kjv.books.filter { $0.metadata.group == .deuterocanon }.map(\.id.rawValue) == deuterocanon)
    #expect(try chapter(kjv, .tob, 1).verses.first?.text.hasPrefix("The book of the words of Tobit") == true)
    #expect(try chapter(kjv, .bar, 6).verses.count == 73)
    // The Rest of Esther keeps the KJV's numbers, 10:4 to 16:24; chapters 1 to 9 are empty.
    #expect(kjv.book(.addEsth)?.chapterCount == 16)
    #expect(try chapter(kjv, .addEsth, 9).verses.isEmpty)
    #expect(try chapter(kjv, .addEsth, 10).verses.first?.reference.number == 4)
    #expect(kjv.verseReference(VerseLocation(.addEsth, 16, 24)) != nil)
    // kjv.txt is read as before.
    #expect(kjv.books.filter { $0.metadata.group != .deuterocanon }.count == 66)
    #expect(try chapter(kjv, .gen, 1).verses.first?.text == "In the beginning God created the heaven and the earth.")
    #expect(try chapter(kjv, .esth, 10).verses.count == 3)
}

@Test func everyChineseVerseOfADivergentChapterIsMappedOrMarkedUnavailable() async throws {
    let t = try await Texts.load()
    var mapped = 0, unavailable = 0
    for zh in deuterocanonChapters(t.chinese) {
        let book = zh.reference.book, number = zh.reference.number
        let kjvNumbers = Set(t.kjv.chapter(zh.reference)?.verses.map(\.reference.number) ?? [])
        let zhNumbers = Set(zh.verses.map(\.reference.number))
        // Every chapter numbered differently has a map.
        if zhNumbers != kjvNumbers {
            #expect(EnglishBibles.divergentChapters.contains { $0.book == book && $0.chapter == number }, "\(book.rawValue) \(number)")
        }
        for verse in zh.verses {
            let name = "\(book.rawValue) \(number):\(verse.reference.number)"
            switch EnglishBibles.counterpart(for: VerseLocation(verse.reference)) {
            case .sameNumber:
                #expect(kjvNumbers.contains(verse.reference.number), "\(name) pairs by number, but the KJV lacks it")
            case .kjv(let spans) where spans.isEmpty:
                unavailable += 1
            case .kjv(let spans):
                mapped += 1
                for span in spans {
                    #expect(t.kjv.verseReference(span.from) != nil && t.kjv.verseReference(span.to) != nil, "\(name)")
                }
            }
        }
    }
    for divergent in EnglishBibles.divergentChapters {
        let zh = try chapter(t.chinese, divergent.book, divergent.chapter)
        let named = Set(divergent.map.keys).subtracting(zh.verses.map(\.reference.number))
        #expect(named.isEmpty, "\(divergent.book.rawValue) \(divergent.chapter) maps verses the Chinese lacks: \(named)")
    }
    #expect(EnglishBibles.divergentChapters.count == 50)
    #expect(EnglishBibles.divergentChapters.allSatisfy { $0.book.isDeuterocanon })
    // The maps' size, so a change to them is deliberate (tool/deuterocanon_versification.py --maps).
    #expect(mapped + unavailable == 367)
    #expect(unavailable == 128)
    // With the KJV chosen, every Chinese verse the maps do not mark unavailable has English.
    let english = EnglishBibles(chosen: t.kjv)
    let missing = deuterocanonChapters(t.chinese).flatMap { english.pairs(for: $0) }.filter { $0.line == nil }
    #expect(missing.count == unavailable)
}

@Test func anAlignedChapterShowsTheKJVByNumber() async throws {
    let t = try await Texts.load()
    let rows = EnglishBibles(chosen: t.kjv).pairs(for: try chapter(t.chinese, .tob, 1))
    #expect(rows.count == 22)
    #expect(rows.allSatisfy { $0.line?.version == .kjv && $0.line?.isFallback == false && $0.line?.isRenumbered == false })
    #expect(rows.allSatisfy { $0.line?.verses.map(\.reference) == [$0.verse.reference] })
    #expect(rows[0].line?.text.hasPrefix("The book of the words of Tobit") == true)
    #expect(rows[21].verse.text.contains("尼尼微") && rows[21].line?.text.contains("Nineve") == true)
}

@Test func firstEsdrasOneFollowsChroniclesAndLeavesTheKingsParallelUnavailable() async throws {
    let t = try await Texts.load()
    let rows = EnglishBibles(chosen: t.kjv).pairs(for: try chapter(t.chinese, .book1Esd, 1))
    #expect(rows.count == 107)
    func at(_ verse: Int) -> EnglishLine? { rows[verse - 1].line }
    #expect(numbers(at(1)) == "1:1" && at(1)?.isRenumbered == false)
    // 2 Chronicles 35:3, the ark no longer carried, is KJV 1:3-4.
    #expect(numbers(at(3)) == "1:3 1:4")
    #expect(at(3)?.text.hasPrefix("1:3 And he spake unto the Levites") == true)
    // 35:11, the Levites killing the passover, has no verse in 1 Esdras.
    #expect(at(11) == nil)
    // Josiah's death at Megiddo: 35:20-24 are KJV 1:25-32.
    #expect(numbers(at(20)) == "1:25")
    #expect(numbers(at(22)) == "1:28 1:29")
    // Cyrus's decree, 2 Chronicles 36:22-23, is KJV 2:1-5.
    #expect(numbers(at(49)) == "2:1 2:2")
    #expect(numbers(at(50)) == "2:3 2:4 2:5")
    // 2 Kings 23-24 repeats the story; only 23:25-27 has a KJV verse, 1:23-24.
    #expect((51...74).allSatisfy { at($0) == nil })
    #expect(numbers(at(75)) == "1:23")
    #expect((78...107).allSatisfy { at($0) == nil })
    #expect(rows.filter { $0.line != nil }.count == 52)
}

@Test func judithsShiftedSongPairsWithTheKJVVersesThatHoldIt() async throws {
    let t = try await Texts.load()
    let english = EnglishBibles(chosen: t.kjv)
    // Judith 15:14, the start of the song, is KJV 16:1, across the chapter.
    let fifteen = english.pairs(for: try chapter(t.chinese, .jdt, 15))
    #expect(numbers(fifteen[13].line) == "16:1")
    #expect(fifteen[13].line?.text == "16:1 Then Judith began to sing this thanksgiving in all Israel, and all the people sang after her this song of praise.")
    #expect(numbers(fifteen[12].line) == "15:13" && fifteen[12].line?.isRenumbered == false)
    let sixteen = english.pairs(for: try chapter(t.chinese, .jdt, 16))
    #expect(sixteen[0].verse.text.contains("击鼓") && sixteen[0].line?.text.contains("timbrels") == true)
    #expect((1...6).map { numbers(sixteen[$0 - 1].line) } == ["16:2", "16:3", "16:4", "16:5", "16:6", "16:7"])
    #expect(numbers(sixteen[6].line) == "16:8" && numbers(sixteen[7].line) == "16:8")
    #expect(numbers(sixteen[8].line) == "16:9" && sixteen[8].line?.isRenumbered == false)
}

@Test func aRangeCanCrossAChapter() async throws {
    let t = try await Texts.load()
    let line = EnglishBibles(chosen: t.kjv).line(for: VerseLocation(.sir, 42, 1))
    #expect(numbers(line) == "41:23 41:24 42:1")
    #expect(line?.text.hasPrefix("41:23 Or of iterating and speaking again") == true)
    #expect(line?.text.contains(" 42:1 Of these things be not thou ashamed") == true)
}

@Test func theRestOfEstherMapsToTheKJVsOwnNumbers() async throws {
    let t = try await Texts.load()
    let english = EnglishBibles(chosen: t.kjv)
    #expect(numbers(english.line(for: VerseLocation(.addEsth, 1, 1))) == "11:2")
    #expect(numbers(english.line(for: VerseLocation(.addEsth, 3, 12))) == "14:1")
    #expect(numbers(english.line(for: VerseLocation(.addEsth, 6, 11))) == "11:1")
    #expect(english.line(for: VerseLocation(.addEsth, 6, 1))?.text == "10:4 Then Mardocheus said, God hath done these things.")
}

@Test func aVerseWithNoKJVCounterpartIsUnavailableWhicheverVersionIsChosen() async throws {
    let t = try await Texts.load()
    for english in [EnglishBibles(chosen: t.kjv), EnglishBibles(chosen: t.bsb, fallback: t.kjv)] {
        // 2 Esdras 7:36-105, the missing fragment; 1 Esdras 2:1, the print's note.
        #expect(english.line(for: VerseLocation(.book2Esd, 7, 36)) == nil)
        #expect(english.line(for: VerseLocation(.book2Esd, 7, 105)) == nil)
        #expect(english.line(for: VerseLocation(.book1Esd, 2, 1)) == nil)
        #expect(numbers(english.line(for: VerseLocation(.book2Esd, 7, 106))) == "7:36")
    }
}

@Test func withTheBSBChosenTheKJVFillsInTheDeuterocanonTaggedKJV() async throws {
    let t = try await Texts.load()
    let english = EnglishBibles(chosen: t.bsb, fallback: t.kjv)
    let rows = english.pairs(for: try chapter(t.chinese, .tob, 1))
    let first = try #require(rows.first?.line)
    #expect(first.isFallback && first.version == .kjv && first.tag == "KJV")
    #expect(first.text.hasPrefix("The book of the words of Tobit"))
    #expect(rows.allSatisfy { $0.line?.isFallback == true && $0.line?.version == .kjv })
    // A mapped verse fills in from the KJV too.
    let mapped = try #require(english.line(for: VerseLocation(.jdt, 15, 14)))
    #expect(mapped.isFallback && mapped.tag == "KJV" && numbers(mapped) == "16:1")
    // Under every verse and on a tapped-open verse alike, the line names the KJV.
    for line in [first, mapped] {
        #expect(EnglishVersion.bsb.tag(for: line, underEveryVerse: true) == "KJV")
        #expect(EnglishVersion.bsb.tag(for: line, underEveryVerse: false) == "KJV")
        #expect(EnglishVersion.bsb.lineText(line, underEveryVerse: false) == line.text)
    }
}
