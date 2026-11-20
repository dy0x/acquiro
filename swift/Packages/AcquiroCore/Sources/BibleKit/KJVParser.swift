import Foundation

/// Parses the Project Gutenberg King James Version (`assets/data/kjv.txt`).
///
/// This is a port of the Flutter `KjvParser` (`lib/data/kjv_parser.dart`) that keeps its
/// behaviour, so both apps show the same verses, with one exception noted below:
///
/// - The file is hard-wrapped prose. A verse starts at a `chapter:verse` marker anywhere in a
///   line, not only at the start, and runs to the next marker. Wrapped lines and paragraph
///   continuations are joined with single spaces.
/// - Verses belong to the book whose title line (`The Book of Ruth`, `The First Book of Moses:
///   Called Genesis`) was seen last. Text before the first title, such as the table of
///   contents, is ignored. A title line that follows `Otherwise Called:` or `Commonly Called:`
///   is skipped.
/// - Parsing stops at the Project Gutenberg licence that follows Revelation.
/// - `rawText` equals `text`: the file has no markup to strip.
/// - A marker with no text after it produces no verse.
///
/// One deliberate difference from the Dart parser: the `***` rule and the `The New Testament of
/// the King James Bible` heading after Malachi are skipped. Dart treats them as verse text and
/// appends both to Malachi 4:6. Every other verse is identical to Dart's.
public struct KJVParser: BibleParser {
    public init() {}

    public func parse(_ data: Data) throws -> [ParsedVerse] {
        guard let source = String(validating: data, as: UTF8.self) else { throw BibleError.invalidUTF8 }
        var scanner = KJVScanner(units: Array(source.utf16))
        return scanner.run()
    }

    /// Dart's `String.trim` whitespace: Unicode White_Space plus U+FEFF.
    static func isTrimmable(_ u: UInt16) -> Bool {
        switch u {
        case 0x09...0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            true
        default:
            false
        }
    }

    /// Dart's RegExp `\s` (ECMAScript): like `isTrimmable` without U+0085.
    static func isRegexSpace(_ u: UInt16) -> Bool { u != 0x85 && isTrimmable(u) }

    /// Title lines, as they appear in the file, in canonical order.
    static let titles: [String: BookID] = {
        let pairs: [(String, BookID)] = [
            ("The First Book of Moses", .gen), ("The Second Book of Moses", .exod),
            ("The Third Book of Moses", .lev), ("The Fourth Book of Moses", .num),
            ("The Fifth Book of Moses", .deut), ("The Book of Joshua", .josh),
            ("The Book of Judges", .judg), ("The Book of Ruth", .ruth),
            ("The First Book of Samuel", .book1Sam), ("The Second Book of Samuel", .book2Sam),
            ("The First Book of the Kings", .book1Kgs), ("The Second Book of the Kings", .book2Kgs),
            ("The First Book of the Chronicles", .book1Chr), ("The Second Book of the Chronicles", .book2Chr),
            ("Ezra", .ezra), ("The Book of Nehemiah", .neh), ("The Book of Esther", .esth),
            ("The Book of Job", .job), ("The Book of Psalms", .ps), ("The Proverbs", .prov),
            ("Ecclesiastes", .eccl), ("The Song of Solomon", .song),
            ("The Book of the Prophet Isaiah", .isa), ("The Book of the Prophet Jeremiah", .jer),
            ("The Lamentations of Jeremiah", .lam), ("The Book of the Prophet Ezekiel", .ezek),
            ("The Book of Daniel", .dan), ("Hosea", .hos), ("Joel", .joel), ("Amos", .amos),
            ("Obadiah", .obad), ("Jonah", .jonah), ("Micah", .mic), ("Nahum", .nah),
            ("Habakkuk", .hab), ("Zephaniah", .zeph), ("Haggai", .hag), ("Zechariah", .zech),
            ("Malachi", .mal),
            ("The Gospel According to Saint Matthew", .matt), ("The Gospel According to Saint Mark", .mark),
            ("The Gospel According to Saint Luke", .luke), ("The Gospel According to Saint John", .john),
            ("The Acts of the Apostles", .acts),
            ("The Epistle of Paul the Apostle to the Romans", .rom),
            ("The First Epistle of Paul the Apostle to the Corinthians", .book1Cor),
            ("The Second Epistle of Paul the Apostle to the Corinthians", .book2Cor),
            ("The Epistle of Paul the Apostle to the Galatians", .gal),
            ("The Epistle of Paul the Apostle to the Ephesians", .eph),
            ("The Epistle of Paul the Apostle to the Philippians", .phil),
            ("The Epistle of Paul the Apostle to the Colossians", .col),
            ("The First Epistle of Paul the Apostle to the Thessalonians", .book1Thess),
            ("The Second Epistle of Paul the Apostle to the Thessalonians", .book2Thess),
            ("The First Epistle of Paul the Apostle to Timothy", .book1Tim),
            ("The Second Epistle of Paul the Apostle to Timothy", .book2Tim),
            ("The Epistle of Paul the Apostle to Titus", .titus),
            ("The Epistle of Paul the Apostle to Philemon", .phlm),
            ("The Epistle of Paul the Apostle to the Hebrews", .heb),
            ("The General Epistle of James", .jas),
            ("The First Epistle General of Peter", .book1Pet), ("The Second General Epistle of Peter", .book2Pet),
            ("The First Epistle General of John", .book1John), ("The Second Epistle General of John", .book2John),
            ("The Third Epistle General of John", .book3John), ("The General Epistle of Jude", .jude),
            ("The Revelation of Saint John the Divine", .rev),
        ]
        return Dictionary(uniqueKeysWithValues: pairs)
    }()
}

