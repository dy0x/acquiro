import Foundation
import Testing
@testable import BibleKit

private func bundledCUV() throws -> Bible {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return try Bible(contentsOf: root.appendingPathComponent("assets/data/CUVS.txt"), version: .cuv, parser: CUVParser())
}

private func utf16(_ text: String, _ range: Range<Int>) -> String {
    let units = Array(text.utf16)
    return String(decoding: units[range], as: UTF16.self)
}

/// Every chapter of the CUV: the blocks hold every verse once, in order, each verse's
/// number and text sit where the block says, and offsets map back to their verse. A wrong
/// offset would open the wrong word or verse from a tap.
@Test func paragraphBlocksKeepEveryVerseAndItsOffsets() throws {
    let bible = try bundledCUV()
    var blockCount = 0
    for book in BookID.allCases {
        for number in 1...book.canonicalChapterCount {
            let reference = try #require(bible.chapterReference(book: book, number: number))
            let chapter = try #require(bible.chapter(reference))
            let blocks = ParagraphLayout.blocks(for: chapter)
            blockCount += blocks.count
            #expect(blocks.flatMap(\.verses).map(\.reference) == chapter.verses.map(\.reference))
            for block in blocks {
                #expect(block.verses.count == 1 || block.text.utf16.count <= 400 + block.verses.count)
                for (index, verse) in block.verses.enumerated() {
                    #expect(utf16(block.text, block.numberRanges[index]) == String(verse.reference.number))
                    let length = verse.text.utf16.count
                    #expect(utf16(block.text, block.range(0..<length, inVerse: index)) == verse.text)
                    #expect(block.verseIndex(at: block.numberRanges[index].lowerBound) == index)
                    #expect(block.verseIndex(at: block.textOffsets[index] + max(0, length - 1)) == index)
                    #expect(block.index(of: verse.reference) == index)
                }
                #expect(block.verseIndex(at: block.text.utf16.count) == nil)
            }
        }
    }
    // Chapters are cut into readable blocks, not one block each nor one per verse.
    #expect(blockCount > 1189 * 2 && blockCount < 31_102 / 2)
}

@Test func paragraphBlocksCloseAtSentenceEnds() throws {
    let bible = try bundledCUV()
    let reference = try #require(bible.chapterReference(book: .gen, number: 1))
    let genesis1 = try #require(bible.chapter(reference))
    let blocks = ParagraphLayout.blocks(for: genesis1)
    #expect(blocks.count > 1)
    for block in blocks.dropLast() {
        #expect(ParagraphLayout.endsSentence(block.verses.last!.text))
    }
    #expect(blocks[0].text.hasPrefix("1\u{202F}起初，神创造天地。 2\u{202F}"))
    #expect(ParagraphLayout.endsSentence("他说：「要有光。」"))
    #expect(!ParagraphLayout.endsSentence("神说："))
}

/// Psalm 119 at the sizes the reader uses: the reader names each block by its verses and
/// finds a verse's block to keep the place across a layout or size change. Some blocks start
/// at the same verse but end elsewhere at another size, which is why the first verse alone
/// cannot name a block's view: its segmented words would belong to other verses.
@Test func paragraphBlocksAreNamedByTheirVersesAcrossSizes() throws {
    let bible = try bundledCUV()
    let reference = try #require(bible.chapterReference(book: .ps, number: 119))
    let psalm = try #require(bible.chapter(reference))
    let small = ParagraphLayout.blocks(for: psalm, target: 150, limit: 400)
    let large = ParagraphLayout.blocks(for: psalm, target: 60, limit: 120)
    for blocks in [small, large] {
        #expect(Set(blocks.map(\.id)).count == blocks.count)
        for block in blocks {
            #expect(block.id == block.verses.first!.reference.number...block.verses.last!.reference.number)
        }
        for verse in psalm.verses {
            let block = try #require(ParagraphLayout.block(holding: verse.reference, in: blocks))
            #expect(block.id.contains(verse.reference.number))
        }
    }
    let largeByFirst = Dictionary(uniqueKeysWithValues: large.map { ($0.id.lowerBound, $0) })
    let sharedStartsEndingApart = small.filter { block in
        largeByFirst[block.id.lowerBound].map { $0.id != block.id } ?? false
    }
    #expect(!sharedStartsEndingApart.isEmpty)
}
