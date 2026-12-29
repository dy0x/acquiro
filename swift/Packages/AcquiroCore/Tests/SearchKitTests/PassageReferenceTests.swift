import Testing
import BibleKit
@testable import SearchKit

private func goTo(_ query: String) -> String? {
    Search.run(query, in: bundledIndex).goTo?.title
}

@Test func anEnglishReferenceGivesAGoToResultTitledInChinese() {
    #expect(goTo("John 3:16") == "约翰福音 3:16")
}

@Test(arguments: [
    ("约3:16", "约翰福音 3:16"),
    ("约翰福音3:16", "约翰福音 3:16"),
    ("约翰福音 3", "约翰福音 3"),
    ("约3", "约翰福音 3"),
    ("john 3:16", "约翰福音 3:16"),
    ("JOHN 3:16", "约翰福音 3:16"),
    ("  Jn   3 : 16 ", "约翰福音 3:16"),
    ("Jn 3：16", "约翰福音 3:16"),
    ("约3：16", "约翰福音 3:16"),
    ("Gen 1", "创世记 1"),
    ("Genesis 1:1", "创世记 1:1"),
    ("1 Cor 13", "哥林多前书 13"),
    ("1Cor 13:4", "哥林多前书 13:4"),
    ("约一2:1", "约翰一书 2:1"),
    ("1 John 2:1", "约翰一书 2:1"),
    ("1Jn 2:1", "约翰一书 2:1"),
    ("3 Jn 1", "约翰三书 1"),
    ("Song of Solomon 2", "雅歌 2"),
    ("Ps 119:105", "诗篇 119:105"),
    ("撒上17", "撒母耳记上 17"),
])
func recognisesReferences(query: String, title: String) {
    #expect(goTo(query) == title)
}

@Test(arguments: ["John 22", "John 30:1", "John 3:99", "John 3:0", "John 0", "约二2", "Obad 1:22"])
func aPlaceTheBibleLacksGivesNoGoTo(query: String) {
    #expect(goTo(query) == nil)
}

@Test func aRangeGivesNoGoToAndIsSearchedAsText() {
    let range = Search.run("John 3:16-18", in: bundledIndex)
    #expect(range.goTo == nil)
    #expect(range.results.isEmpty)
    #expect(range.isEmpty)
    #expect(Search.run("3:16-18", in: bundledIndex).goTo == nil)
}

@Test(arguments: ["约", "约翰", "约翰福音", "神爱世人", "God so loved", "John", "3:16", "16"])
func textThatIsNotAReferenceSearchesExactlyAsBefore(query: String) {
    let results = Search.run(query, in: bundledIndex)
    #expect(results.goTo == nil)
}

// This test's index is built from CUVS.txt alone. The app's reading Bible adds the Deuterocanon,
// whose references issue 180 covers.
@Test(arguments: BookID.allCases.filter { $0.metadata.group != .deuterocanon })
func everyBookIsReachedByItsChineseAndEnglishNames(book: BookID) {
    let metadata = book.metadata
    for name in [metadata.chineseShortName, metadata.chineseName, metadata.englishName, book.rawValue] {
        #expect(Search.run("\(name) 1", in: bundledIndex).goTo == .chapter(bundledIndex.readingBible.chapterReference(book: book, number: 1)!),
                "\(name)")
    }
}

@Test func aChapterOnlyReferenceTargetsTheTopOfTheChapter() {
    let john3 = bundledIndex.readingBible.chapterReference(book: .john, number: 3)!
    let target = Search.run("约3", in: bundledIndex).goTo
    #expect(target == .chapter(john3))
}
