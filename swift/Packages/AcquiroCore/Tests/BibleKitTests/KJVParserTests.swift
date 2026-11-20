import CryptoKit
import Foundation
import Testing
@testable import BibleKit

private var assets: URL {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("assets/data")
}

/// Ground truth written by the Dart `KjvParser`; see Fixtures/README.md.
private struct DartTruth: Decodable {
    struct Sample: Decodable { let book: String; let chapter: Int; let verse: Int; let text: String }
    let total: Int
    let verseCounts: [Int]
    let chapterVerseCounts: [[Int]]
    let sha256: String
    let sample: [Sample]

    static func load() throws -> DartTruth {
        let url = try #require(Bundle.module.url(forResource: "dart-kjv-truth", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode(DartTruth.self, from: Data(contentsOf: url))
    }
}

/// The one verse where Swift deliberately differs from Dart. The Dart parser appends the `***`
/// rule and the New Testament heading to Malachi 4:6; `KJVParser` skips them.
private let dartMalachiSuffix = " *** The New Testament of the King James Bible"

private func swiftText(forDart text: String, _ book: String, _ chapter: Int, _ verse: Int) -> String {
    guard book == "Mal", chapter == 4, verse == 6 else { return text }
    #expect(text.hasSuffix(dartMalachiSuffix))
    return String(text.dropLast(dartMalachiSuffix.count))
}

private func loadKJV() throws -> Bible {
    try Bible(contentsOf: assets.appendingPathComponent("kjv.txt"), version: .kjv, parser: KJVParser())
}

@Test func kjvMatchesDartParser() throws {
    let truth = try DartTruth.load()
    let data = try Data(contentsOf: assets.appendingPathComponent("kjv.txt"))
    let start = ContinuousClock.now
    let bible = try Bible(data: data, version: .kjv, parser: KJVParser())
    print("BibleKit KJV parse and assemble: \(start.duration(to: .now))")

    #expect(bible.version == .kjv)
    #expect(bible.books.map(\.id) == BookID.allCases)
    #expect(bible.books.map { $0.chapters.reduce(0) { $0 + $1.verses.count } } == truth.verseCounts)
    #expect(bible.books.map { $0.chapters.map(\.verses.count) } == truth.chapterVerseCounts)
    #expect(bible.books.allSatisfy { $0.chapterCount == $0.id.canonicalChapterCount })
    #expect(truth.total == 31_102)
    #expect(truth.verseCounts.reduce(0, +) == truth.total)

    // Every one of the 31,102 verses, not only the sample. The digest is of the Dart text, so
    // Mal 4:6 is hashed with the Dart text, and Swift's differs from it by exactly the suffix.
    let malachi = try #require(truth.sample.first { $0.book == "Mal" && $0.chapter == 4 && $0.verse == 6 })
    var canonical = ""
    for book in bible.books {
        for chapter in book.chapters {
            for verse in chapter.verses {
                let isMalachi46 = book.id == .mal && chapter.reference.number == 4 && verse.reference.number == 6
                if isMalachi46 { #expect(verse.text == swiftText(forDart: malachi.text, "Mal", 4, 6)) }
                let dartText = isMalachi46 ? malachi.text : verse.text
                canonical += "\(book.id.rawValue)\t\(chapter.reference.number)\t\(verse.reference.number)\t\(dartText)\n"
                #expect(verse.rawText == verse.text)
            }
        }
    }
    let digest = SHA256.hash(data: Data(canonical.utf8)).map { String(format: "%02x", $0) }.joined()
    #expect(digest == truth.sha256)
}

@Test func kjvSampleMatchesDartVerseByVerse() throws {
    let truth = try DartTruth.load()
    let bible = try loadKJV()
    #expect(truth.sample.count >= 500)
    #expect(Set(truth.sample.map(\.book)).count == 66)
    for entry in truth.sample {
        let book = try #require(BookID(rawValue: entry.book))
        let reference = try #require(bible.verseReference(book: book, chapter: entry.chapter, number: entry.verse),
                                     "\(entry.book) \(entry.chapter):\(entry.verse)")
        let expected = swiftText(forDart: entry.text, entry.book, entry.chapter, entry.verse)
        #expect(bible.verse(reference)?.text == expected, "\(entry.book) \(entry.chapter):\(entry.verse)")
        #expect(bible.verse(reference)?.rawText == expected)
    }
}

