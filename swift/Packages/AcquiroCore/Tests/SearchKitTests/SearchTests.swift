import Foundation
import Testing
import BibleKit
@testable import SearchKit

private var assets: URL {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("assets/data")
}

private func bundled(_ file: String, _ version: BibleVersion, _ parser: some BibleParser) throws -> Bible {
    try Bible(contentsOf: assets.appendingPathComponent(file), version: version, parser: parser)
}

let bundledIndex: SearchIndex = {
    let cuv = try! bundled("CUVS.txt", .cuv, CUVParser())
    let bsb = try! bundled("bsb.txt", .bsb, BSBParser())
    return SearchIndex(reading: cuv, english: EnglishBibles(chosen: bsb))
}()

/// The CUV with the 1933 edition's Deuterocanon, as the app's reading Bible.
let bundledChineseWithDeuterocanon: Bible = {
    var cuv = try! Data(contentsOf: assets.appendingPathComponent("CUVS.txt"))
    cuv.append(0x0A)
    cuv.append(try! Data(contentsOf: assets.appendingPathComponent("c1933s.txt")))
    return try! Bible(data: cuv, version: .cuv, parser: CUVParser())
}()

let bundledKJVIndex: SearchIndex = {
    let cuv = try! bundled("CUVS.txt", .cuv, CUVParser())
    let kjv = try! bundled("kjv.txt", .kjv, KJVParser())
    return SearchIndex(reading: cuv, english: EnglishBibles(chosen: kjv))
}()

@Test func theEnglishSideSearchesTheVersionTheIndexWasBuiltWith() {
    let kjv = Search.run("only begotten Son", in: bundledKJVIndex)
    let john316 = kjv.results.first { label($0.reference) == "John.3:16" }
    #expect(john316?.english?.version == .kjv)
    #expect(john316?.english?.text.hasPrefix("For God so loved the world, that he gave his only begotten Son") == true)
    #expect(kjv.results.allSatisfy { $0.reading == nil })
    #expect(Search.run("only begotten Son", in: bundledIndex).isEmpty)
}

private func label(_ reference: VerseReference) -> String {
    "\(reference.chapter.book.rawValue).\(reference.chapter.number):\(reference.number)"
}

struct Truth: Decodable {
    struct Group: Decodable { let ref: String; let zh: [[Int]]?; let en: [[Int]]? }
    let query: String
    let targetCount: Int
    let englishCount: Int
    let groups: [Group]
}

private let truth: [Truth] = {
    let url = Bundle.module.url(forResource: "flutter-search-truth", withExtension: "json", subdirectory: "Fixtures")!
    return try! JSONDecoder().decode([Truth].self, from: Data(contentsOf: url))
}()

@Test(arguments: truth)
func matchesTheFlutterSearch(expected: Truth) {
    let results = Search.run(expected.query, in: bundledIndex)
    #expect(results.readingMatchCount == expected.targetCount)
    #expect(results.englishMatchCount == expected.englishCount)
    #expect(results.results.map { label($0.reference) } == expected.groups.map(\.ref))
    for (got, want) in zip(results.results, expected.groups) {
        #expect(got.reading?.ranges.map { [$0.lowerBound, $0.upperBound] } == want.zh, "\(want.ref) reading ranges for \(expected.query)")
        #expect(got.english?.ranges.map { [$0.lowerBound, $0.upperBound] } == want.en, "\(want.ref) English ranges for \(expected.query)")
    }
}

extension Truth: CustomTestStringConvertible {
    var testDescription: String { "“\(query)”" }
}

private func tinyBible(_ version: BibleVersion, _ texts: [BookID: [String]] = [:]) throws -> Bible {
    struct Parser: BibleParser {
        let texts: [BookID: [String]]
        func parse(_ data: Data) throws -> [ParsedVerse] {
            BookID.allCases.flatMap { id in
                (texts[id] ?? [""]).enumerated().map { ParsedVerse(book: id, chapter: 1, number: $0 + 1, rawText: $1, text: $1) }
            }
        }
    }
    return try Bible(data: Data(), version: version, parser: Parser(texts: texts))
}

private func utf16Ranges(_ text: String, _ query: String) -> [String] {
    let units = Array(text.utf16)
    return Search.matchRanges(in: text, query: query).map { String(decoding: units[$0], as: UTF16.self) }
}

