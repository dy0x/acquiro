import Foundation
import Testing
import BibleKit
import SettingsKit
import LibraryKit

private let john316 = LibraryReference(bookAbbr: "John", chapter: 3, verse: 16)

private func oneVerseBible() throws -> Bible {
    struct Parser: BibleParser {
        func parse(_ data: Data) throws -> [ParsedVerse] {
            BookID.allCases.map { .init(book: $0, chapter: 1, number: 1, rawText: $0 == .gen ? "起 初" : "", text: $0 == .gen ? "起初" : "") }
        }
    }
    return try Bible(data: Data(), version: .cuv, parser: Parser())
}

private extension StoredValue {
    func objectString(_ key: String) -> String? { if case .object(let fields) = self { fields[key]?.string } else { nil } }
}

private func saved(_ json: String) -> ReferenceCollection { ReferenceCollection(json: json, kind: .savedVerses) }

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

@Test func togglingASavedReferenceRemovesEveryCopy() throws {
    let before = saved(#"[{"bookAbbr":"Ps","chapter":23,"verse":1,"text":"耶和华是我的牧者"},{"bookAbbr":"John","chapter":3,"verse":16,"text":"For God so loved"},{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"起初"},{"bookAbbr":"John","chapter":3,"verse":16,"text":"duplicate"}]"#)
    #expect(before.contains(john316))
    let (after, change) = try #require(before.togglingSaved(ReaderVerse(reference: john316, text: "神爱世人")))
    #expect(change == .removed)
    #expect(!after.contains(john316))
    #expect(after.records.map(\.id) == ["Ps:23:1", "Gen:1:1"])
    guard case .array(let entries) = after.source else { Issue.record("not a list"); return }
    #expect(entries.map { $0.objectString("text") } == ["耶和华是我的牧者", "起初"])
}

@Test func togglingAFlaggedReferenceRemovesIt() throws {
    let bible = try oneVerseBible()
    let before = ReferenceCollection(json: #"[{"bookAbbr":"Foreign","chapter":2,"verse":3,"text":"x"},{"bookAbbr":"Gen","chapter":1,"verse":2,"text":"y"}]"#, kind: .savedVerses, bible: bible)
    #expect(before.records.map(\.reason) == [.unknownBook, .unavailableCoordinate])
    for reference in [LibraryReference(bookAbbr: "Foreign", chapter: 2, verse: 3), LibraryReference(bookAbbr: "Gen", chapter: 1, verse: 2)] {
        let (after, change) = try #require(before.togglingSaved(ReaderVerse(reference: reference, text: "new"), bible: bible))
        #expect(change == .removed)
        #expect(after.records.count == 1 && !after.contains(reference))
    }
}

@Test func aReaderVerseUsesTheShownText() throws {
    let bible = try oneVerseBible()
    let reference = try #require(bible.verseReference(book: .gen, chapter: 1, number: 1))
    let verse = ReaderVerse(try #require(bible.verse(reference)))
    #expect(verse == ReaderVerse(reference: LibraryReference(bookAbbr: "Gen", chapter: 1, verse: 1), text: "起初"))
}

@Test func collectionsThatCannotBeEditedAreLeftAlone() {
    let verse = ReaderVerse(reference: john316, text: "x")
    #expect(saved("[broken").togglingSaved(verse) == nil)
    #expect(saved(#"{"not":"a list"}"#).togglingSaved(verse) == nil)
    #expect(ReferenceCollection(source: .array([]), kind: .studyTabs).togglingSaved(verse) == nil)
}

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

@Test func clipboardAndPreviewMatchFlutter() {
    #expect(ReaderVerse(reference: john316, text: "神爱世人").clipboardText == "约翰福音 3:16\n神爱世人")
    let exact = String(repeating: "字", count: 120)
    #expect(ReaderVerse(reference: john316, text: exact).preview == exact)
    let long = String(repeating: "👨‍👩‍👧", count: 121)
    #expect(ReaderVerse(reference: john316, text: long).preview == String(repeating: "👨‍👩‍👧", count: 119) + "…")
}

private func englishBible(_ version: BibleVersion, genesis11: String) throws -> Bible {
    struct Parser: BibleParser {
        let text: String
        func parse(_ data: Data) throws -> [ParsedVerse] {
            BookID.allCases.map { .init(book: $0, chapter: 1, number: 1, rawText: $0 == .gen ? text : "x", text: $0 == .gen ? text : "x") }
        }
    }
    return try Bible(data: Data(), version: version, parser: Parser(text: genesis11))
}

private let genesis11 = LibraryReference(bookAbbr: "Gen", chapter: 1, verse: 1)

@Test func copyWithEnglishHasTheReferenceBothTextsAndTheVersion() throws {
    let verse = ReaderVerse(reference: genesis11, text: "起初，神创造天地。")
    let kjv = try englishBible(.kjv, genesis11: "In the beginning God created the heaven and the earth.")
    #expect(verse.bilingualText(english: kjv) == "创世记 1:1\n起初，神创造天地。\n\nIn the beginning God created the heaven and the earth.\nGenesis 1:1 (KJV)")
    let bsb = try englishBible(.bsb, genesis11: "In the beginning God created the heavens and the earth.")
    #expect(verse.bilingualText(english: bsb) == "创世记 1:1\n起初，神创造天地。\n\nIn the beginning God created the heavens and the earth.\nGenesis 1:1 (BSB)")
    #expect(verse.clipboardText == "创世记 1:1\n起初，神创造天地。")
}

@Test func aVerseTheEnglishLacksHasNoCopyWithEnglish() throws {
    let kjv = try englishBible(.kjv, genesis11: "In the beginning")
    #expect(ReaderVerse(reference: LibraryReference(bookAbbr: "Gen", chapter: 1, verse: 2), text: "地是空虚混沌").bilingualText(english: kjv) == nil)
    #expect(ReaderVerse(reference: LibraryReference(bookAbbr: "Gen", chapter: 2, verse: 1), text: "天地万物").bilingualText(english: kjv) == nil)
    #expect(ReaderVerse(reference: LibraryReference(bookAbbr: "Foreign", chapter: 1, verse: 1), text: "x").bilingualText(english: kjv) == nil)
    let blank = try englishBible(.kjv, genesis11: " ")
    #expect(ReaderVerse(reference: genesis11, text: "起初").bilingualText(english: blank) == nil)
}

@MainActor private final class FlakyStore: CodableStore {
    var value: ReferenceCollection?
    var readFails = false
    var writeFails = false
    private(set) var writes = 0
    init(_ value: ReferenceCollection? = nil) { self.value = value }
    func load() throws -> ReferenceCollection? {
        if readFails { throw CocoaError(.coderReadCorrupt) }
        return value
    }
    func save(_ value: ReferenceCollection) throws {
        if writeFails { throw CocoaError(.fileWriteUnknown) }
        writes += 1
        self.value = value
    }
}

@MainActor @Test func theEditorReadsTheStoreBeforeEveryWrite() throws {
    let store = FlakyStore()
    let editor = SavedVersesEditor(store: store)
    _ = try editor.toggle(ReaderVerse(reference: john316, text: "神爱世人"), bible: nil)
    store.value = saved(#"[{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"起初"}]"#)
    let (after, change) = try editor.toggle(ReaderVerse(reference: john316, text: "神爱世人"), bible: nil)
    #expect(change == .saved)
    #expect(after.records.map(\.id) == ["Gen:1:1", "John:3:16"])
    #expect(store.value == after)
    #expect(after.contains(john316))
}

@MainActor @Test func theEditorNeverWritesOverAnUnreadableStore() {
    let store = FlakyStore(saved(#"[{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"起初"}]"#))
    store.readFails = true
    let editor = SavedVersesEditor(store: store)
    #expect(throws: SavedVersesEditor.Failure.unreadable) { try editor.toggle(ReaderVerse(reference: john316, text: "x"), bible: nil) }
    #expect(store.writes == 0)
}

@MainActor @Test func aFailedWriteIsReportedAndChangesNothing() {
    let before = saved(#"[{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"起初"}]"#)
    let store = FlakyStore(before)
    store.writeFails = true
    #expect(throws: SavedVersesEditor.Failure.writeFailed) {
        try SavedVersesEditor(store: store).toggle(ReaderVerse(reference: john316, text: "x"), bible: nil)
    }
    #expect(store.value == before)
    store.writeFails = false
    store.value = saved("[broken")
    #expect(throws: SavedVersesEditor.Failure.unchanged) {
        try SavedVersesEditor(store: store).toggle(ReaderVerse(reference: john316, text: "x"), bible: nil)
    }
    #expect(store.writes == 0)
}

@MainActor @Test func aVerseSavedFromTheSheetIsRemovedFromTheHoldMenu() throws {
    let bible = try oneVerseBible()
    let reference = try #require(bible.verseReference(book: .gen, chapter: 1, number: 1))
    let verse = try #require(bible.verse(reference))
    let editor = SavedVersesEditor(store: FlakyStore())
    let fromSheet = ReaderVerse(reference: LibraryReference(verse.reference), text: verse.text)
    #expect(try editor.toggle(fromSheet, bible: bible).change == .saved)
    let (after, change) = try editor.toggle(ReaderVerse(verse), bible: bible)
    #expect(change == .removed)
    #expect(after.records.isEmpty)
}

@MainActor @Test func anUnreadableStoreIsReadAgainOnTryAgainAndNeverWritten() throws {
    let stored = saved(#"[{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"起初"}]"#)
    let store = FlakyStore(stored)
    store.readFails = true
    let editor = SavedVersesEditor(store: store)
    #expect(throws: SavedVersesEditor.Failure.unreadable) { try editor.current(bible: nil) }
    #expect(throws: SavedVersesEditor.Failure.unreadable) { try editor.current(bible: nil) }
    #expect(store.writes == 0)

    store.readFails = false
    let recovered = try #require(try editor.current(bible: nil))
    #expect(recovered == stored)
    #expect(recovered.savedVerseRows.map(\.id) == ["Gen:1:1"])
    #expect(store.writes == 0)
}