@Test func kjvSpotChecks() throws {
    let bible = try loadKJV()
    func text(_ id: BookID, _ chapter: Int, _ number: Int) throws -> String {
        let reference = try #require(bible.verseReference(book: id, chapter: chapter, number: number))
        return try #require(bible.verse(reference)).text
    }
    #expect(try text(.gen, 1, 1) == "In the beginning God created the heaven and the earth.")
    #expect(try text(.john, 3, 16) == "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.")
    #expect(try text(.ps, 23, 1) == "The LORD is my shepherd; I shall not want.")
    // The Project Gutenberg licence after the last verse is not scripture.
    #expect(try text(.rev, 22, 21) == "The grace of our Lord Jesus Christ be with you all. Amen.")
    // A paragraph break inside a verse is joined with a space.
    #expect(try text(.rev, 22, 20) == "He which testifieth these things saith, Surely I come quickly. Amen. Even so, come, Lord Jesus.")
    // Verses run together in one wrapped paragraph are split on their own markers.
    #expect(try text(.luke, 3, 25).contains("Amos"))
    #expect(bible.book(.luke).chapters[23].verses.count == 53)
    // The file has no italics or bracket markup; its only markup is parentheses, kept as written.
    #expect(try text(.gen, 10, 14) == "And Pathrusim, and Casluhim, (out of whom came Philistim,) and Caphtorim.")
    #expect(try text(.esth, 1, 1).hasSuffix("provinces:)"))
    // The one deliberate difference from Dart: the `***` rule and the New Testament heading after
    // Malachi are not appended to Malachi 4:6 (Dart's text ends "... with a curse. *** The New
    // Testament of the King James Bible").
    #expect(try text(.mal, 4, 6) == "And he shall turn the heart of the fathers to the children, and the heart of the children to their fathers, lest I come and smite the earth with a curse.")
    #expect(try text(.matt, 1, 1) == "The book of the generation of Jesus Christ, the son of David, the son of Abraham.")
}

/// Expected values were produced by running the Dart `KjvParser` on this exact input, except the
/// `***` line and the testament heading, which Dart appends to the verse and `KJVParser` skips.
@Test func kjvParserFollowsDartOnEdgeCases() throws {
    let input = "\u{FEFF}Table of contents 1:1 ignored before any title\r\n"
        + "The Book of Ruth\r\n\r\n"
        + "1:1 Now it came to pass, in the days\r\n"
        + "when the judges ruled,   that there was a famine. 1:2 And the name of the man 1:3\r\n"
        + "1:4 and 1:5 and a ref 99:99x and 7:8:9 10:11 tail\r\n"
        + "stray continuation\u{00A0}line\u{3000}\r\n"
        + "The First Book of Samuel\r\nOtherwise Called:\r\nThe First Book of the Kings\r\n"
        + "1:1 Samuel one.\r\n"
        + "Ezra: Called Something\r\n2:3\r\ntext after bare marker\r\n***\r\nThe Book of Joel\r\n"
        + "3:1 Last verse before licence.\r\n"
        + "3:2 Last verse before the heading\r\n  ***  \r\n\r\nThe New Testament of the King James Bible\r\n"
        + "*** END OF THE PROJECT GUTENBERG EBOOK X ***\r\n"
        + "The Book of Amos\r\n1:1 never read.\r\n"
    let parsed = try KJVParser().parse(Data(input.utf8))
    let rows = parsed.map { "\($0.book.rawValue) \($0.chapter):\($0.number) \($0.text)" }
    #expect(rows == [
        "Ruth 1:1 Now it came to pass, in the days when the judges ruled,   that there was a famine.",
        "Ruth 1:2 And the name of the man",
        "Ruth 1:4 and",
        "Ruth 1:5 and a ref 99:99x and 7:",
        "Ruth 10:11 tail stray continuation\u{00A0}line",
        "1Sam 1:1 Samuel one.",
        "Ezra 2:3 text after bare marker The Book of Joel",
        "Ezra 3:1 Last verse before licence.",
        "Ezra 3:2 Last verse before the heading",
    ])
    #expect(parsed.allSatisfy { $0.rawText == $0.text })
    #expect(try KJVParser().parse(Data("The Book of Ruth\n1:1\n".utf8)).isEmpty)
    #expect(throws: BibleError.self) { try KJVParser().parse(Data([0xff, 0xfe, 0x41])) }
    #expect(throws: BibleError.self) {
        try Bible(data: Data("The Book of Ruth\n1:1 a\n1:1 b\n".utf8), version: .kjv, parser: KJVParser())
    }
}