@Test func rangesAreUTF16OffsetsOfTheOriginalText() {
    let text = "😀 God 👨‍👩‍👧 god"
    let ranges = Search.matchRanges(in: text, query: "GOD")
    #expect(ranges == [3..<6, 16..<19])
    let ns = text as NSString
    #expect(ranges.map { ns.substring(with: NSRange(location: $0.lowerBound, length: $0.count)) } == ["God", "god"])
    #expect(utf16Ranges("😀😀", "😀") == ["😀", "😀"])
    #expect(Search.matchRanges(in: "𨱔 神", query: "神") == [3..<4])
}

@Test func combiningMarksMatchByScalarLikeFlutter() {
    let decomposed = "cafe\u{301} au lait"
    #expect(Search.matchRanges(in: decomposed, query: "café").isEmpty)
    #expect(Search.matchRanges(in: "café", query: decomposed).isEmpty)
    #expect(Search.matchRanges(in: decomposed, query: "cafe") == [0..<4])
    #expect(Search.matchRanges(in: decomposed, query: "cafe\u{301}") == [0..<5])
    #expect(Search.matchRanges(in: "a\u{301}a", query: "A") == [0..<1, 2..<3])
}

@Test func foldingThatLengthensTextStillGivesOriginalRanges() {
    // Lowercasing İ gives two UTF-16 units, so folded offsets drift from the original.
    let text = "İİ God"
    #expect(Search.matchRanges(in: text, query: "god") == [3..<6])
    #expect(Search.matchRanges(in: text, query: "i̇") == [0..<1, 1..<2])
    #expect(Search.matchRanges(in: text, query: "\u{307}g").isEmpty)
    #expect(Search.matchRanges(in: "İa", query: "\u{307}a") == [0..<2])
}

@Test func curlyQuotesMatchStraightOnesInBothDirections() {
    #expect(utf16Ranges("the hollow of Jacob’s thigh, “saying”", "jacob's") == ["Jacob’s"])
    #expect(utf16Ranges("the hollow of Jacob’s thigh, “saying”", "\"saying\"") == ["“saying”"])
    #expect(utf16Ranges("it's \"x\"", "’") == ["'"])
}

@Test func matchesDoNotOverlapAndPunctuationIsLiteral() {
    #expect(Search.matchRanges(in: "aaaa", query: "aa") == [0..<2, 2..<4])
    #expect(Search.matchRanges(in: "a.b axb", query: "a.b") == [0..<3])
    #expect(Search.matchRanges(in: "God", query: "").isEmpty)
}

@Test func matchScopeHighlightsOnlyTheTappedVerse() throws {
    let bible = try tinyBible(.bsb, [.gen: ["God made God", "God again"]])
    let first = try #require(bible.verseReference(book: .gen, chapter: 1, number: 1))
    let second = try #require(bible.verseReference(book: .gen, chapter: 1, number: 2))
    let scope = SearchMatchScope(query: "god", verse: first)
    #expect(scope.ranges(in: "God made God", of: first) == [0..<3, 9..<12])
    #expect(scope.ranges(in: "God again", of: second).isEmpty)
    #expect(SearchMatchScope(query: "", verse: first).ranges(in: "God", of: first).isEmpty)
}

@Test func groupsListReadingMatchesThenEnglishOnlyAndMergeSharedVerses() throws {
    let reading = try tinyBible(.cuv, [.gen: ["神", "x"], .exod: ["神"], .john: ["神"]])
    let english = try tinyBible(.bsb, [.gen: ["神 and God", "x"], .lev: ["神"], .exod: ["no"], .matt: ["神"]])
    let results = Search.run("神", in: SearchIndex(reading: reading, english: EnglishBibles(chosen: english)))
    #expect(results.results.map { label($0.reference) } == ["Gen.1:1", "Exod.1:1", "John.1:1", "Lev.1:1", "Matt.1:1"])
    #expect(results.results.map { [$0.reading != nil, $0.english != nil] } == [[true, true], [true, false], [true, false], [false, true], [false, true]])
    #expect(results.readingMatchCount == 3 && results.englishMatchCount == 3)
}

@Test func eachBibleStopsAtThreeHundredMatches() throws {
    let verses = (0..<400).map { _ in "again" }
    let bible = try tinyBible(.bsb, [.gen: verses])
    let results = Search.run("AGAIN", in: SearchIndex(reading: bible))
    #expect(results.results.count == 300 && results.readingMatchCount == 300)
    #expect(results.results.last.map { label($0.reference) } == "Gen.1:300")
}

