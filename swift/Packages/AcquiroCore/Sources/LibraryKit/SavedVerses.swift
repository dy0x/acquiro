import BibleKit
import SettingsKit

/// One saved verse as the Saved Verses list shows it: the reference with the Chinese book
/// name, as the Flutter list does for Chinese ("创世记 1:1"), and the text saved with it.
public struct SavedVerseRow: Identifiable, Equatable, Sendable {
    /// Where the row opens in the reader; nil when the reference is not in the Chinese Bible.
    public struct Location: Equatable, Sendable {
        public let book: BookID
        public let chapter: Int
        public let verse: Int
        public init(book: BookID, chapter: Int, verse: Int) { self.book = book; self.chapter = chapter; self.verse = verse }
    }

    public let id: String
    public let title: String
    public let text: String
    public let location: Location?
    /// Why the row cannot open, for references the reader cannot show.
    public let note: String?

    /// Nil for records with no reference: they stay in the store but have nothing to show.
    public init?(_ record: LibraryRecord) {
        guard let reference = record.reference else { return nil }
        let book = BookID(rawValue: reference.bookAbbr)
        id = record.id
        title = "\(book?.metadata.chineseName ?? reference.bookAbbr) \(reference.chapter):\(reference.verse)"
        text = record.originalText ?? ""
        switch record.reason {
        case nil, .unvalidatedCoordinate?:
            location = book.map { Location(book: $0, chapter: reference.chapter, verse: reference.verse) }
            note = nil
        case .unknownBook?:
            location = nil
            note = "Unknown book"
        case _?:
            location = nil
            note = "Not in the Chinese Bible"
        }
    }
}

extension ReferenceCollection {
    /// The list rows, in the collection's order.
    public var savedVerseRows: [SavedVerseRow] { records.compactMap(SavedVerseRow.init) }

    /// The collection without the record `id`, or nil if there is no such record. Every
    /// stored copy of the same reference goes with it, so a duplicate cannot take its place.
    /// Other records keep their order and are checked against `bible` when it is given.
    public func removing(id: String, bible: Bible? = nil) -> Self? {
        guard !malformedJSON, case .array(let values) = source,
              let removed = records.first(where: { $0.id == id }) else { return nil }
        let dropped = Set(values.indices.filter { index in
            index == removed.sourceIndex
                || (removed.reference != nil && Self.reference(in: values[index]) == removed.reference)
        })
        var result = Self(source: .array(values.indices.filter { !dropped.contains($0) }.map { values[$0] }), kind: kind, bible: bible)
        // Unresolved records are named by source position, which shifts by the dropped
        // entries before them.
        let order = records.filter { $0.id != id }.map { record in
            record.reference?.id ?? "unresolved:\(record.sourceIndex - dropped.count(where: { $0 < record.sourceIndex }))"
        }
        result.reorder(ids: order)
        return result
    }

    private static func reference(in raw: StoredValue) -> LibraryReference? {
        guard case .object(let fields) = raw, let book = fields["bookAbbr"]?.string,
              let chapter = fields["chapter"]?.integer, let verse = fields["verse"]?.integer else { return nil }
        return LibraryReference(bookAbbr: book, chapter: chapter, verse: verse)
    }
}
