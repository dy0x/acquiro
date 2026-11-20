import Foundation
import Testing
import BibleKit

private var assets: URL {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("assets/data")
}

private let cuv = try! Bible(contentsOf: assets.appendingPathComponent("CUVS.txt"), version: .cuv, parser: CUVParser())
private let bsb = try! Bible(contentsOf: assets.appendingPathComponent("bsb.txt"), version: .bsb, parser: BSBParser())
private let kjv = try! Bible(contentsOf: assets.appendingPathComponent("kjv.txt"), version: .kjv, parser: KJVParser())

/// The verses the BSB leaves out that the CUV and the KJV have; the BSB follows the critical text.
private let omittedByBSB = [
    "Matt 17:21", "Matt 18:11", "Matt 23:14", "Mark 7:16", "Mark 9:44", "Mark 9:46", "Mark 11:26",
    "Mark 15:28", "Luke 17:36", "Luke 23:17", "John 5:4", "Acts 8:37", "Acts 15:34", "Acts 24:7",
    "Acts 28:29", "Rom 16:24",
]

/// Verses the BSB leaves out whose KJV verse of the same number is other text, because the CUV
/// divides the text differently (reviewed by hand; see `EnglishBibles.versificationMismatches`).
/// CUV Mark 9:44 and 9:46 are the second halves of KJV 9:43 and 9:45; CUV Romans 16:24 is the
/// Erastus greeting, the second half of KJV 16:23. They stay "unavailable" rather than show other text.
private let notFilled = ["Mark 9:44", "Mark 9:46", "Rom 16:24"]

/// The 13 omitted verses the KJV fills in.
private let filledByKJV = omittedByBSB.filter { !notFilled.contains($0) }

private func name(_ verse: Verse) -> String { "\(verse.reference.chapter.book.rawValue) \(verse.reference.chapter.number):\(verse.reference.number)" }

/// Every Chinese verse with its English line, in reading order.
private func rows(_ english: EnglishBibles) -> [(verse: Verse, line: EnglishLine?)] {
    cuv.books.flatMap { $0.chapters.flatMap { english.pairs(for: $0) } }
}

/// The KJV without some verses, to stand for a text that lacks a verse too.
private struct KJVWithout: BibleParser {
    let omitted: [(BookID, Int, Int)]
    func parse(_ data: Data) throws -> [ParsedVerse] {
        try KJVParser().parse(data).filter { verse in !omitted.contains { $0 == (verse.book, verse.chapter, verse.number) } }
    }
}

@Test func theKJVFillsInExactlyThirteenOfTheVersesTheBSBLeavesOut() {
    let rows = rows(EnglishBibles(chosen: bsb, fallback: kjv))
    #expect(filledByKJV == [
        "Matt 17:21", "Matt 18:11", "Matt 23:14", "Mark 7:16", "Mark 11:26", "Mark 15:28", "Luke 17:36",
        "Luke 23:17", "John 5:4", "Acts 8:37", "Acts 15:34", "Acts 24:7", "Acts 28:29",
    ])
    #expect(rows.filter { $0.line?.isFallback == true }.map { name($0.verse) } == filledByKJV)
    for row in rows where row.line?.isFallback == true {
        let line = row.line!
        #expect(line.version == .kjv)
        #expect(line.verse.text == kjv.verse(row.verse.reference)?.text)
        #expect(bsb.verse(row.verse.reference) == nil)
    }
    // Only the three versification mismatches stay unavailable.
    #expect(rows.filter { $0.line == nil }.map { name($0.verse) } == notFilled)
}

@Test func versesWhereTheCUVAndKJVNumberTheTextDifferentlyAreNotFilled() throws {
    let rows = rows(EnglishBibles(chosen: bsb, fallback: kjv))
    #expect(EnglishBibles.versificationMismatches.map { "\($0.book.rawValue) \($0.chapter):\($0.verse)" } == notFilled)
    for reference in notFilled {
        let row = try #require(rows.first { name($0.verse) == reference })
        #expect(row.line == nil, "\(reference) must not show the KJV verse of the same number")
        // The KJV does have a verse with that number, which is exactly the trap.
        #expect(kjv.verse(row.verse.reference) != nil)
        #expect(bsb.verse(row.verse.reference) == nil)
    }
    // Pinned to the reviewed text: the KJV verses with those numbers are not what the CUV says.
    func kjvText(_ book: BookID, _ chapter: Int, _ verse: Int) throws -> String {
        let reference = try #require(kjv.verseReference(book: book, chapter: chapter, number: verse))
        return try #require(kjv.verse(reference)).text
    }
    #expect(try kjvText(.mark, 9, 44).hasPrefix("Where their worm dieth not"))
    #expect(try kjvText(.mark, 9, 46).hasPrefix("Where their worm dieth not"))
    #expect(try kjvText(.rom, 16, 24).hasPrefix("The grace of our Lord Jesus Christ"))
}

