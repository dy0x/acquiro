import Foundation
import Testing
import BibleKit
import LibraryKit

private var assets: URL {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("assets/data")
}

private let cuv = try! Bible(contentsOf: assets.appendingPathComponent("CUVS.txt"), version: .cuv, parser: CUVParser())
private let kjv = try! Bible(contentsOf: assets.appendingPathComponent("kjv.txt"), version: .kjv, parser: KJVParser())
private let bsb = try! Bible(contentsOf: assets.appendingPathComponent("bsb.txt"), version: .bsb, parser: BSBParser())

private func readerVerse(_ book: BookID, _ chapter: Int, _ verse: Int) throws -> ReaderVerse {
    let reference = try #require(cuv.verseReference(book: book, chapter: chapter, number: verse))
    return ReaderVerse(try #require(cuv.verse(reference)))
}

@Test func john316WithEachBundledEnglish() throws {
    let verse = try readerVerse(.john, 3, 16)
    let kjvText = try #require(verse.bilingualText(english: kjv))
    let bsbText = try #require(verse.bilingualText(english: bsb))
    #expect(kjvText.hasPrefix(verse.clipboardText + "\n\n"))
    #expect(kjvText.contains("For God so loved the world"))
    #expect(kjvText.hasSuffix("\nJohn 3:16 (KJV)"))
    #expect(bsbText.contains("For God so loved the world"))
    #expect(bsbText.hasSuffix("\nJohn 3:16 (BSB)"))
    #expect(kjvText != bsbText)
}

@Test func aVerseTheBSBOmitsHasNoBilingualTextInBSB() throws {
    let verse = try readerVerse(.mark, 9, 44)
    #expect(verse.bilingualText(english: bsb) == nil)
}
