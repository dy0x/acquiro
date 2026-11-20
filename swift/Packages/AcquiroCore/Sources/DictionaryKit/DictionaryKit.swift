import Foundation
import CSQLite

func isHan(_ scalar: Unicode.Scalar) -> Bool {
    String(scalar).range(of: "^\\p{script=Han}$", options: .regularExpression) != nil
}

/// An exact, nonempty Han lookup query. No trimming or script conversion is implicit.
public struct ChineseWord: Hashable, Sendable {
    public let rawValue: String
    public init?(_ value: String) {
        guard !value.isEmpty, value.unicodeScalars.allSatisfy({ isHan($0) }) else { return nil }
        rawValue = value
    }
}

public struct DictionarySense: Decodable, Equatable, Sendable {
    public let reading: String
    public let glosses: [String]
}

public struct DictionaryFrequency: Decodable, Equatable, Sendable {
    public let source: String
    public let rank: Int?
    public let listSize: Int?
    public let displayValue: String
}

public struct DictionaryEntry: Decodable, Equatable, Sendable {
    public let term: String
    /// Primary first, followed by alternatives in reference order (including overrides).
    public let senses: [DictionarySense]
    public let frequencies: [DictionaryFrequency]
    public var primary: DictionarySense { senses[0] }
    public var alternatives: ArraySlice<DictionarySense> { senses.dropFirst() }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        term = try c.decode(String.self, forKey: .term)
        senses = try c.decode([DictionarySense].self, forKey: .senses)
        frequencies = try c.decode([DictionaryFrequency].self, forKey: .frequencies)
        guard !term.isEmpty, !senses.isEmpty, senses.allSatisfy({ !$0.glosses.isEmpty }) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Empty dictionary entry"))
        }
    }
    private enum CodingKeys: String, CodingKey { case term, senses, frequencies }
}

public struct DictionaryMatch: Sendable {
    /// UTF-16 offsets, matching Flutter selection offsets. Includes trailing punctuation.
    public let range: Range<Int>
    public let entry: DictionaryEntry
}

public enum DictionaryError: Error { case invalidIndex, database(String) }

/// Owns a read-only connection. Actor isolation serializes SQLite statement lifetimes.
/// Opening reads only the schema version; dictionary pages are fetched on demand.
public actor ChineseDictionary {
    let connection: Connection
    public init(indexURL: URL) throws { connection = try Connection(indexURL) }

    public func lookup(_ term: ChineseWord) throws -> DictionaryEntry? {
        try connection.lookup(term.rawValue)
    }

    /// The token containing a UTF-16 tap offset, from `segments(in:)`; nil for unknown text.
    /// A tap on trailing punctuation selects the preceding token, as mergeLookupSegments does.
    public func longestMatch(in text: String, at index: Int) throws -> DictionaryMatch? {
        guard let token = try segments(in: text).first(where: { $0.range.contains(index) }),
              let entry = token.entry else { return nil }
        return DictionaryMatch(range: token.range, entry: entry)
    }

    /// Forward maximum matching over the whole text, as Dart's SegmentationService followed
    /// by mergeLookupSegments: each word takes the longest entry of up to six UTF-16 units,
    /// unknown characters stand alone, and punctuation joins the token before it.
    public func segments(in text: String) throws -> [LookupToken] {
        let scalars = Array(text.unicodeScalars)
        var tokens: [LookupToken] = []
        var i = 0, offset = 0
        while i < scalars.count {
            let scalar = scalars[i]
            if isLookupBreak(scalar) {
                let end = offset + scalar.utf16.count
                if let last = tokens.popLast() {
                    tokens.append(LookupToken(range: last.range.lowerBound..<end, wordRange: last.wordRange, entry: last.entry))
                } else {
                    tokens.append(LookupToken(range: offset..<end, wordRange: offset..<offset, entry: nil))
                }
                i += 1; offset = end; continue
            }
            var candidate = "", units = 0
            var found: (payload: Data, end: Int, length: Int)?
            for j in i..<scalars.count {
                units += scalars[j].utf16.count
                if units > 6 { break }
                candidate.unicodeScalars.append(scalars[j])
                if let payload = try connection.payload(candidate) { found = (payload, j + 1, units) }
            }
            if let found {
                let range = offset..<(offset + found.length)
                tokens.append(LookupToken(range: range, wordRange: range, entry: try Connection.decode(found.payload)))
                i = found.end; offset += found.length
            } else {
                let width = scalar.utf16.count
                // Dart's word pattern: a lone non-letter, non-digit keeps an empty word range.
                let isWord = scalar.properties.isAlphabetic || scalar.properties.numericType != nil
                tokens.append(LookupToken(range: offset..<(offset + width), wordRange: isWord ? offset..<(offset + width) : offset..<offset, entry: nil))
                i += 1; offset += width
            }
        }
        return tokens
    }
}

/// Dart's `[\p{P}\p{Z}\s]`: punctuation, separators and whitespace.
func isLookupBreak(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.properties.generalCategory {
    case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation,
         .initialPunctuation, .finalPunctuation, .otherPunctuation,
         .spaceSeparator, .lineSeparator, .paragraphSeparator: true
    default: scalar.properties.isWhitespace
    }
}

final class Connection {
    private var db: OpaquePointer?
    init(_ url: URL) throws {
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
            if let db { sqlite3_close(db) }; db = nil
            throw DictionaryError.invalidIndex
        }
        var valid = false
        defer { if !valid { sqlite3_close(db); db = nil } }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA user_version", -1, &stmt, nil) == SQLITE_OK else { throw DictionaryError.invalidIndex }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW, sqlite3_column_int(stmt, 0) == 1 else { throw DictionaryError.invalidIndex }
        valid = true
    }
    deinit { sqlite3_close(db) }
    func lookup(_ term: String) throws -> DictionaryEntry? {
        try payload(term).map(Connection.decode)
    }
    static func decode(_ payload: Data) throws -> DictionaryEntry {
        try JSONDecoder().decode(DictionaryEntry.self, from: payload)
    }
    /// The raw JSON for a term, so segmentation decodes only the longest match.
    func payload(_ term: String) throws -> Data? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT payload FROM entries WHERE term=?", -1, &stmt, nil) == SQLITE_OK else { throw error() }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_bind_text(stmt, 1, term, -1, transient) == SQLITE_OK else { throw error() }
        let result = sqlite3_step(stmt)
        if result == SQLITE_DONE { return nil }
        guard result == SQLITE_ROW, let bytes = sqlite3_column_text(stmt, 0) else { throw error() }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(stmt, 0)))
    }
    private func error() -> DictionaryError { .database(String(cString: sqlite3_errmsg(db))) }
}
