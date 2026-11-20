import Foundation
import BibleKit
import SettingsKit

/// No language or version is inferred from a stored reference or its original text.
public struct LibraryReference: Codable, Hashable, Sendable {
    public let bookAbbr: String
    public let chapter: Int
    public let verse: Int
    public var id: String { "\(bookAbbr):\(chapter):\(verse)" }
    public init(bookAbbr: String, chapter: Int, verse: Int) {
        self.bookAbbr = bookAbbr; self.chapter = chapter; self.verse = verse
    }
}
public struct LibraryRecord: Codable, Equatable, Sendable, Identifiable {
    public let sourceIndex: Int
    public let raw: StoredValue
    public let reference: LibraryReference?
    public let originalText: String?
    public let reason: UnresolvedReason?
    public var id: String { reference?.id ?? "unresolved:\(sourceIndex)" }
}
public struct ReferenceCollection: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case savedVerses, studyTabs }
    public let kind: Kind
    /// Includes duplicates and overflow in diagnostics, so no input record disappears.
    public private(set) var records: [LibraryRecord]
    public let source: StoredValue
    public let diagnostics: [StoredDiagnostic]
    let malformedJSON: Bool

    private init(kind: Kind, source: StoredValue, diagnostics: [StoredDiagnostic]) {
        self.kind = kind; self.source = source; self.diagnostics = diagnostics; records = []
        malformedJSON = true
    }
    public init(json: String, kind: Kind, bible: Bible? = nil) {
        let source: StoredValue
        do { source = try StoredValue(JSONSerialization.jsonObject(with: Data(json.utf8), options: [.fragmentsAllowed])) }
        catch {
            self.init(kind: kind, source: .string(json), diagnostics: [.init(field: kind.rawValue, reason: .malformedJSON, raw: .string(json))]); return
        }
        self.init(source: source, kind: kind, bible: bible)
    }
    public init(source: StoredValue, kind: Kind, bible: Bible? = nil) {
        self.kind = kind; self.source = source; malformedJSON = false
        guard case .array(let values) = source else {
            records = []; diagnostics = [.init(field: kind.rawValue, reason: .wrongType, raw: source)]; return
        }
        var result: [LibraryRecord] = [], issues: [StoredDiagnostic] = [], seen = Set<LibraryReference>()
        for (index, raw) in values.enumerated() {
            var reference: LibraryReference?, text: String?, reason: UnresolvedReason?
            if let parsed = Self.reference(in: raw, kind: kind), case .object(let fields) = raw {
                let (book, chapter, verse) = (parsed.bookAbbr, parsed.chapter, parsed.verse)
                text = fields["text"]?.string
                reference = parsed
                if let bookID = BookID(rawValue: book) {
                    if chapter <= 0 || verse <= 0 || chapter > bookID.canonicalChapterCount { reason = .invalidCoordinate }
                    else if let bible {
                        if bible.verseReference(book: bookID, chapter: chapter, number: verse) == nil { reason = .unavailableCoordinate }
                    } else { reason = .unvalidatedCoordinate }
                } else { reason = .unknownBook }
            } else { reason = .wrongType }
            if let reference, !seen.insert(reference).inserted {
                issues.append(.init(field: "\(index)", reason: .duplicate, raw: raw)); continue
            }
            if kind == .studyTabs && result.count >= 4 {
                issues.append(.init(field: "\(index)", reason: .limitExceeded, raw: raw)); continue
            }
            result.append(.init(sourceIndex: index, raw: raw, reference: reference, originalText: text, reason: reason))
        }
        records = result; diagnostics = issues
    }
    /// The entry's reference when it is a well-formed record of `kind`: saved verses also
    /// need their text. Anything else loads as an unresolved record.
    static func reference(in raw: StoredValue, kind: Kind) -> LibraryReference? {
        guard case .object(let fields) = raw, let book = fields["bookAbbr"]?.string,
              let chapter = fields["chapter"]?.integer, let verse = fields["verse"]?.integer,
              kind == .studyTabs || fields["text"]?.string != nil else { return nil }
        return LibraryReference(bookAbbr: book, chapter: chapter, verse: verse)
    }
    /// Reorder by stable IDs; invalid permutations leave the collection unchanged.
    public mutating func reorder(ids: [String]) {
        guard ids.count == records.count, Set(ids) == Set(records.map(\.id)) else { return }
        let byID = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
        records = ids.compactMap { byID[$0] }
    }
}

public struct SearchHistory: Codable, Equatable, Sendable {
    public let source: [String]
    public let entries: [String]
    public init(_ source: [String]) {
        self.source = source
        var seen = Set<[UInt16]>()
        entries = Array(source.compactMap { raw -> String? in
            let text = Self.trim(raw)
            guard !text.isEmpty, seen.insert(Array(Self.fold(text).utf16)).inserted else { return nil }
            return text
        }.prefix(20))
    }
    /// Dart's locale-independent lowercase and quote folding, without accent folding.
    public static func fold(_ text: String) -> String {
        text.lowercased().unicodeScalars.map { scalar -> String in
            switch scalar {
            case "‘", "’", "ʼ": "'"
            case "“", "”": "\""
            default: String(scalar)
            }
        }.joined()
    }
    private static func trim(_ text: String) -> String {
        // Dart String.trim uses Unicode White_Space plus BOM.
        let spaces = CharacterSet(charactersIn: "\u{0009}"..."\u{000D}")
            .union(CharacterSet(charactersIn: "\u{0020}\u{0085}\u{00A0}\u{1680}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}"))
            .union(CharacterSet(charactersIn: "\u{2000}"..."\u{200A}"))
        return text.trimmingCharacters(in: spaces)
    }
    public func adding(_ query: String) -> Self { Self([query] + entries) }
    /// Without `query`, matched as `adding` matches duplicates (trimmed, case and quotes folded).
    public func removing(_ query: String) -> Self {
        let key = Self.fold(Self.trim(query))
        return Self(entries.filter { Self.fold($0) != key })
    }
}

public typealias UserDefaultsReferenceStore = UserDefaultsCodableStore<ReferenceCollection>
public typealias InMemoryReferenceStore = InMemoryCodableStore<ReferenceCollection>
public typealias UserDefaultsSearchHistoryStore = UserDefaultsCodableStore<SearchHistory>
public typealias InMemorySearchHistoryStore = InMemoryCodableStore<SearchHistory>

extension ReferenceCollection {
    private enum CodingKeys: String, CodingKey { case source, kind, order, malformedJSON }
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(Kind.self, forKey: .kind)
        let source = try container.decode(StoredValue.self, forKey: .source)
        if try container.decodeIfPresent(Bool.self, forKey: .malformedJSON) == true,
           case .string(let json) = source { self.init(json: json, kind: kind) }
        else { self.init(source: source, kind: kind) }
        reorder(ids: try container.decode([String].self, forKey: .order))
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(source, forKey: .source)
        try container.encode(kind, forKey: .kind)
        try container.encode(malformedJSON, forKey: .malformedJSON)
        try container.encode(records.map(\.id), forKey: .order)
    }
    /// Corpus resolution is transient. Loading revalidates structural fields and marks
    /// coordinates unvalidated until the caller supplies the currently selected Bible.
    public func resolving(using bible: Bible) -> Self {
        if malformedJSON { return self }
        var result = Self(source: source, kind: kind, bible: bible)
        result.reorder(ids: records.map(\.id))
        return result
    }
}
extension SearchHistory {
    public init(from decoder: any Decoder) throws {
        self.init(try decoder.singleValueContainer().decode([String].self))
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(source)
    }
}
