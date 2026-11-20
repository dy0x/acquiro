import Foundation
import Testing
import BibleKit
import SettingsKit
import LibraryKit

private let john316 = LibraryReference(bookAbbr: "John", chapter: 3, verse: 16)

/// A canon with one verse per book; Genesis 1:1 is stored spaced, as the CUV source is.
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
    let before = saved(#"[{"bookAbbr":"Ps","chapter":23,"verse":1,"text":"耶和华是我的牧者"},{"bookAbbr":"John","chapter":3,"verse":16,"text":"For God so loved"},{"bookAbbr":"Gen","chapter":1,"verse":1,"text":"起初"},{"bookAbbr":"John","chapter":3,"verse":16,"text":"duplicate"}]"#)
    #expect(before.contains(john316))
    let (after, change) = try #require(before.togglingSaved(ReaderVerse(reference: john316, text: "神爱世人")))
    #expect(change == .removed)
    #expect(!after.contains(john316))
    #expect(after.records.map(\.id) == ["Ps:23:1", "Gen:1:1"])
    guard case .array(let entries) = after.source else { Issue.record("not a list"); return }
    #expect(entries.map { $0.objectString("text") } == ["耶和华是我的牧者", "起初"])
}

/// A verse this Bible cannot show (an unknown book, a coordinate the CUV lacks) is still
/// saved, so toggling it removes it rather than adding a second copy.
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

/// The reader shows `text`, the spaced source line cleaned up; that is what gets saved.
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

/// A store whose reads and writes can fail, counting writes.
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

/// Each toggle starts from the store as it is now, so a write made elsewhere in between
/// (a removal in More, the import) is kept.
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

/// The definition sheet saves the selected word's verse from its reference and text; the
/// hold menu must see that as the same saved verse and remove it.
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
