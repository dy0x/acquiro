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

    /// The collection without the record `id`, and what `restoring` needs to put it back;
    /// nil if there is no such record. Every stored copy of the same reference goes with it,
    /// so a duplicate cannot take its place. Unresolved entries always stay. Other records
    /// keep their order and are checked against `bible` when it is given.
    public func removing(id: String, bible: Bible? = nil) -> (collection: Self, removal: ReferenceRemoval)? {
        guard !malformedJSON, case .array(let values) = source,
              let position = records.firstIndex(where: { $0.id == id }),
              let reference = records[position].reference else { return nil }
        let dropped = values.indices.filter { Self.reference(in: values[$0], kind: kind) == reference }
        let kept = values.indices.filter { !dropped.contains($0) }
        let newIndex = Dictionary(uniqueKeysWithValues: kept.enumerated().map { ($1, $0) })
        let result = rebuilt(from: kept.map { values[$0] }, order: records.filter { $0.id != id }, newIndex: newIndex, bible: bible)
        return (result, ReferenceRemoval(id: id, position: position, entries: dropped.map { .init(index: $0, raw: values[$0]) }))
    }

    /// Puts back what `removing` took, at its old source positions and list place, on top
    /// of whatever the store holds now. Unchanged if the verse has been saved again since.
    public func restoring(_ removal: ReferenceRemoval, bible: Bible? = nil) -> Self {
        guard !malformedJSON, case .array(let values) = source,
              !records.contains(where: { $0.id == removal.id }) else { return self }
        var merged: [StoredValue] = [], newIndex: [Int: Int] = [:]
        var pending = removal.entries.sorted { $0.index < $1.index }[...], next = 0
        while next < values.count || !pending.isEmpty {
            if let entry = pending.first, entry.index <= merged.count || next == values.count {
                merged.append(entry.raw); pending.removeFirst()
            } else {
                newIndex[next] = merged.count; merged.append(values[next]); next += 1
            }
        }
        var result = rebuilt(from: merged, order: records, newIndex: newIndex, bible: bible)
        var order = result.records.map(\.id).filter { $0 != removal.id }
        // `rebuilt` kept the current order; the restored verse goes back to its old place.
        if result.records.contains(where: { $0.id == removal.id }) {
            order.insert(removal.id, at: min(removal.position, order.count))
            result.reorder(ids: order)
        }
        return result
    }

    /// A collection over `values`, in the order of `order` (records of this collection),
    /// whose source positions moved as `newIndex` says. Records not in `order` follow.
    private func rebuilt(from values: [StoredValue], order: [LibraryRecord], newIndex: [Int: Int], bible: Bible?) -> Self {
        var result = Self(source: .array(values), kind: kind, bible: bible)
        let named = order.compactMap { record in
            record.reference?.id ?? newIndex[record.sourceIndex].map { "unresolved:\($0)" }
        }
        let ids = Set(result.records.map(\.id))
        let ordered = named.filter(ids.contains)
        result.reorder(ids: ordered + result.records.map(\.id).filter { !ordered.contains($0) })
        return result
    }
}

/// What `ReferenceCollection.removing` took: the record's place in the list and every
/// source entry dropped with it, so an undo can put them back where they were.
public struct ReferenceRemoval: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        let index: Int
        let raw: StoredValue
    }
    public let id: String
    let position: Int
    let entries: [Entry]
}