/// The reader shows one chapter from one version and looks the same references up in the
/// others, so the verses one version has and another lacks matter. These are exact, so a
/// change to any of the three files is noticed.
@Test func kjvVersificationDifferences() throws {
    let kjv = try loadKJV()
    let cuv = try Bible(contentsOf: assets.appendingPathComponent("CUVS.txt"), version: .cuv, parser: CUVParser())
    let bsb = try Bible(contentsOf: assets.appendingPathComponent("bsb.txt"), version: .bsb, parser: BSBParser())

    func references(_ bible: Bible) -> Set<String> {
        Set(bible.books.flatMap { book in
            book.chapters.flatMap { chapter in chapter.verses.map { "\(book.id.rawValue) \(chapter.reference.number):\($0.reference.number)" } }
        })
    }
    func sorted(_ set: Set<String>) -> [String] {
        let order = Dictionary(uniqueKeysWithValues: BookID.allCases.enumerated().map { ($1.rawValue, $0) })
        func key(_ reference: String) -> (Int, Int, Int) {
            let parts = reference.split(whereSeparator: { " :".contains($0) })
            return (order[String(parts[0])]!, Int(parts[1])!, Int(parts[2])!)
        }
        return set.sorted { key($0) < key($1) }
    }
    let k = references(kjv), c = references(cuv), b = references(bsb)
    // The KJV has every verse the CUV and the BSB have, so a reference from either is always
    // found in the KJV. The reverse is not true: these KJV verses have no counterpart.
    #expect(c.subtracting(k).isEmpty)
    #expect(b.subtracting(k).isEmpty)
    #expect(sorted(k.subtracting(b)) == [
        "Matt 17:21", "Matt 18:11", "Matt 23:14", "Mark 7:16", "Mark 9:44", "Mark 9:46", "Mark 11:26",
        "Mark 15:28", "Luke 17:36", "Luke 23:17", "John 5:4", "Acts 8:37", "Acts 15:34", "Acts 24:7",
        "Acts 28:29", "Rom 16:24",
    ])
    #expect(sorted(k.subtracting(c)) == [
        "Gen 24:30", "Exod 38:15", "Lev 3:15", "Num 1:21", "Num 1:23", "Num 1:25", "Num 1:27", "Num 1:29",
        "Num 1:31", "Num 1:33", "Num 1:35", "Num 1:37", "Num 1:39", "Num 1:41", "Num 1:43", "Num 1:46",
        "Num 4:40", "Num 4:44", "Num 4:48", "Deut 13:13", "Deut 13:18", "Deut 15:5", "Deut 28:14",
        "Deut 28:59", "Deut 29:11", "Deut 30:10", "Josh 3:11", "Josh 21:10", "Judg 20:28", "1Sam 25:31",
        "2Sam 3:10", "1Chr 4:18", "1Chr 16:13", "1Chr 16:40", "2Chr 30:19", "Neh 12:29", "Esth 1:14",
        "Esth 8:12", "Job 10:21", "Job 38:38", "Job 38:40", "Ps 8:7", "Ps 8:8", "Ps 49:9", "Ps 76:9",
        "Ps 92:3", "Ps 105:6", "Ps 116:19", "Ps 135:2", "Prov 23:32", "Prov 26:19", "Eccl 7:28", "Isa 4:4",
        "Isa 65:7", "Jer 34:9", "Jer 34:19", "Jer 43:6", "Ezek 16:57", "Ezek 18:11", "Ezek 39:27",
        "Hos 12:5", "Zeph 2:2", "Luke 1:2", "Luke 2:35", "Luke 21:30", "John 7:5", "John 7:53", "Acts 1:25",
        "Acts 4:30", "Eph 6:3", "Col 2:21",
    ])
    #expect(k.count == 31_102 && c.count == 31_102 - 71 && b.count == 31_102 - 16)
}
