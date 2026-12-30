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
    #expect(found("").count == 80)
    #expect(found("  ").count == 80)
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

@Test func bookSearchFindsTheDeuterocanonByItsOtherNames() {
    func found(_ query: String) -> [BookID] { BookID.allCases.filter { $0.matches(search: query) } }
    #expect(found("Ecclesiasticus") == [.sir])
    #expect(found("Ecclus") == [.sir])
    #expect(found("德训") == [.sir])
    #expect(found("马加比传上") == [.book1Macc])
    #expect(found("马加比") == [.book1Macc, .book2Macc])
    #expect(found("玛喀比") == [.book1Macc, .book2Macc])
    #expect(found("1 Mac") == [.book1Macc])
    #expect(found("Wisdom of Solomon") == [.wis])
    #expect(found("Prayer of Azariah") == [.sgThree])
    #expect(found("多俾亚") == [.tob])
    // The 66 books match as before: their names, not other books' abbreviations.
    #expect(found("Ecclesiastes") == [.eccl])
    #expect(found("Esther") == [.esth, .addEsth])
}

@Test func theBookListAndPickerLeaveOutTheDeuterocanonWhenItIsHidden() {
    #expect(BookID.listed(showingDeuterocanon: true).count == 80)
    let hidden = BookID.listed(showingDeuterocanon: false)
    #expect(hidden.count == 66 && hidden[38] == .mal && hidden[39] == .matt)
    #expect(BookID.listed(showingDeuterocanon: true, matching: "Ecclesiasticus") == [.sir])
    #expect(BookID.listed(showingDeuterocanon: false, matching: "Ecclesiasticus").isEmpty)
    #expect(BookID.listed(showingDeuterocanon: false, matching: "约翰") == [.john, .book1John, .book2John, .book3John])
}
