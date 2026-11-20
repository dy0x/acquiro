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

@Test func theKJVFillsInExactlyTheVersesTheBSBLeavesOut() {
    let rows = rows(EnglishBibles(chosen: bsb, fallback: kjv))
    #expect(rows.filter { $0.line?.isFallback == true }.map { name($0.verse) } == omittedByBSB)
    for row in rows where row.line?.isFallback == true {
        let line = row.line!
        #expect(line.version == .kjv)
        #expect(line.verse.text == kjv.verse(row.verse.reference)?.text)
        #expect(bsb.verse(row.verse.reference) == nil)
    }
    // The KJV has every verse the CUV has, so nothing is left unavailable.
    #expect(rows.allSatisfy { $0.line != nil })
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
    #expect(missing == ["Matt 17:21"])
    // Another omitted verse is still filled in.
    #expect(rows.filter { $0.line?.isFallback == true }.map { name($0.verse) } == omittedByBSB.filter { $0 != "Matt 17:21" })
}
