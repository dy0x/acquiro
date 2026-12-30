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

// MARK: - The Deuterocanon (issue 180)

/// The reading Bible as the app loads it: the CUV with the 1933 edition's Deuterocanon.
private let deuterocanonIndex = SearchIndex(reading: bundledChineseWithDeuterocanon)

private func goToInTheDeuterocanon(_ query: String) -> String? {
    Search.run(query, in: deuterocanonIndex).goTo?.title
}

@Test(arguments: [
    ("Sir 3:4", "便西拉智训 3:4"),
    ("Sirach 3:4", "便西拉智训 3:4"),
    ("Ecclesiasticus 3", "便西拉智训 3"),
    ("Ecclus 3:4", "便西拉智训 3:4"),
    ("便西拉智训 3:4", "便西拉智训 3:4"),
    ("便 3", "便西拉智训 3"),
    ("德训篇 3", "便西拉智训 3"),
    ("马加比传上 2", "玛喀比传上卷 2"),
    ("马加比传下 2:1", "玛喀比传下卷 2:1"),
    ("玛喀比传上卷 2", "玛喀比传上卷 2"),
    ("玛喀比传上 2", "玛喀比传上卷 2"),
    ("马一 2", "玛喀比传上卷 2"),
    ("1 Maccabees 2", "玛喀比传上卷 2"),
    ("1 Macc 2:3", "玛喀比传上卷 2:3"),
    ("1 Mac 2", "玛喀比传上卷 2"),
    ("2 Mac 2", "玛喀比传下卷 2"),
    ("Tobit 1:1", "多比传 1:1"),
    ("Tob 1", "多比传 1"),
    ("Tb 1", "多比传 1"),
    ("多比传 1:1", "多比传 1:1"),
    ("Judith 1", "犹滴传 1"),
    ("Jth 1", "犹滴传 1"),
    ("Wisdom 2", "所罗门智训 2"),
    ("Wisdom of Solomon 2:1", "所罗门智训 2:1"),
    ("Wis 2", "所罗门智训 2"),
    ("智慧篇 2", "所罗门智训 2"),
    ("1 Esdras 1:1", "以斯拉续编上卷 1:1"),
    ("1 Esd 1", "以斯拉续编上卷 1"),
    ("以斯拉续编上 1", "以斯拉续编上卷 1"),
    ("2 Esdras 2", "以斯拉续编下卷 2"),
    ("Rest of Esther 1", "以斯帖补编 1"),
    ("Additions to Esther 1", "以斯帖补编 1"),
    ("Add Esth 1", "以斯帖补编 1"),
    ("Baruch 6:1", "巴录书 6:1"),
    ("Bar 6", "巴录书 6"),
    ("Song of the Three Children 1", "三童歌 1"),
    ("Song of Three 1", "三童歌 1"),
    ("Prayer of Azariah 1", "三童歌 1"),
    ("Susanna 1:1", "苏撒拿传 1:1"),
    ("Sus 1", "苏撒拿传 1"),
    ("Bel and the Dragon 1", "彼勒与大龙 1"),
    ("Bel 1", "彼勒与大龙 1"),
    ("Prayer of Manasses 1", "玛拿西祷言 1"),
    ("Prayer of Manasseh 1", "玛拿西祷言 1"),
    ("Pr Man 1", "玛拿西祷言 1"),
])
func recognisesDeuterocanonReferences(query: String, title: String) {
    #expect(goToInTheDeuterocanon(query) == title)
}

@Test(arguments: BookID.allCases.filter { $0.metadata.group == .deuterocanon })
func everyDeuterocanonBookIsReachedByItsChineseAndEnglishNames(book: BookID) {
    let metadata = book.metadata
    let chapter = deuterocanonIndex.readingBible.chapterReference(book: book, number: 1)!
    for name in [metadata.chineseShortName, metadata.chineseName, metadata.englishName, book.rawValue] {
        #expect(Search.run("\(name) 1", in: deuterocanonIndex).goTo == .chapter(chapter), "\(name)")
    }
}

@Test func theSixtySixBooksResolveAsBeforeBesideTheDeuterocanon() {
    #expect(goToInTheDeuterocanon("Ecc 3") == "传道书 3")
    #expect(goToInTheDeuterocanon("Est 1") == "以斯帖记 1")
    #expect(goToInTheDeuterocanon("Sg 1") == "雅歌 1")
    #expect(goToInTheDeuterocanon("Pr 1") == "箴言 1")
    #expect(goToInTheDeuterocanon("John 3:16") == "约翰福音 3:16")
}
