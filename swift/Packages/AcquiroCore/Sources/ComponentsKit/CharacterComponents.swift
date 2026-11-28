import Foundation

/// Parsing all 9,574 lines costs a few tens of milliseconds, so build it off the main
/// thread, or use ``CharacterComponentsStore``, which does.
public struct CharacterComponents: Sendable {
    public struct LoadError: Error, Equatable, Sendable {
        /// 1-based line of the file, or nil when the file could not be read at all.
        public let line: Int?

        public init(line: Int?) { self.line = line }
    }

    private struct Record: Sendable {
        let radical: Unicode.Scalar
        let parts: CharacterParts?
        let hasUnknownMarker: Bool
        let gloss: Gloss?
    }

    private struct Line: Decodable {
        let character: String
        let radical: String
        let decomposition: String
        let pinyin: [String]?
        let definition: String?
    }

    // Keyed by scalar, not String: Swift String equality folds compatibility ideographs
    // into their unified twins.
    private let records: [Unicode.Scalar: Record]

    /// The characters whose parts come from ``CharacterOverrides``, not the dictionary.
    /// Empty until ``applying(_:)`` is used.
    public let overridden: Set<Unicode.Scalar>

    private init(records: [Unicode.Scalar: Record], overridden: Set<Unicode.Scalar>) {
        self.records = records
        self.overridden = overridden
    }

    /// Parses the file's newline-delimited JSON. A malformed line, or a character or
    /// radical that is not exactly one scalar, rejects the whole file. A later record for the
    /// same character replaces an earlier one.
    public init(parsing source: Data) throws {
        var records: [Unicode.Scalar: Record] = [:]
        records.reserveCapacity(10_000)
        let decoder = JSONDecoder()
        var number = 0
        for piece in Self.lines(of: source) {
            number += 1
            if piece.allSatisfy({ $0 == 0x20 || $0 == 0x09 }) { continue }
            guard let line = try? decoder.decode(Line.self, from: piece),
                  let character = line.character.unicodeScalars.single,
                  let radical = line.radical.unicodeScalars.single
            else { throw LoadError(line: number) }
            records[character] = Record(
                radical: radical, parts: CharacterParts(radical: radical, ids: line.decomposition),
                hasUnknownMarker: line.decomposition.unicodeScalars.contains(Part.unknownScalar),
                gloss: Gloss(reading: line.pinyin?.joined(separator: ", "), meaning: line.definition))
        }
        self.records = records
        overridden = []
    }

    /// A copy with `overrides` laid over the parsed dictionary; this value is not changed.
    /// An override replaces the parts of a record only when that record exists and still has
    /// a `？`, so a dictionary that later supplies the part wins. An override whose sequence
    /// is not valid, or still has a `？`, is ignored, never half applied. The radical is always the dictionary's.
    public func applying(_ overrides: [CharacterOverrides.Entry]) -> CharacterComponents {
        var records = records
        var overridden = Set<Unicode.Scalar>()
        for entry in overrides {
            guard let record = records[entry.character], record.hasUnknownMarker,
                  let parts = CharacterParts(radical: record.radical, ids: entry.ids), !parts.isPartial
            else { continue }
            records[entry.character] = Record(radical: record.radical, parts: parts, hasUnknownMarker: false, gloss: record.gloss)
            overridden.insert(entry.character)
        }
        return CharacterComponents(records: records, overridden: overridden)
    }

    private static func lines(of data: Data) -> [Data.SubSequence] {
        var lines: [Data.SubSequence] = []
        var start = data.startIndex
        var index = start
        while index < data.endIndex {
            let byte = data[index]
            if byte == 0x0A || byte == 0x0D {
                lines.append(data[start..<index])
                if byte == 0x0D, data.index(after: index) < data.endIndex, data[data.index(after: index)] == 0x0A {
                    index = data.index(after: index)
                }
                start = data.index(after: index)
            }
            index = data.index(after: index)
        }
        if start < data.endIndex { lines.append(data[start..<data.endIndex]) }
        return lines
    }

    public init(contentsOf url: URL) throws {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { throw LoadError(line: nil) }
        try self.init(parsing: data)
    }

    public var recordCount: Int { records.count }

    /// The parts the source gives for a character. Nil when it has no record, or its
    /// decomposition is unknown, malformed or unsupported. Looked up exactly: a traditional
    /// form is never swapped for a simplified one.
    public func parts(for scalar: Unicode.Scalar) -> CharacterParts? { records[scalar]?.parts }

    /// The dictionary radical of any character that has a record, even one with no parts.
    public func radical(of scalar: Unicode.Scalar) -> Unicode.Scalar? { records[scalar]?.radical }

    /// The reading and meaning the source gives for a character, component or radical form.
    /// Nil when it has no record, or a record with neither.
    public func gloss(of scalar: Unicode.Scalar) -> Gloss? { records[scalar]?.gloss }

    public func breakdown(of character: HanCharacter) -> CharacterBreakdown {
        CharacterBreakdown(
            character: character, parts: parts(for: character.scalar), radical: radical(of: character.scalar),
            gloss: gloss(of:))
    }

    /// One breakdown for each Han character of a selected word, in order, repeats kept.
    public func breakdowns(forSelection text: String) -> [CharacterBreakdown] {
        HanCharacter.selected(in: text).map(breakdown(of:))
    }
}

private extension String.UnicodeScalarView {
    var single: Unicode.Scalar? { count == 1 ? first : nil }
}