@Test func resultsAreCappedOnlyWhenEitherBibleHasMoreMatchesThanItShows() throws {
    func search(reading: Int, english: Int) throws -> SearchResults {
        let readingBible = try tinyBible(.cuv, [.gen: Array(repeating: "again", count: reading)])
        let englishBible = try tinyBible(.bsb, [.gen: ["x"], .exod: ["x"] + Array(repeating: "again", count: english)])
        return Search.run("again", in: SearchIndex(reading: readingBible, english: EnglishBibles(chosen: englishBible)))
    }
    #expect(try !search(reading: 300, english: 300).isCapped, "exactly the limit is every match")
    let reading = try search(reading: 301, english: 0)
    #expect(reading.isCapped && reading.readingMatchCount == 300)
    let english = try search(reading: 1, english: 301)
    #expect(english.isCapped && english.englishMatchCount == 300 && english.results.count == 301)
}

@Test func emptyQueryAndNoEnglishBible() throws {
    let bible = try tinyBible(.cuv, [.gen: ["神"]])
    let index = SearchIndex(reading: bible)
    #expect(Search.run("", in: index).isEmpty)
    #expect(Search.run("神", in: index).results.first?.english == nil)
    #expect(Search.run("神", in: index).englishMatchCount == 0)
}

@Test func indexIsSendableAndSearchableFromAnotherTask() async {
    let index = bundledIndex
    let count = await Task.detached { Search.run("起初", in: index).results.count }.value
    #expect(count == 37)
}

@Test func englishMatchesInTheDeuterocanonOpenOnlyWhereTheyPairByNumber() throws {
    var cuv = try Data(contentsOf: assets.appendingPathComponent("CUVS.txt"))
    cuv.append(0x0A)
    cuv.append(try Data(contentsOf: assets.appendingPathComponent("c1933s.txt")))
    let chinese = try Bible(data: cuv, version: .cuv, parser: CUVParser())
    let kjv = try Bible.kjv(text: assets.appendingPathComponent("kjv.txt"), apocrypha: assets.appendingPathComponent("kjv-apocrypha.txt"))
    let index = SearchIndex(reading: chinese, english: EnglishBibles(chosen: kjv))
    func found(_ query: String) -> [String] { Search.run(query, in: index).results.map { label($0.reference) } }
    #expect(found("The book of the words of Tobit") == ["Tob.1:1"])
    // 1 Esdras 1:1 pairs by number inside a mapped chapter.
    #expect(found("And Josias held the feast of the passover") == ["1Esd.1:1"])
    // KJV Judith 16:1 shows under the Chinese 15:14, and KJV Rest of Esther 11:2 under section 1:1,
    // so a match there would open on other text; they are left out.
    #expect(found("Then Judith began to sing this thanksgiving").isEmpty)
    #expect(found("In the second year of the reign of Artexerxes the great").isEmpty)
    // Sirach 24:6 is held in the Chinese 24:5, which has no verse 6.
    #expect(found("In the waves of the sea and in all the earth").isEmpty)
}

// MARK: - The Deuterocanon (issue 180)

@Test func aChinesePhraseFromTobitIsFound() {
    let index = SearchIndex(reading: bundledChineseWithDeuterocanon)
    let results = Search.run("这书是多比的自述", in: index)
    #expect(results.results.map { label($0.reference) } == ["Tob.1:1"])
    #expect(results.results.first?.reading?.version == .cuv)
}

@Test func withTheBSBChosenTheKJVDeuterocanonIsSearchedAndTaggedKJV() throws {
    let bsb = try bundled("bsb.txt", .bsb, BSBParser())
    let kjv = try Bible.kjv(text: assets.appendingPathComponent("kjv.txt"), apocrypha: assets.appendingPathComponent("kjv-apocrypha.txt"))
    let index = SearchIndex(reading: bundledChineseWithDeuterocanon, english: EnglishBibles(chosen: bsb, fallback: kjv))
    let tobit = Search.run("The book of the words of Tobit", in: index)
    #expect(tobit.results.map { label($0.reference) } == ["Tob.1:1"])
    #expect(tobit.results.first?.english?.version == .kjv)
    // As with the KJV chosen, a mapped verse is left out.
    #expect(Search.run("Then Judith began to sing this thanksgiving", in: index).isEmpty)
    // The KJV fills in only the Deuterocanon: KJV wording of the 66 books, even of a verse the
    // BSB omits (Matthew 17:21), finds nothing.
    #expect(Search.run("Howbeit this kind goeth not out", in: index).isEmpty)
    #expect(Search.run("only begotten Son", in: index).isEmpty)
    // BSB hits are still the BSB's, and the English-only hits stay in canon order across the
    // Deuterocanon: "Nineve" is KJV Tobit; "Nineveh" is the BSB from Genesis to Matthew.
    let nineveh = Search.run("Ninev", in: index).results.filter { $0.reading == nil }
    let books = nineveh.map(\.reference.chapter.book)
    #expect(books.contains(.tob) && books.contains(.jonah) && books.contains(.matt))
    #expect(books == books.sorted { BookID.allCases.firstIndex(of: $0)! < BookID.allCases.firstIndex(of: $1)! })
    #expect(nineveh.allSatisfy { ($0.english?.version == .kjv) == ($0.reference.chapter.book.isDeuterocanon) })
}

