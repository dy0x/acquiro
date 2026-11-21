import Foundation

/// Version identity is extensible independently of file formats and domain types.
public struct BibleVersion: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let cuv = Self(rawValue: "cuv")
    public static let bsb = Self(rawValue: "bsb")
    /// The King James Version from Project Gutenberg (`assets/data/kjv.txt`). It is the
    /// Flutter app's default English text. Read it with ``KJVParser``; licence notes are in
    /// docs/licenses/kjv-text.md.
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
    case missingBook(BookID)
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

public struct Bible: Sendable {
    public let version: BibleVersion
    public let books: [Book]

    public init(contentsOf url: URL, version: BibleVersion, parser: some BibleParser) throws {
        try self.init(data: Data(contentsOf: url), version: version, parser: parser)
    }

    public init(data: Data, version: BibleVersion, parser: some BibleParser) throws {
        let records = try parser.parse(data)
        var grouped: [BookID: [Int: [Int: ParsedVerse]]] = [:]
        for record in records {
            guard record.chapter > 0, record.number > 0 else { throw BibleError.invalidRecord(record.number) }
            guard grouped[record.book]?[record.chapter]?[record.number] == nil else {
                throw BibleError.duplicateVerse(record.book, record.chapter, record.number)
            }
            grouped[record.book, default: [:]][record.chapter, default: [:]][record.number] = record
        }
        self.version = version
        books = try BookID.allCases.map { id in
            guard let chapters = grouped[id], let last = chapters.keys.max() else { throw BibleError.missingBook(id) }
            // Bound the range before iterating over untrusted input.
            guard last == chapters.count else { throw BibleError.missingChapter(id, chapters.count) }
            return try Book(id: id, chapters: (1...last).map { number in
                guard let verses = chapters[number] else { throw BibleError.missingChapter(id, number) }
                let reference = ChapterReference(book: id, number: number)
                return Chapter(reference: reference, verses: verses.keys.sorted().map { verse in
                    let record = verses[verse]!
                    return Verse(reference: VerseReference(chapter: reference, number: verse),
                                 rawText: record.rawText, text: record.text)
                })
            })
        }
    }

    public func book(_ id: BookID) -> Book { books[BookID.allCases.firstIndex(of: id)!] }

    public func chapterReference(book id: BookID, number: Int) -> ChapterReference? {
        guard number > 0, number <= book(id).chapterCount else { return nil }
        return ChapterReference(book: id, number: number)
    }

    public func verseReference(book: BookID, chapter: Int, number: Int) -> VerseReference? {
        guard let reference = chapterReference(book: book, number: chapter),
              self.chapter(reference)?.verses.contains(where: { $0.reference.number == number }) == true else { return nil }
        return VerseReference(chapter: reference, number: number)
    }

    /// A reference from another version may be absent in this version.
    public func chapter(_ reference: ChapterReference) -> Chapter? {
        guard reference.number <= book(reference.book).chapterCount else { return nil }
        return book(reference.book).chapters[reference.number - 1]
    }

    public func verse(_ reference: VerseReference) -> Verse? {
        chapter(reference.chapter)?.verses.first { $0.reference == reference }
    }

    public func previousChapter(before reference: ChapterReference) -> ChapterReference? {
        guard chapter(reference) != nil else { return nil }
        if reference.number > 1 { return chapterReference(book: reference.book, number: reference.number - 1) }
        let index = BookID.allCases.firstIndex(of: reference.book)!
        guard index > 0 else { return nil }
        let previous = books[index - 1]
        return chapterReference(book: previous.id, number: previous.chapterCount)
    }

    public func nextChapter(after reference: ChapterReference) -> ChapterReference? {
        guard chapter(reference) != nil else { return nil }
        if reference.number < book(reference.book).chapterCount {
            return chapterReference(book: reference.book, number: reference.number + 1)
        }
        let index = BookID.allCases.firstIndex(of: reference.book)! + 1
        guard index < books.count else { return nil }
        return chapterReference(book: books[index].id, number: 1)
    }
}

extension Chapter {
    /// Each verse of this chapter with the verse of the same number in `other`, as the Flutter
    /// reader pairs its reading text with an English version. Verses are matched by number
    /// only. A verse `other` lacks gets nil; a verse only `other` has is not shown, as when the
    /// CUV folds a KJV verse into the one before it.
    public func paired(with other: Chapter?) -> [(verse: Verse, counterpart: Verse?)] {
        var byNumber: [Int: Verse] = [:]
        for verse in other?.verses ?? [] where byNumber[verse.reference.number] == nil {
            byNumber[verse.reference.number] = verse
        }
        return verses.map { ($0, byNumber[$0.reference.number]) }
    }
}
