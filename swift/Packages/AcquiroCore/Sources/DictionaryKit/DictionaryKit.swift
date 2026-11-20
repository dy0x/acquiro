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
    private let connection: Connection
    public init(indexURL: URL) throws { connection = try Connection(indexURL) }

    public func lookup(_ term: ChineseWord) throws -> DictionaryEntry? {
        try connection.lookup(term.rawValue)
    }

    /// Forward maximum matching, then the token containing the tap; never search backwards.
    /// A tap on trailing punctuation selects the preceding token, as mergeLookupSegments does.
    public func longestMatch(in text: String, at index: Int) throws -> DictionaryMatch? {
        let scalars = Array(text.unicodeScalars)
        let total = text.utf16.count
        guard index >= 0, index < total else { return nil }
        var i = 0, offset = 0
        var previous: DictionaryMatch?
        func isBreak(_ scalar: Unicode.Scalar) -> Bool {
            CharacterSet.punctuationCharacters.contains(scalar) || CharacterSet.whitespacesAndNewlines.contains(scalar) || CharacterSet(charactersIn: "\u{2028}\u{2029}").contains(scalar)
        }
        while i < scalars.count {
            let scalar = scalars[i]
            let width = scalar.utf16.count
            if isBreak(scalar) {
                // Consume the whole punctuation run so every tap in the merged token gets one range.
                var runEnd = offset, next = i
                while next < scalars.count, isBreak(scalars[next]) { runEnd += scalars[next].utf16.count; next += 1 }
                if let p = previous { previous = DictionaryMatch(range: p.range.lowerBound..<runEnd, entry: p.entry) }
                if index < runEnd { return previous }
                offset = runEnd; i = next; continue
            }
            if let p = previous, p.range.contains(index) { return p }
            var candidate = "", units = 0
            var found: (DictionaryEntry, Int, Int)?
            for j in i..<scalars.count {
                units += scalars[j].utf16.count
                if units > 6 { break }
                candidate.unicodeScalars.append(scalars[j])
                if let entry = try connection.lookup(candidate) { found = (entry, j + 1, units) }
            }
            if let (entry, end, length) = found {
                previous = DictionaryMatch(range: offset..<(offset + length), entry: entry)
                i = end; offset += length
            } else {
                previous = nil
                if index < offset + width { return nil }
                i += 1; offset += width
            }
        }
        return previous.flatMap { $0.range.contains(index) ? $0 : nil }
    }
}

private final class Connection {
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
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT payload FROM entries WHERE term=?", -1, &stmt, nil) == SQLITE_OK else { throw error() }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_bind_text(stmt, 1, term, -1, transient) == SQLITE_OK else { throw error() }
        let result = sqlite3_step(stmt)
        if result == SQLITE_DONE { return nil }
        guard result == SQLITE_ROW, let bytes = sqlite3_column_text(stmt, 0) else { throw error() }
        return try JSONDecoder().decode(DictionaryEntry.self, from: Data(bytes: bytes, count: Int(sqlite3_column_bytes(stmt, 0))))
    }
    private func error() -> DictionaryError { .database(String(cString: sqlite3_errmsg(db))) }
}
