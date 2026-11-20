import Foundation
import Testing
import BibleKit
@testable import SettingsKit

@Test func openingChapterFallsBackToGenesisOne() throws {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    let bible = try Bible(contentsOf: root.appendingPathComponent("assets/data/CUVS.txt"), version: .cuv, parser: CUVParser())
    let genesis = try #require(bible.chapterReference(book: .gen, number: 1))
    let psalm = try #require(bible.chapterReference(book: .ps, number: 150))
    #expect(bible.openingChapter(for: nil) == genesis)
    #expect(bible.openingChapter(for: ReadingPosition(psalm)) == psalm)
    #expect(ReadingPosition(psalm) == ReadingPosition(bookAbbr: "Ps", chapter: 150))
    #expect(ReadingPosition(book: .ps, chapter: 151) == nil)
    #expect(ReadingPosition(book: .obad, chapter: 1) != nil)
}

@Test func cleanInstallResumesNowhere() throws {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    let bible = try Bible(contentsOf: root.appendingPathComponent("assets/data/CUVS.txt"), version: .cuv, parser: CUVParser())
    let psalm = try #require(bible.chapterReference(book: .ps, number: 150))
    #expect(bible.resumeChapter(for: nil) == nil)
    #expect(bible.resumeChapter(for: ReadingPosition(psalm)) == psalm)
}
