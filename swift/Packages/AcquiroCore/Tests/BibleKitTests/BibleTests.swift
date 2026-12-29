import Foundation
import Testing
@testable import BibleKit

private var assets: URL {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("assets/data")
}

private let expectedIDs = "Gen Exod Lev Num Deut Josh Judg Ruth 1Sam 2Sam 1Kgs 2Kgs 1Chr 2Chr Ezra Neh Esth Job Ps Prov Eccl Song Isa Jer Lam Ezek Dan Hos Joel Amos Obad Jonah Mic Nah Hab Zeph Hag Zech Mal Matt Mark Luke John Acts Rom 1Cor 2Cor Gal Eph Phil Col 1Thess 2Thess 1Tim 2Tim Titus Phlm Heb Jas 1Pet 2Pet 1John 2John 3John Jude Rev".split(separator: " ").map(String.init)
private let expectedChapters = [50, 40, 27, 36, 34, 24, 21, 4, 31, 24, 22, 25, 29, 36, 10, 13, 10, 42, 150, 31, 12, 8, 66, 52, 5, 48, 12, 14, 3, 9, 1, 4, 7, 3, 3, 3, 2, 14, 4, 28, 16, 24, 21, 28, 16, 16, 13, 6, 6, 4, 4, 5, 3, 6, 4, 3, 1, 13, 5, 5, 3, 5, 1, 1, 1, 22]
private let cuvCounts = [1532, 1212, 858, 1272, 952, 656, 617, 85, 809, 694, 816, 719, 939, 821, 280, 405, 165, 1067, 2453, 913, 221, 117, 1290, 1361, 154, 1270, 357, 196, 73, 146, 21, 48, 105, 47, 56, 52, 38, 211, 55, 1071, 678, 1148, 877, 1005, 433, 437, 257, 149, 154, 104, 94, 89, 47, 113, 83, 46, 25, 303, 108, 105, 61, 105, 13, 14, 25, 404]
private let bsbCounts = [1533, 1213, 859, 1288, 959, 658, 618, 85, 810, 695, 816, 719, 942, 822, 280, 406, 167, 1070, 2461, 915, 222, 117, 1292, 1364, 154, 1273, 357, 197, 73, 146, 21, 48, 105, 47, 56, 53, 38, 211, 55, 1068, 673, 1149, 878, 1003, 432, 437, 257, 149, 155, 104, 95, 89, 47, 113, 83, 46, 25, 303, 108, 105, 61, 105, 13, 14, 25, 404]

@Test(arguments: [false, true])
func bundledIntegrity(english: Bool) throws {
    let url = assets.appendingPathComponent(english ? "bsb.txt" : "CUVS.txt")
    let data = try Data(contentsOf: url)
    let start = ContinuousClock.now
    let bible = try english
        ? Bible(data: data, version: .bsb, parser: BSBParser())
        : Bible(data: data, version: .cuv, parser: CUVParser())
    print("BibleKit \(english ? "BSB" : "CUV") parse and assemble: \(start.duration(to: .now))")
    #expect(bible.books.map { $0.id.rawValue } == expectedIDs)
    #expect(bible.books.map(\.chapterCount) == expectedChapters)
    #expect(bible.books.allSatisfy { $0.chapterCount == $0.id.canonicalChapterCount })
    #expect(bible.books.map { $0.chapters.reduce(0) { $0 + $1.verses.count } } == (english ? bsbCounts : cuvCounts))
    #expect(bible.books.prefix(39).allSatisfy { $0.metadata.group == .oldTestament })
    #expect(bible.books.suffix(27).allSatisfy { $0.metadata.group == .newTestament })
    func verse(_ id: BookID, _ chapter: Int, _ number: Int) throws -> Verse {
        let ref = try #require(bible.verseReference(book: id, chapter: chapter, number: number))
        return try #require(bible.verse(ref))
    }
    if !english {
        #expect(try verse(.gen, 1, 1).text == "起初，神创造天地。")
        #expect(try verse(.john, 3, 16).text == "「神爱世人，甚至将他的独生子赐给他们，叫一切信他的，不至灭亡，反得永生。")
        #expect(try verse(.ps, 23, 1).text == "（大卫的诗。）耶和华是我的牧者，我必不致缺乏。")
        #expect(try verse(.rev, 22, 21).text == "愿主耶稣的恩惠常与众圣徒同在。阿们！")
        #expect(try verse(.rom, 14, 10).text == "你这个人，为甚麽论断弟兄呢？又为甚麽轻看弟兄呢？因我们都要站在神的台前。")
        #expect(try verse(.gen, 6, 17).text == "看哪，我要使洪水泛滥在地上，毁灭天下；凡地上有血肉、有气息的活物，无一不死。")
        #expect(try verse(.jer, 4, 31).text == "我听见有声音，彷佛妇人产难的声音，好像生头胎疼痛的声音，是锡安女子（就是指民的意思）的声音；他喘着气、挓挲手，说：我有祸了！在杀人的跟前，我的心发昏了。")
    }
    if english {
        #expect(try verse(.gen, 1, 1).text == "In the beginning God created the heavens and the earth.")
        #expect(try verse(.john, 3, 16).text == "For God so loved the world that He gave His one and only Son, that everyone who believes in Him shall not perish but have eternal life.")
        #expect(try verse(.ps, 23, 1).text == "A Psalm of David. The LORD is my shepherd; I shall not want.")
        #expect(try verse(.rev, 22, 21).text == "The grace of the Lord Jesus be with all the saints. Amen.")
        #expect(try verse(.rom, 14, 10).text == "Why, then, do you judge your brother? Or why do you belittle your brother? For we will all stand before God’s judgment seat.")
        #expect(try verse(.gen, 6, 17).text == "And behold, I will bring floodwaters upon the earth to destroy every creature under the heavens that has the breath of life. Everything on the earth will perish.")
        #expect(try verse(.jer, 4, 31).text == "For I hear a cry like a woman in labor, a cry of anguish like one bearing her first child—the cry of the Daughter of Zion gasping for breath, stretching out her hands to say, “Woe is me, for my soul faints before the murderers!”")
    }
    let first = try #require(bible.chapterReference(book: .gen, number: 1))
    let last = try #require(bible.chapterReference(book: .rev, number: 22))
    let genEnd = try #require(bible.chapterReference(book: .gen, number: 50))
    let exodStart = try #require(bible.chapterReference(book: .exod, number: 1))
    #expect(bible.previousChapter(before: first) == nil)
    #expect(bible.nextChapter(after: last) == nil)
    #expect(bible.nextChapter(after: genEnd) == exodStart)
    #expect(bible.previousChapter(before: exodStart) == genEnd)
    #expect(bible.chapterReference(book: .gen, number: 0) == nil)
    #expect(bible.chapterReference(book: .gen, number: 51) == nil)
    #expect(bible.verseReference(book: .gen, chapter: 1, number: 0) == nil)
    #expect(bible.verseReference(book: .gen, chapter: 1, number: 32) == nil)
    #expect(bible.verseReference(book: .gen, chapter: 51, number: 1) == nil)
    for book in bible.books {
        for chapter in book.chapters {
            for verse in chapter.verses {
                #expect(verse.text == (english ? verse.rawText : verse.rawText.replacingOccurrences(of: " ", with: "")))
                #expect(!verse.text.contains("�"))
            }
        }
    }
}

