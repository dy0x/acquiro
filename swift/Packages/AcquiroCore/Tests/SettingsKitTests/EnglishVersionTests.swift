import Foundation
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
