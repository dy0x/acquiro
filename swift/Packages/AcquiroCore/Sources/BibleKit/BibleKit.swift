import Foundation

public struct BibleVersion: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let cuv = Self(rawValue: "cuv")
    public static let bsb = Self(rawValue: "bsb")
    public static let kjv = Self(rawValue: "kjv")
}

/// References are created only by a loaded Bible, after checking its contents.
public struct ChapterReference: Hashable, Sendable {
    public let book: BookID
    public let number: Int
    fileprivate init(book: BookID, number: Int) { self.book = book; self.number = number }
}

public struct VerseReference: Hashable, Sendable {
    public let chapter: ChapterReference
    public let number: Int
    fileprivate init(chapter: ChapterReference, number: Int) { self.chapter = chapter; self.number = number }
}

/// A verse by its book, chapter and verse numbers, unchecked against any Bible: a coordinate for
/// data that holds across versions, such as the verse maps, where a `VerseReference` (which only a
/// loaded Bible creates) cannot be made. `Bible.verseReference(_:)` checks one against a text.
public struct VerseLocation: Hashable, Sendable {
    public let book: BookID
    public let chapter: Int
    public let verse: Int
    public init(_ book: BookID, _ chapter: Int, _ verse: Int) { self.book = book; self.chapter = chapter; self.verse = verse }
    public init(_ reference: VerseReference) {
        self.init(reference.chapter.book, reference.chapter.number, reference.number)
    }
}

public struct Verse: Sendable {
    public let reference: VerseReference
    public let rawText: String
    public let text: String
}

public struct Chapter: Sendable {
    public let reference: ChapterReference
    public let verses: [Verse]
}

public struct Book: Sendable {
    public let id: BookID
    public let chapters: [Chapter]
    public var metadata: BookMetadata { id.metadata }
    public var chapterCount: Int { chapters.count }
}

public enum BibleError: Error, Sendable {
    case invalidUTF8
    case unknownBook(String)
    case invalidRecord(Int)
    case duplicateVerse(BookID, Int, Int)
    case missingChapter(BookID, Int)
}

/// Parser boundary record. Bible validates these before exposing domain values.
public struct ParsedVerse: Sendable {
    public let book: BookID
    public let chapter: Int
    public let number: Int
    public let rawText: String
    public let text: String
    public init(book: BookID, chapter: Int, number: Int, rawText: String, text: String) {
        self.book = book; self.chapter = chapter; self.number = number
        self.rawText = rawText; self.text = text
    }
}

public protocol BibleParser: Sendable {
    func parse(_ data: Data) throws -> [ParsedVerse]
}

/// A Bible holds only the books its text has, in canon order.
public struct Bible: Sendable {
    public let version: BibleVersion
    public let books: [Book]
    private let indices: [BookID: Int]

    public init(contentsOf url: URL, version: BibleVersion, parser: some BibleParser) throws {
        try self.init(data: Data(contentsOf: url), version: version, parser: parser)
    }

    public init(data: Data, version: BibleVersion, parser: some BibleParser) throws {
        try self.init(verses: parser.parse(data), version: version)
    }

    /// A Bible from parsed records, which may come from more than one file. With
    /// `fillingLeadingChapters`, a book whose text starts after chapter 1 holds the chapters
    /// before it empty, keeping its own numbers: the KJV's Rest of Esther starts at 10:4.
    public init(verses records: [ParsedVerse], version: BibleVersion, fillingLeadingChapters: Bool = false) throws {
        var grouped: [BookID: [Int: [Int: ParsedVerse]]] = [:]
        for record in records {
            guard record.chapter > 0, record.number > 0 else { throw BibleError.invalidRecord(record.number) }
            guard grouped[record.book]?[record.chapter]?[record.number] == nil else {
                throw BibleError.duplicateVerse(record.book, record.chapter, record.number)
            }
            grouped[record.book, default: [:]][record.chapter, default: [:]][record.number] = record
        }
        self.version = version
        books = try BookID.allCases.compactMap { id in
            guard let chapters = grouped[id], let last = chapters.keys.max() else { return nil }
            let first = fillingLeadingChapters ? chapters.keys.min()! : 1
            guard last - first + 1 == chapters.count else { throw BibleError.missingChapter(id, chapters.count) }
            return try Book(id: id, chapters: (1...last).map { number in
                guard let verses = chapters[number] ?? (number < first ? [:] : nil) else { throw BibleError.missingChapter(id, number) }
                let reference = ChapterReference(book: id, number: number)
                return Chapter(reference: reference, verses: verses.keys.sorted().map { verse in
                    let record = verses[verse]!
                    return Verse(reference: VerseReference(chapter: reference, number: verse),
                                 rawText: record.rawText, text: record.text)
                })
            })
        }
        indices = Dictionary(uniqueKeysWithValues: books.enumerated().map { ($1.id, $0) })
    }

    /// Nil when this Bible's text lacks the book.
    public func book(_ id: BookID) -> Book? { indices[id].map { books[$0] } }

    public func chapterReference(book id: BookID, number: Int) -> ChapterReference? {
        guard number > 0, let book = book(id), number <= book.chapterCount else { return nil }
        return ChapterReference(book: id, number: number)
    }

    public func verseReference(book: BookID, chapter: Int, number: Int) -> VerseReference? {
        guard let reference = chapterReference(book: book, number: chapter),
              self.chapter(reference)?.verses.contains(where: { $0.reference.number == number }) == true else { return nil }
        return VerseReference(chapter: reference, number: number)
    }

    /// A reference from another version may be absent in this version.
    public func chapter(_ reference: ChapterReference) -> Chapter? {
        guard let book = book(reference.book), reference.number <= book.chapterCount else { return nil }
        return book.chapters[reference.number - 1]
    }

    public func verse(_ reference: VerseReference) -> Verse? {
        chapter(reference.chapter)?.verses.first { $0.reference == reference }
    }

    /// The reference for `location`, or nil when this Bible lacks the verse.
    public func verseReference(_ location: VerseLocation) -> VerseReference? {
        verseReference(book: location.book, chapter: location.chapter, number: location.verse)
    }

    /// The verses from `from` to `to`, inclusive, in order across chapters of one book; nil unless
    /// both ends are in this Bible.
    public func verses(from: VerseLocation, to: VerseLocation) -> [Verse]? {
        precondition(from.book == to.book, "A span of verses stays in one book")
        guard let first = verseReference(from), let last = verseReference(to), let book = book(from.book) else { return nil }
        func order(_ reference: VerseReference) -> (Int, Int) { (reference.chapter.number, reference.number) }
        return book.chapters[(from.chapter - 1)...(to.chapter - 1)].flatMap(\.verses).filter {
            order(first) <= order($0.reference) && order($0.reference) <= order(last)
        }
    }

    public func previousChapter(before reference: ChapterReference) -> ChapterReference? {
        guard chapter(reference) != nil, let index = indices[reference.book] else { return nil }
        if reference.number > 1 { return chapterReference(book: reference.book, number: reference.number - 1) }
        guard index > 0 else { return nil }
        let previous = books[index - 1]
        return chapterReference(book: previous.id, number: previous.chapterCount)
    }

    public func nextChapter(after reference: ChapterReference) -> ChapterReference? {
        guard let book = book(reference.book), chapter(reference) != nil, let index = indices[reference.book] else { return nil }
        if reference.number < book.chapterCount {
            return chapterReference(book: reference.book, number: reference.number + 1)
        }
        guard index + 1 < books.count else { return nil }
        return chapterReference(book: books[index + 1].id, number: 1)
    }
}
