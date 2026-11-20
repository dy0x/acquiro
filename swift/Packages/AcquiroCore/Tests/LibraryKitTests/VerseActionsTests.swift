import Foundation
import Testing
import BibleKit
import SettingsKit
import LibraryKit

private let john316 = LibraryReference(bookAbbr: "John", chapter: 3, verse: 16)

private func saved(_ json: String) -> ReferenceCollection { ReferenceCollection(json: json, kind: .savedVerses) }

/// A save writes Flutter's record shape with the text exactly as shown, appends it, and
/// leaves every existing entry, including ones this Bible cannot resolve, as it was.
@Test func savingAppendsTheShownTextAndKeepsEverythingElse() throws {
    let before = saved(#"[{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"old"},{"bookAbbr":"Foreign","chapter":2,"verse":3,"text":""},null]"#)
    let text = "神爱世人，甚至将他的独生子赐给他们，👨‍👩‍👧 é\u{0301}"
    let (after, change) = try #require(before.togglingSaved(ReaderVerse(reference: john316, text: text)))
    #expect(change == .saved)
    guard case .array(let old) = before.source, case .array(let new) = after.source else { Issue.record("not a list"); return }
    #expect(Array(new.dropLast()) == old)
    #expect(new.last == .object(["bookAbbr": .string("John"), "chapter": .signedInteger(3), "verse": .signedInteger(16), "text": .string(text)]))
    #expect(after.records.map(\.id) == before.records.map(\.id) + ["John:3:16"])
    #expect(after.records.last?.originalText == text)
}

/// Identity ignores text, as in Flutter: a verse saved with other text (another language,
/// an older Bible) counts as saved, and toggling removes it and any stored duplicate.
@Test func togglingASavedReferenceRemovesEveryCopy() throws {
    let before = saved(#"[{"bookAbbr":"John","chapter":3,"verse":16,"text":"For God so loved"},{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"起初"},{"bookAbbr":"John","chapter":3,"verse":16,"text":"duplicate"}]"#)
    #expect(before.contains(john316))
    let (after, change) = try #require(before.togglingSaved(ReaderVerse(reference: john316, text: "神爱世人")))
    #expect(change == .removed)
    #expect(!after.contains(john316))
    #expect(after.source == .array([.object(["bookAbbr": .string("Gen"), "chapter": .signedInteger(1), "verse": .signedInteger(1), "text": .string("起初")])]))
}

@Test func collectionsThatCannotBeEditedAreLeftAlone() {
    let verse = ReaderVerse(reference: john316, text: "x")
    #expect(saved("[broken").togglingSaved(verse) == nil)
    #expect(saved(#"{"not":"a list"}"#).togglingSaved(verse) == nil)
    #expect(ReferenceCollection(source: .array([]), kind: .studyTabs).togglingSaved(verse) == nil)
}

/// A save survives a relaunch: the store reloads the new verse with its text and place.
@MainActor @Test func aSaveRoundTripsThroughTheStore() throws {
    let suite = "VerseActionsTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = UserDefaultsReferenceStore(key: "library.savedVerses.v1", defaults: defaults)
    let first = try #require(ReferenceCollection.emptySavedVerses.togglingSaved(ReaderVerse(reference: john316, text: "神爱世人")))
    try store.save(first.collection)
    let genesis = LibraryReference(bookAbbr: "Gen", chapter: 1, verse: 1)
    let stored = try #require(try store.load())
    let second = try #require(stored.togglingSaved(ReaderVerse(reference: genesis, text: "起初")))
    try store.save(second.collection)
    let reloaded = try #require(try UserDefaultsReferenceStore(key: "library.savedVerses.v1", defaults: defaults).load())
    #expect(reloaded.savedVerseRows.map(\.title) == ["约翰福音 3:16", "创世记 1:1"])
    #expect(reloaded.savedVerseRows.map(\.text) == ["神爱世人", "起初"])
}

/// Copy verse and the menu preview follow Flutter's verse sheet.
@Test func clipboardAndPreviewMatchFlutter() {
    #expect(ReaderVerse(reference: john316, text: "神爱世人").clipboardText == "约翰福音 3:16\n神爱世人")
    let exact = String(repeating: "字", count: 120)
    #expect(ReaderVerse(reference: john316, text: exact).preview == exact)
    let long = String(repeating: "👨‍👩‍👧", count: 121)
    #expect(ReaderVerse(reference: john316, text: long).preview == String(repeating: "👨‍👩‍👧", count: 119) + "…")
}
