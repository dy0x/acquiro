import Foundation

public struct CUVParser: BibleParser {
    public init() {}
    public func parse(_ data: Data) throws -> [ParsedVerse] {
        try parseLines(data, pattern: #"^([A-Za-z0-9]+)\.(\d+):(\d+)\s+(.+)$"#, compact: true)
    }
}

public struct BSBParser: BibleParser {
    public init() {}
    public func parse(_ data: Data) throws -> [ParsedVerse] {
        try parseLines(data, pattern: #"^(.+) (\d+):(\d+)\t(.+)$"#, compact: false)
    }
}

private func parseLines(_ data: Data, pattern: String, compact: Bool) throws -> [ParsedVerse] {
    guard let source = String(data: data, encoding: .utf8) else { throw BibleError.invalidUTF8 }
    // Compile once per file, not once per verse. Header lines intentionally do not match.
    let regex = try NSRegularExpression(pattern: pattern)
    let names = Dictionary(uniqueKeysWithValues: BookID.allCases.map { ($0.metadata.englishName, $0) })
    var result: [ParsedVerse] = []
    result.reserveCapacity(31_102)
    for (index, line) in source.split(whereSeparator: \.isNewline).enumerated() {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { continue }
        let name = ns.substring(with: match.range(at: 1))
        guard let book = compact ? BookID(rawValue: name) : (names[name] ?? names[name + "s"]) else {
            throw BibleError.unknownBook(name)
        }
        guard let chapter = Int(ns.substring(with: match.range(at: 2))),
              let verse = Int(ns.substring(with: match.range(at: 3))) else { throw BibleError.invalidRecord(index + 1) }
        let raw = ns.substring(with: match.range(at: 4))
        result.append(ParsedVerse(book: book, chapter: chapter, number: verse, rawText: raw,
                                  text: compact ? raw.replacingOccurrences(of: " ", with: "") : raw))
    }
    return result
}
