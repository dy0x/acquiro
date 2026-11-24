import Foundation
import BibleKit
import Testing
@testable import SettingsKit

private func choices(_ versions: [EnglishVersion]?) -> PreferenceChoices {
    var choices = PreferenceChoices()
    choices.englishVersions = versions
    return choices
}

@MainActor @Suite struct EnglishVersionTests {
    @Test func kjvIsTheDefaultAsInFlutter() {
        #expect(PreferenceChoices().readerEnglish == .kjv)
    }

    @Test func aChoiceSurvivesARelaunch() throws {
        let storage = InMemoryPreferencesStorage()
        try Preferences(storage: storage).update { $0.chooseEnglish(.bsb) }
        #expect(Preferences(storage: storage).choices.readerEnglish == .bsb)
    }

    @Test func choosingWhatIsShownWritesNothing() throws {
        let storage = InMemoryPreferencesStorage()
        try Preferences(storage: storage).update { $0.chooseEnglish(.kjv) }
        #expect(storage.data == nil)
    }

    @Test func aVersionThisAppDoesNotShipCannotBeChosen() {
        var choices = PreferenceChoices()
        choices.chooseEnglish(.asv)
        #expect(choices.englishVersions == nil)
    }

    @Test func theReaderShowsTheFirstSelectedVersionThisAppCanShow() {
        #expect(choices([.bsb, .kjv]).readerEnglish == .bsb)
        #expect(choices([.asv, .bsb]).readerEnglish == .bsb)
        #expect(choices([.asv]).readerEnglish == .kjv)
    }

    @Test func importedVersionsThisAppCannotShowAreKeptForLater() {
        var imported = choices([.asv, .kjv, .douayRheims])
        imported.chooseEnglish(.bsb)
        #expect(imported.englishVersions == [.bsb, .asv, .douayRheims])
    }

    @Test func aMissingVerseReadsAsInFlutter() {
        #expect(EnglishVersion.kjv.missingVerseText(underEveryVerse: true) == "KJV verse unavailable.")
        #expect(EnglishVersion.bsb.missingVerseText(underEveryVerse: false) == "Verse unavailable.")
    }
}

private var assets: URL {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("assets/data")
}

private let cuvText = try! Bible(contentsOf: assets.appendingPathComponent("CUVS.txt"), version: .cuv, parser: CUVParser())
private let bsbText = try! Bible(contentsOf: assets.appendingPathComponent("bsb.txt"), version: .bsb, parser: BSBParser())
private let kjvText = try! Bible(contentsOf: assets.appendingPathComponent("kjv.txt"), version: .kjv, parser: KJVParser())

private func line(_ english: EnglishBibles, _ book: BookID, _ chapter: Int, _ verse: Int) throws -> EnglishLine? {
    let reference = try #require(cuvText.verseReference(book: book, chapter: chapter, number: verse))
    let chapter = try #require(cuvText.chapter(reference.chapter))
    return english.pairs(for: chapter).first { $0.verse.reference == reference }?.line
}

@Suite struct EnglishFallbackLabelTests {
    @Test func onlyTheKJVBacksUpAnotherVersion() {
        #expect(EnglishVersion.kjv.fallback == nil)
        #expect(EnglishVersion.bsb.fallback == .kjv)
        #expect(EnglishVersion.bsb.fallback?.bibleVersion == .kjv)
    }

    @Test func aFilledInVerseShowsKJVTextTaggedKJVUnderBothSettings() throws {
        let english = EnglishBibles(chosen: bsbText, fallback: kjvText)
        let filled = try line(english, .matt, 17, 21)
        let reference = try #require(kjvText.verseReference(book: .matt, chapter: 17, number: 21))
        let expected = try #require(kjvText.verse(reference)).text
        for underEveryVerse in [true, false] {
            #expect(EnglishVersion.bsb.tag(for: filled, underEveryVerse: underEveryVerse) == "KJV")
            #expect(EnglishVersion.bsb.lineText(filled, underEveryVerse: underEveryVerse) == expected)
        }
        #expect(filled?.tag == "KJV")
    }

    @Test func aVerseTheChosenVersionHasKeepsItsOwnTagAndTextAsBefore() throws {
        let english = EnglishBibles(chosen: bsbText, fallback: kjvText)
        let own = try line(english, .john, 3, 16)
        #expect(own?.isFallback == false)
        #expect(EnglishVersion.bsb.tag(for: own, underEveryVerse: true) == "BSB")
        #expect(EnglishVersion.bsb.tag(for: own, underEveryVerse: false) == nil)
        let reference = try #require(bsbText.verseReference(book: .john, chapter: 3, number: 16))
        #expect(EnglishVersion.bsb.lineText(own, underEveryVerse: true) == bsbText.verse(reference)?.text)
        #expect(EnglishVersion.kjv.tag(for: try line(EnglishBibles(chosen: kjvText), .john, 3, 16), underEveryVerse: true) == "KJV")
    }

    @Test func aVerseWhoseNumberingDiffersStaysUnavailableUnderTheBSB() throws {
        let english = EnglishBibles(chosen: bsbText, fallback: kjvText)
        for (book, chapter, verse) in [(BookID.mark, 9, 44), (.mark, 9, 46), (.rom, 16, 24)] {
            let missing = try line(english, book, chapter, verse)
            #expect(missing == nil)
            #expect(EnglishVersion.bsb.lineText(missing, underEveryVerse: true) == "BSB verse unavailable.")
            #expect(EnglishVersion.bsb.lineText(missing, underEveryVerse: false) == "Verse unavailable.")
        }
    }

    @Test func aVerseNeitherHasKeepsTheUnavailableTextAndVersionTag() {
        #expect(EnglishVersion.bsb.lineText(nil, underEveryVerse: true) == "BSB verse unavailable.")
        #expect(EnglishVersion.bsb.lineText(nil, underEveryVerse: false) == "Verse unavailable.")
        #expect(EnglishVersion.bsb.tag(for: nil, underEveryVerse: true) == "BSB")
        #expect(EnglishVersion.bsb.tag(for: nil, underEveryVerse: false) == nil)
    }
}