@Test func anEnglishLineIsHighlightedOnlyWhereItsTextWasSearched() throws {
    let bsb = try bundled("bsb.txt", .bsb, BSBParser())
    let kjv = try Bible.kjv(text: assets.appendingPathComponent("kjv.txt"), apocrypha: assets.appendingPathComponent("kjv-apocrypha.txt"))
    let english = EnglishBibles(chosen: bsb, fallback: kjv)
    let chinese = bundledChineseWithDeuterocanon
    func scope(_ book: BookID, _ chapter: Int, _ verse: Int, _ query: String) throws -> (SearchMatchScope, EnglishLine) {
        let reference = try #require(chinese.verseReference(book: book, chapter: chapter, number: verse))
        return (SearchMatchScope(query: query, verse: reference), try #require(english.line(for: VerseLocation(reference))))
    }
    // The KJV under the BSB in Tobit is searched, so it is highlighted.
    let (tobit, tobitLine) = try scope(.tob, 1, 1, "words of Tobit")
    #expect(tobit.ranges(in: tobitLine, of: tobit.verse) == [16..<30])
    // The KJV filling in Matthew 17:21 is not searched, nor is a renumbered line.
    let (matthew, matthewLine) = try scope(.matt, 17, 21, "Howbeit")
    #expect(matthew.ranges(in: matthewLine, of: matthew.verse).isEmpty)
    let (judith, judithLine) = try scope(.jdt, 15, 14, "Judith")
    #expect(judith.ranges(in: judithLine, of: judith.verse).isEmpty)
    // The chosen version's own line is highlighted, and only in the scope's verse.
    let (john, johnLine) = try scope(.john, 3, 16, "loved")
    #expect(!john.ranges(in: johnLine, of: john.verse).isEmpty)
    #expect(tobit.ranges(in: johnLine, of: john.verse).isEmpty)
}

// MARK: - Hiding the Deuterocanon (issue 181)

@Test func aHiddenDeuterocanonIsLeftOutBeforeTheCapSoTheNewTestamentStillShows() throws {
    let deuterocanon = Array(repeating: "again", count: 300)
    let reading = try tinyBible(.cuv, [.tob: deuterocanon, .matt: ["again"]])
    let english = try tinyBible(.kjv, [.sir: ["again"]])
    let shown = Search.run("again", in: SearchIndex(reading: reading, english: EnglishBibles(chosen: english)))
    #expect(shown.isCapped && shown.englishMatchCount == 1)
    #expect(!shown.results.contains { $0.reference.chapter.book == .matt })
    let hidden = Search.run("again", in: SearchIndex(reading: reading, english: EnglishBibles(chosen: english), showingDeuterocanon: false))
    #expect(hidden.results.map { label($0.reference) } == ["Matt.1:1"])
    #expect(!hidden.isCapped && hidden.readingMatchCount == 1 && hidden.englishMatchCount == 0)
}

@Test func aHiddenDeuterocanonGivesNoGoTo() {
    let shown = SearchIndex(reading: bundledChineseWithDeuterocanon)
    let hidden = SearchIndex(reading: bundledChineseWithDeuterocanon, showingDeuterocanon: false)
    #expect(Search.run("Tobit 1", in: shown).goTo != nil)
    #expect(Search.run("Tobit 1", in: hidden).goTo == nil)
    #expect(Search.run("Sir 3:4", in: hidden).goTo == nil)
    #expect(Search.run("John 3:16", in: hidden).goTo?.title == "约翰福音 3:16")
}
