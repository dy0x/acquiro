import Foundation
import Testing
@testable import BibleKit

private func bundledCUV() throws -> Bible {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return try Bible(contentsOf: root.appendingPathComponent("assets/data/CUVS.txt"), version: .cuv, parser: CUVParser())
}

@Test func pagingCrossesBooksThroughTitlePages() throws {
    let bible = try bundledCUV()
    let sequence = ReadingSequence(bible)
    func chapter(_ book: BookID, _ number: Int) throws -> ReaderPage {
        .chapter(try #require(bible.chapterReference(book: book, number: number)))
    }
    #expect(sequence.pages.count == 1189 + 66)
    #expect(sequence.pages.first == .title(.gen))
    #expect(sequence.page(before: .title(.gen)) == nil)
    #expect(sequence.page(after: .title(.gen)) == (try chapter(.gen, 1)))
    #expect(sequence.page(after: try chapter(.gen, 50)) == .title(.exod))
    #expect(sequence.page(after: .title(.exod)) == (try chapter(.exod, 1)))
    #expect(sequence.page(before: try chapter(.exod, 1)) == .title(.exod))
    #expect(sequence.page(before: .title(.exod)) == (try chapter(.gen, 50)))
    #expect(sequence.page(after: try chapter(.mal, 4)) == .title(.matt))
    #expect(sequence.page(after: try chapter(.rev, 22)) == nil)
}

@Test func bookSearchMatchesNamesAndTonelessPinyin() {
    func found(_ query: String) -> [BookID] { BookID.allCases.filter { $0.matches(search: query) } }
    #expect(found("").count == 66)
    #expect(found("  ").count == 66)
    #expect(found("chuangshiji") == [.gen])
    #expect(found("chuàngshìjì") == [.gen])
    #expect(found("Shi Pian") == [.ps])
    #expect(found("chuaijiji") == [.exod])
    #expect(found("约翰") == [.john, .book1John, .book2John, .book3John])
    #expect(found("REV") == [.rev])
    #expect(found("1sam") == [.book1Sam])
    #expect(found("Ἰώβ") == [.job])
    #expect(found("zzz").isEmpty)
}
