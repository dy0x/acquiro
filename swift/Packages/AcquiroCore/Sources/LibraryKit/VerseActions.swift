import BibleKit
import SettingsKit

extension LibraryReference {
    /// The reference of a verse the reader shows. Book raw values are Flutter's abbreviations.
    public init(_ verse: VerseReference) {
        self.init(bookAbbr: verse.chapter.book.rawValue, chapter: verse.chapter.number, verse: verse.number)
    }

    /// The reference with the Chinese book name, as the Chinese reader shows it ("创世记 1:1").
    /// Books this app does not know keep their stored abbreviation.
    public var chineseTitle: String {
        "\(BookID(rawValue: bookAbbr)?.metadata.chineseName ?? bookAbbr) \(chapter):\(verse)"
    }
}

/// A verse as the reader's verse menu acts on it: its reference and the text on screen.
/// Saving and copying use that text exactly, as Flutter's `SavedVerse(text: verse.text)` does.
public struct ReaderVerse: Equatable, Sendable {
    public let reference: LibraryReference
    public let text: String

    public init(reference: LibraryReference, text: String) { self.reference = reference; self.text = text }
    public init(_ verse: Verse) { self.init(reference: LibraryReference(verse.reference), text: verse.text) }

    /// What Copy verse puts on the clipboard: the reference, a newline, then the text.
    public var clipboardText: String { "\(reference.chineseTitle)\n\(text)" }

    /// The text cut for the menu's preview: over 120 characters, the first 119 and an
    /// ellipsis, counting characters as people see them, as Flutter's `characters` does.
    public var preview: String { text.count > 120 ? "\(text.prefix(119))…" : text }
}

/// What a save toggle did.
public enum SavedVerseChange: Equatable, Sendable { case saved, removed }

extension ReferenceCollection {
    /// A saved verses collection with nothing in it, for a store that has never been written.
    public static var emptySavedVerses: Self { Self(source: .array([]), kind: .savedVerses) }

    /// Whether a verse with this reference is saved, whatever text it was saved with.
    public func contains(_ reference: LibraryReference) -> Bool {
        records.contains { $0.reference == reference }
    }

    /// Flutter's save toggle. A saved reference is removed, with every stored copy of it,
    /// whatever text it was saved with. Otherwise the verse is appended as
    /// `{bookAbbr, chapter, verse, text}` with its text exactly as given; every other entry
    /// and the list order stay as they are. Nil for a collection that cannot be edited:
    /// study tabs, malformed JSON or a source that is not a list.
    public func togglingSaved(_ verse: ReaderVerse, bible: Bible? = nil) -> (collection: Self, change: SavedVerseChange)? {
        guard kind == .savedVerses, !malformedJSON, case .array(let values) = source else { return nil }
        if let record = records.first(where: { $0.reference == verse.reference }) {
            return removing(id: record.id, bible: bible).map { ($0.collection, .removed) }
        }
        let entry = StoredValue.object([
            "bookAbbr": .string(verse.reference.bookAbbr),
            "chapter": .signedInteger(Int64(verse.reference.chapter)),
            "verse": .signedInteger(Int64(verse.reference.verse)),
            "text": .string(verse.text),
        ])
        var result = Self(source: .array(values + [entry]), kind: kind, bible: bible)
        // Appending leaves every existing source index, and so every record id, unchanged.
        result.reorder(ids: records.map(\.id) + [verse.reference.id])
        return (result, .saved)
    }
}

/// Reads and writes the saved verses store for the app's one owner of it. Every edit starts
/// from what the store holds now, never a cached copy, so no write undoes another. A store
/// that cannot be read is never written, so nothing in it is lost.
@MainActor public struct SavedVersesEditor {
    public enum Failure: Error, Equatable {
        /// The store holds data that does not decode. It was not written.
        case unreadable
        /// The edit did not apply to what the store holds (for example a malformed list).
        case unchanged
        case writeFailed
    }

    private let store: any CodableStore<ReferenceCollection>

    public init(store: any CodableStore<ReferenceCollection>) { self.store = store }

    /// The store as it is now, checked against `bible` when given. Nil when never written.
    public func current(bible: Bible?) throws(Failure) -> ReferenceCollection? {
        let collection: ReferenceCollection?
        do { collection = try store.load() } catch { throw .unreadable }
        guard let bible else { return collection }
        return collection?.resolving(using: bible)
    }

    /// Reads the store, applies `change` and writes the result. `change` gets nil for a store
    /// never written and returns nil to leave the store alone.
    public func edit<Result>(bible: Bible?, _ change: (ReferenceCollection?) -> (ReferenceCollection, Result)?)
        throws(Failure) -> (collection: ReferenceCollection, result: Result) {
        guard let (updated, result) = change(try current(bible: bible)) else { throw .unchanged }
        do { try store.save(updated) } catch { throw .writeFailed }
        return (updated, result)
    }

    /// The reader's Save verse toggle on the store; see `ReferenceCollection.togglingSaved`.
    public func toggle(_ verse: ReaderVerse, bible: Bible?) throws(Failure) -> (collection: ReferenceCollection, change: SavedVerseChange) {
        let (collection, change) = try edit(bible: bible) { ($0 ?? .emptySavedVerses).togglingSaved(verse, bible: bible) }
        return (collection, change)
    }
}