@Test func parserBoundary() throws {
    let cuv = try CUVParser().parse(Data("Character repairs (2026-11-07): 574 damaged placeholders\nGen.1:1 起 初 [ 注 ] 。\n".utf8))
    #expect(cuv.count == 1)
    #expect(cuv.first?.rawText == "起 初 [ 注 ] 。")
    #expect(cuv.first?.text == "起初[注]。")
    let bsb = try BSBParser().parse(Data("Psalm 23:1\tThe LORD [is] my shepherd.\n".utf8))
    #expect(bsb.first?.book == .ps)
    #expect(bsb.first?.text == "The LORD [is] my shepherd.")
    #expect(throws: BibleError.self) { try CUVParser().parse(Data([0xff])) }
    #expect(throws: BibleError.self) { try BSBParser().parse(Data("Unknown 1:1\ttext".utf8)) }
    #expect(throws: BibleError.self) {
        try Bible(data: Data("Gen.1:1 a\nGen.1:1 b".utf8), version: .cuv, parser: CUVParser())
    }
}

@Test func aBibleHoldsOnlyTheBooksItsTextHas() throws {
    let text = "Gen.1:1 a\nGen.2:1 b\nRuth.1:1 c\nMatt.1:1 d\nMatt.2:1 e\n"
    let bible = try Bible(data: Data(text.utf8), version: .cuv, parser: CUVParser())
    #expect(bible.books.map(\.id) == [.gen, .ruth, .matt])
    #expect(bible.book(.exod) == nil)
    #expect(bible.book(.ruth)?.chapterCount == 1)
    #expect(bible.chapterReference(book: .exod, number: 1) == nil)
    #expect(bible.verseReference(book: .mal, chapter: 1, number: 1) == nil)
    let gen2 = try #require(bible.chapterReference(book: .gen, number: 2))
    let ruth1 = try #require(bible.chapterReference(book: .ruth, number: 1))
    let matt1 = try #require(bible.chapterReference(book: .matt, number: 1))
    #expect(bible.nextChapter(after: gen2) == ruth1)
    #expect(bible.nextChapter(after: ruth1) == matt1)
    #expect(bible.previousChapter(before: matt1) == ruth1)
    #expect(bible.previousChapter(before: ruth1) == gen2)
    let sequence = ReadingSequence(bible)
    #expect(sequence.page(after: .chapter(gen2)) == .title(.ruth))
    #expect(sequence.page(after: .chapter(ruth1)) == .title(.matt))
    #expect(sequence.index(of: .title(.exod)) == nil)
}

@Test func aBibleOutOfCanonOrderIsStillReadInCanonOrder() throws {
    let bible = try Bible(data: Data("Matt.1:1 d\nGen.1:1 a\n".utf8), version: .cuv, parser: CUVParser())
    #expect(bible.books.map(\.id) == [.gen, .matt])
}