/// A hand-reviewed check that each filled-in verse is the same passage as the Chinese, by a
/// distinctive word in each. Pairing is by verse number, which cannot prove the text matches, so
/// a verse added to the fallback set has to be added here after reading both.
@Test func everyFilledInVerseWasReviewedAgainstItsChineseText() throws {
    let reviewed: [String: (chinese: String, english: String)] = [
        "Matt 17:21": ("禁食", "fasting"), "Matt 18:11": ("人子", "Son of man"),
        "Matt 23:14": ("寡妇", "widows"), "Mark 7:16": ("听", "hear"),
        "Mark 11:26": ("不饶恕", "forgive"), "Mark 15:28": ("罪犯", "transgressors"),
        "Luke 17:36": ("两个人", "two"), "Luke 23:17": ("节", "feast"),
        "John 5:4": ("天使", "angel"), "Acts 8:37": ("信", "believest"),
        "Acts 15:34": ("西拉", "Silas"), "Acts 24:7": ("吕西亚", "Lysias"),
        "Acts 28:29": ("犹太人", "Jews"),
    ]
    #expect(Set(reviewed.keys) == Set(filledByKJV))
    for row in rows(EnglishBibles(chosen: bsb, fallback: kjv)) where row.line?.isFallback == true {
        let expected = try #require(reviewed[name(row.verse)])
        #expect(row.verse.text.contains(expected.chinese), "\(name(row.verse)): Chinese")
        #expect(row.line?.verse.text.localizedCaseInsensitiveContains(expected.english) == true, "\(name(row.verse)): English")
    }
}

@Test func aVerseTheChosenVersionHasIsUnchangedByTheFallback() {
    let plain = rows(EnglishBibles(chosen: bsb))
    let filled = rows(EnglishBibles(chosen: bsb, fallback: kjv))
    #expect(plain.count == filled.count)
    var compared = 0
    for (before, after) in zip(plain, filled) where before.line != nil {
        let line = try! #require(after.line)
        #expect(!line.isFallback)
        #expect(line.version == .bsb)
        #expect(line.verse.text == before.line?.verse.text)
        #expect(line.verse.reference == before.verse.reference)
        compared += 1
    }
    #expect(compared == plain.count - omittedByBSB.count)
    #expect(compared == plain.count - filledByKJV.count - notFilled.count)
    // Without a fallback the BSB's gaps are still gaps.
    #expect(plain.filter { $0.line == nil }.map { name($0.verse) } == omittedByBSB)
}

@Test func choosingTheKJVNeverFallsBackToTheBSB() {
    for english in [EnglishBibles(chosen: kjv, fallback: bsb), EnglishBibles(chosen: kjv)] {
        let rows = rows(english)
        #expect(rows.allSatisfy { $0.line != nil && $0.line?.isFallback == false && $0.line?.version == .kjv })
    }
    // A fallback of the chosen version itself adds nothing.
    #expect(EnglishBibles(chosen: bsb, fallback: bsb).fallback == nil)
}

@Test func aVerseNeitherVersionHasStaysMissing() throws {
    let gappedKJV = try Bible(contentsOf: assets.appendingPathComponent("kjv.txt"), version: .kjv,
                              parser: KJVWithout(omitted: [(.matt, 17, 21)]))
    let rows = rows(EnglishBibles(chosen: bsb, fallback: gappedKJV))
    let missing = rows.filter { $0.line == nil }.map { name($0.verse) }
    #expect(missing == ["Matt 17:21"] + notFilled)
    // Another omitted verse is still filled in.
    #expect(rows.filter { $0.line?.isFallback == true }.map { name($0.verse) } == filledByKJV.filter { $0 != "Matt 17:21" })
}