/// One pass over the file's UTF-16 code units, the same units Dart's string and regex
/// operations index, so trimming and marker matching agree exactly.
private struct KJVScanner {
    let units: [UInt16]
    var result: [ParsedVerse] = []
    var book: BookID?
    var chapter: Int?
    var verse: Int?
    var buffer: [UInt16] = []

    private static let endMarker = Array("*** END OF THE PROJECT GUTENBERG".utf16)
    private static let alternateTitles = [Array("Otherwise Called:".utf16), Array("Commonly Called:".utf16)]
    private static let longestTitle = KJVParser.titles.keys.map(\.utf16.count).max() ?? 0

    init(units: [UInt16]) {
        self.units = units
        result.reserveCapacity(31_102)
    }

    mutating func run() -> [ParsedVerse] {
        var start = 0
        // A leading byte order mark is dropped, as the Dart parser does.
        if units.first == 0xFEFF { start = 1 }
        var skipAlternateTitle = false
        var lineStart = start
        while lineStart <= units.count {
            var lineEnd = lineStart
            while lineEnd < units.count, units[lineEnd] != 0x0A { lineEnd += 1 }
            var from = lineStart, to = lineEnd
            while from < to, KJVParser.isTrimmable(units[from]) { from += 1 }
            while to > from, KJVParser.isTrimmable(units[to - 1]) { to -= 1 }
            lineStart = lineEnd + 1
            if from == to { continue }
            let line = units[from..<to]
            if line.starts(with: Self.endMarker) { break }
            if skipAlternateTitle { skipAlternateTitle = false; continue }
            if Self.alternateTitles.contains(where: { Array(line) == $0 }) {
                skipAlternateTitle = true
                continue
            }
            if Self.isSectionBreak(line) { continue }
            if let title = title(of: line) {
                flush()
                book = title
                chapter = nil
                verse = nil
                continue
            }
            process(line)
        }
        flush()
        return result
    }

    /// The `***` rule and the testament headings between books are not verse text.
    private static func isSectionBreak(_ line: ArraySlice<UInt16>) -> Bool {
        sectionBreaks.contains(where: { Array(line) == $0 })
    }

    private static let sectionBreaks = ["***", "The Old Testament of the King James Version of the Bible",
                                        "The Old Testament of the King James Bible",
                                        "The New Testament of the King James Bible"].map { Array($0.utf16) }

    /// A line is a title when it equals one, or when the text before its first colon does.
    private func title(of line: ArraySlice<UInt16>) -> BookID? {
        let end = line.firstIndex(of: 0x3A) ?? line.endIndex
        guard end - line.startIndex <= Self.longestTitle else { return nil }
        return KJVParser.titles[String(decoding: line[line.startIndex..<end], as: UTF16.self)]
    }

    private mutating func flush() {
        guard let book, let chapter, let verse else { return }
        var from = 0, to = buffer.count
        while from < to, KJVParser.isTrimmable(buffer[from]) { from += 1 }
        while to > from, KJVParser.isTrimmable(buffer[to - 1]) { to -= 1 }
        if from == to { return }
        let text = String(decoding: buffer[from..<to], as: UTF16.self)
        result.append(ParsedVerse(book: book, chapter: chapter, number: verse, rawText: text, text: text))
        buffer.removeAll(keepingCapacity: true)
    }

    private mutating func append(_ piece: ArraySlice<UInt16>) {
        var from = piece.startIndex, to = piece.endIndex
        while from < to, KJVParser.isTrimmable(units[from]) { from += 1 }
        while to > from, KJVParser.isTrimmable(units[to - 1]) { to -= 1 }
        if from == to { return }
        if !buffer.isEmpty { buffer.append(0x20) }
        buffer.append(contentsOf: units[from..<to])
    }

    /// Splits a line on `chapter:verse` markers, like `(\d+):(\d+)(?:\s+|$)` with ASCII digits.
    private mutating func process(_ line: ArraySlice<UInt16>) {
        guard book != nil else { return }
        var position = line.startIndex
        var index = line.startIndex
        while index < line.endIndex {
            guard let marker = marker(in: line, at: index) else { index += 1; continue }
            if index > position, verse != nil { append(units[position..<index]) }
            flush()
            chapter = marker.chapter
            verse = marker.verse
            position = marker.end
            index = marker.end
        }
        if verse != nil, position < line.endIndex { append(units[position..<line.endIndex]) }
    }

    private func marker(in line: ArraySlice<UInt16>, at start: Int) -> (chapter: Int, verse: Int, end: Int)? {
        func digits(from: Int) -> (value: Int, end: Int)? {
            var end = from, value = 0
            while end < line.endIndex, (0x30...0x39).contains(units[end]) {
                // Saturate rather than trap on absurdly long digit runs; Bible rejects the record.
                value = value > Int.max / 20 ? Int.max / 10 : value * 10 + Int(units[end] - 0x30)
                end += 1
            }
            return end == from ? nil : (value, end)
        }
        guard let chapter = digits(from: start), chapter.end < line.endIndex, units[chapter.end] == 0x3A,
              let verse = digits(from: chapter.end + 1) else { return nil }
        var end = verse.end
        if end == line.endIndex { return (chapter.value, verse.value, end) }
        guard KJVParser.isRegexSpace(units[end]) else { return nil }
        while end < line.endIndex, KJVParser.isRegexSpace(units[end]) { end += 1 }
        return (chapter.value, verse.value, end)
    }
}
