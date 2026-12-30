import Foundation

public struct CUVParser: BibleParser {
    public init() {}
    public func parse(_ data: Data) throws -> [ParsedVerse] {
        try parseLines(data, pattern: osisLine, book: { BookID(rawValue: $0) }, removesSpaces: true)
    }
}

/// Parses the KJV Apocrypha (`assets/data/kjv-apocrypha.txt`), in the line format of
/// `CUVS.txt` with English spacing. The Rest of Esther keeps the KJV's numbers, 10:4 to 16:24;
/// `Bible.kjv(text:apocrypha:)` loads it under them.
public struct KJVApocryphaParser: BibleParser {
    public init() {}
    public func parse(_ data: Data) throws -> [ParsedVerse] {
        try parseLines(data, pattern: osisLine, book: { BookID(rawValue: $0) }, removesSpaces: false)
    }
}

extension Bible {
    /// The KJV the app shows: Project Gutenberg's KJV (`kjv.txt`) with the Deuterocanon from the
    /// KJV Apocrypha (`kjv-apocrypha.txt`). The Rest of Esther's chapters before 10 are held
    /// empty, so its verses keep the KJV's own numbers.
    public static func kjv(text: URL, apocrypha: URL) throws -> Bible {
        try Bible(verses: KJVParser().parse(Data(contentsOf: text)) + KJVApocryphaParser().parse(Data(contentsOf: apocrypha)),
                  version: .kjv, fillingLeadingChapters: true)
    }
}

public struct BSBParser: BibleParser {
    public init() {}
    public func parse(_ data: Data) throws -> [ParsedVerse] {
        let names = Dictionary(uniqueKeysWithValues: BookID.allCases.map { ($0.metadata.englishName, $0) })
        return try parseLines(data, pattern: #"^(.+) (\d+):(\d+)\t(.+)$"#, book: { names[$0] ?? names[$0 + "s"] },
                              removesSpaces: false)
    }
}

/// `Gen.1:1 text`, with an OSIS book code.
private let osisLine = #"^([A-Za-z0-9]+)\.(\d+):(\d+)\s+(.+)$"#

private func parseLines(_ data: Data, pattern: String, book bookNamed: (String) -> BookID?,
                        removesSpaces: Bool) throws -> [ParsedVerse] {
    guard let source = String(data: data, encoding: .utf8) else { throw BibleError.invalidUTF8 }
    let regex = try NSRegularExpression(pattern: pattern)
    var result: [ParsedVerse] = []
    result.reserveCapacity(31_102)
    for (index, line) in source.split(whereSeparator: \.isNewline).enumerated() {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { continue }
        let name = ns.substring(with: match.range(at: 1))
        guard let book = bookNamed(name) else { throw BibleError.unknownBook(name) }
        guard let chapter = Int(ns.substring(with: match.range(at: 2))),
              let verse = Int(ns.substring(with: match.range(at: 3))) else { throw BibleError.invalidRecord(index + 1) }
        let raw = ns.substring(with: match.range(at: 4))
        result.append(ParsedVerse(book: book, chapter: chapter, number: verse, rawText: raw,
                                  text: removesSpaces ? raw.replacingOccurrences(of: " ", with: "") : raw))
    }
    return result
}
