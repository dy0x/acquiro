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

/// The real CUV and BSB, parsed and indexed once for every test in this target.
let bundledIndex: SearchIndex = {
    let cuv = try! bundled("CUVS.txt", .cuv, CUVParser())
    let bsb = try! bundled("bsb.txt", .bsb, BSBParser())
    return SearchIndex(reading: cuv, english: bsb)
}()

/// The real CUV with the KJV as the English, as the app searches by default.
let bundledKJVIndex: SearchIndex = {
    let cuv = try! bundled("CUVS.txt", .cuv, CUVParser())
    let kjv = try! bundled("kjv.txt", .kjv, KJVParser())
    return SearchIndex(reading: cuv, english: kjv)
}()

@Test func theEnglishSideSearchesTheVersionTheIndexWasBuiltWith() {
    // "Only begotten" is KJV wording; the BSB has "one and only Son" in John 3:16.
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

// MARK: Dart ground truth

/// Captured by running the production Dart `BibleRepository.search`, `groupSearchResults` and
/// `searchMatchRanges` over the bundled CUV and BSB for each query (Chinese reading language,
/// BSB as the English version). Each group lists its reference and, per Bible, the highlight
/// ranges (null where that Bible did not match).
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

// MARK: Behaviour the fixtures cannot show on the real Bibles

/// A one-verse-per-book canon whose texts we control.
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
    // The emoji is two UTF-16 units, so a character-based offset would land one unit early.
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
    // No normalisation: the precomposed query does not match decomposed text, nor the reverse.
    #expect(Search.matchRanges(in: decomposed, query: "café").isEmpty)
    #expect(Search.matchRanges(in: "café", query: decomposed).isEmpty)
    // A query ending before the mark highlights up to it, exactly where Dart's range ends.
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
    // A match that starts inside one scalar's expansion covers that scalar.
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
    let results = Search.run("神", in: SearchIndex(reading: reading, english: english))
    // Matt (English only) comes before John (reading) in the Bible but after it in the results.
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
