import BibleKit
import SettingsKit

extension LibraryReference {
    /// Book raw values are the legacy Flutter abbreviations.
    public init(_ verse: VerseReference) {
        self.init(bookAbbr: verse.chapter.book.rawValue, chapter: verse.chapter.number, verse: verse.number)
    }

    /// The reference with the Chinese book name ("创世记 1:1"). Books this app does not know
    /// keep their stored abbreviation.
    public var chineseTitle: String {
        "\(BookID(rawValue: bookAbbr)?.metadata.chineseName ?? bookAbbr) \(chapter):\(verse)"
    }

    /// The reference with the English book name ("Genesis 1:1").
    public var englishTitle: String {
        "\(BookID(rawValue: bookAbbr)?.metadata.englishName ?? bookAbbr) \(chapter):\(verse)"
    }
}

/// Saving and copying use `text` exactly.
public struct ReaderVerse: Equatable, Sendable {
    public let reference: LibraryReference
    public let text: String

    public init(reference: LibraryReference, text: String) { self.reference = reference; self.text = text }
    public init(_ verse: Verse) { self.init(reference: LibraryReference(verse.reference), text: verse.text) }

    /// What Copy verse puts on the clipboard: the reference, a newline, then the text.
    public var clipboardText: String { "\(reference.chineseTitle)\n\(text)" }

    /// What Copy with English and Share with English send: `clipboardText`, a blank line, the verse from
    /// `english`, then its English reference and version ("Genesis 1:1 (KJV)"). Nil when `english`
    /// has no text for the verse, so another version's text is never labelled as this one, and
    /// in a chapter in `EnglishBibles.divergentChapters`, where the verse of the same number is
    /// other text.
    public func bilingualText(english: Bible) -> String? {
        guard let book = BookID(rawValue: reference.bookAbbr),
              !EnglishBibles.isDivergent(book: book, chapter: reference.chapter),
              let found = english.verseReference(book: book, chapter: reference.chapter, number: reference.verse),
              let line = english.verse(found)?.text.trimmingCharacters(in: .whitespacesAndNewlines), !line.isEmpty
        else { return nil }
        return "\(clipboardText)\n\n\(line)\n\(reference.englishTitle) (\(english.version.tag))"
    }

    /// Over 120 characters, the first 119 and an ellipsis, counting grapheme clusters.
    public var preview: String { text.count > 120 ? "\(text.prefix(119))…" : text }
}

public enum SavedVerseChange: Equatable, Sendable { case saved, removed }

extension ReferenceCollection {
    public static var emptySavedVerses: Self { Self(source: .array([]), kind: .savedVerses) }

    /// Whether a verse with this reference is saved, whatever text it was saved with.
    public func contains(_ reference: LibraryReference) -> Bool {
        records.contains { $0.reference == reference }
    }

    /// A saved reference is removed, with every stored copy of it, whatever text it was saved
    /// with. Otherwise the verse is appended as `{bookAbbr, chapter, verse, text}` with its text
    /// exactly as given; every other entry and the list order stay as they are. Nil for a
    /// collection that cannot be edited: study tabs, malformed JSON or a source that is not a list.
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
        result.reorder(ids: records.map(\.id) + [verse.reference.id])
        return (result, .saved)
    }
}

/// Every edit starts from what the store holds now, never a cached copy, so no write undoes
/// another. A store that cannot be read is never written.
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

    public func toggle(_ verse: ReaderVerse, bible: Bible?) throws(Failure) -> (collection: ReferenceCollection, change: SavedVerseChange) {
        let (collection, change) = try edit(bible: bible) { ($0 ?? .emptySavedVerses).togglingSaved(verse, bible: bible) }
        return (collection, change)
    }
}
