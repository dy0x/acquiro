import Foundation
import Testing
import BibleKit

private var assets: URL {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("assets/data")
}

private let cuv = try! Bible(contentsOf: assets.appendingPathComponent("CUVS.txt"), version: .cuv, parser: CUVParser())

private func unpaired(with english: Bible) -> [String] {
    cuv.books.flatMap { book in
        book.chapters.flatMap { chapter in
            chapter.paired(with: english.chapter(chapter.reference))
                .filter { $0.counterpart == nil }
                .map { "\(book.id.rawValue) \(chapter.reference.number):\($0.verse.reference.number)" }
        }
    }
}

/// The reader lists the Chinese verses and pairs each with the English verse of the same number.
@Test func everyChineseVerseHasAKJVVerse() throws {
    let kjv = try Bible(contentsOf: assets.appendingPathComponent("kjv.txt"), version: .kjv, parser: KJVParser())
    #expect(unpaired(with: kjv).isEmpty)
    // The CUV folds 1 Chronicles 16:13 into 16:12; the reader shows no row for the KJV's 16:13.
    let chapter = try #require(cuv.chapterReference(book: .book1Chr, number: 16))
    let rows = try #require(cuv.chapter(chapter)).paired(with: kjv.chapter(chapter))
    #expect(!rows.contains { $0.verse.reference.number == 13 })
    #expect(rows.allSatisfy { $0.counterpart?.reference.number == $0.verse.reference.number })
}

@Test func chineseVersesTheBSBLacksAreTheOnesShownAsUnavailable() throws {
    let bsb = try Bible(contentsOf: assets.appendingPathComponent("bsb.txt"), version: .bsb, parser: BSBParser())
    #expect(unpaired(with: bsb) == [
        "Matt 17:21", "Matt 18:11", "Matt 23:14", "Mark 7:16", "Mark 9:44", "Mark 9:46", "Mark 11:26",
        "Mark 15:28", "Luke 17:36", "Luke 23:17", "John 5:4", "Acts 8:37", "Acts 15:34", "Acts 24:7",
        "Acts 28:29", "Rom 16:24",
    ])
}
