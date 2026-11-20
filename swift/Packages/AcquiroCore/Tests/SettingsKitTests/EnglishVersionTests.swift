import Foundation
import BibleKit
import Testing
@testable import SettingsKit

private final class UnreadableStore: CodableStore {
    private(set) var saves = 0
    func load() throws -> ExtendedSettings? { throw CocoaError(.coderReadCorrupt) }
    func save(_ value: ExtendedSettings) throws { saves += 1 }
}

private func settings(_ values: [String: StoredValue]) -> ExtendedSettings { ExtendedSettings(values: values) }
private func versions(_ names: String...) -> StoredValue { .array(names.map { .string($0) }) }

@MainActor @Suite struct EnglishVersionTests {
    private let name = "EnglishVersionTests.\(UUID().uuidString)"

    @Test func kjvIsTheDefaultAsInFlutter() throws {
        #expect(try EnglishVersionEditor(store: InMemoryExtendedSettingsStore()).current() == .kjv)
        #expect(ExtendedSettings().readerEnglish == .kjv)
    }

    @Test func aChoiceSurvivesARelaunch() throws {
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try EnglishVersionEditor(store: UserDefaultsExtendedSettingsStore(key: "extended", defaults: defaults)).choose(.bsb)
        // A new store over the same defaults, as at the next launch.
        let reopened = UserDefaultsExtendedSettingsStore(key: "extended", defaults: defaults)
        #expect(try EnglishVersionEditor(store: reopened).current() == .bsb)
        #expect(try reopened.load()?.source["englishBibleVersions"] == versions("bsb"))
    }

    @Test func choosingChangesOnlyTheVersionKeyAndStartsFromTheStoreAsItIsNow() throws {
        let store = InMemoryExtendedSettingsStore(settings(["aiProvider": .string("openAi")]))
        let editor = EnglishVersionEditor(store: store)
        #expect(try editor.current() == .kjv)
        // Something else writes after the editor last read; the choice must not undo it.
        try store.save(try #require(try store.load()).updating(["blurTranslation": .bool(true)]))
        try editor.choose(.bsb)
        let saved = try #require(try store.load())
        #expect(saved.source == ["aiProvider": .string("openAi"), "blurTranslation": .bool(true),
                                 "englishBibleVersions": versions("bsb")])
    }

    @Test func choosingWhatIsShownWritesNothing() throws {
        let store = InMemoryExtendedSettingsStore()
        try EnglishVersionEditor(store: store).choose(.kjv)
        #expect(try store.load() == nil)
    }

    @Test func anUnreadableStoreIsNeverWritten() {
        let store = UnreadableStore()
        let editor = EnglishVersionEditor(store: store)
        #expect(throws: EnglishVersionEditor.Failure.unreadable) { try editor.choose(.bsb) }
        #expect(throws: EnglishVersionEditor.Failure.unreadable) { try editor.current() }
        #expect(store.saves == 0)
    }

    @Test func aVersionThisAppDoesNotShipCannotBeChosen() {
        let store = InMemoryExtendedSettingsStore()
        #expect(throws: EnglishVersionEditor.Failure.notReadable) { try EnglishVersionEditor(store: store).choose(.asv) }
    }

    /// Flutter shows every selected version, first one first; this app shows one.
    @Test func theReaderShowsTheFirstSelectedVersionThisAppCanShow() {
        #expect(settings(["englishBibleVersions": versions("bsb", "kjv")]).readerEnglish == .bsb)
        #expect(settings(["englishBibleVersions": versions("asv", "bsb")]).readerEnglish == .bsb)
        #expect(settings(["englishBibleVersions": versions("asv")]).readerEnglish == .kjv)
        // The old single-version key, imported from older Flutter builds: 4 is the BSB.
        #expect(settings(["englishBibleVersion": .signedInteger(4)]).readerEnglish == .bsb)
    }

    @Test func importedVersionsThisAppCannotShowAreKeptForLater() throws {
        let store = InMemoryExtendedSettingsStore(settings(["englishBibleVersions": versions("asv", "kjv", "douayRheims")]))
        try EnglishVersionEditor(store: store).choose(.bsb)
        #expect(try store.load()?.englishVersions == [.bsb, .asv, .douayRheims])
    }

    @Test func aMissingVerseReadsAsInFlutter() {
        #expect(EnglishVersion.kjv.missingVerseText(underEveryVerse: true) == "KJV verse unavailable.")
        #expect(EnglishVersion.bsb.missingVerseText(underEveryVerse: false) == "Verse unavailable.")
    }
}

// MARK: - Fallback for verses a version leaves out (slice 44)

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
        // A tapped-open verse carries no tag, as in Flutter.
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
