import Foundation
import BibleKit

/// A passage a typed reference points at: the top of a chapter, or one verse.
public enum PassageTarget: Sendable, Hashable {
    case chapter(ChapterReference)
    case verse(VerseReference)

    public var chapter: ChapterReference {
        switch self {
        case .chapter(let chapter): chapter
        case .verse(let verse): verse.chapter
        }
    }

    /// Nil for the top of a chapter.
    public var verse: Int? {
        if case .verse(let verse) = self { verse.number } else { nil }
    }

    /// The passage with the Chinese book name ("约翰福音 3:16", "约翰福音 3").
    public var title: String {
        let chapter = "\(chapter.book.metadata.chineseName) \(chapter.number)"
        return verse.map { "\(chapter):\($0)" } ?? chapter
    }

    /// Recognises `query` as a reference to a chapter or verse of `bible`: a book name or
    /// abbreviation, Chinese or English, then a chapter and optionally `:` or `：` and a verse.
    /// Case and spaces do not matter. Ranges, and places `bible` lacks, give nil.
    static func recognise(_ query: String, in bible: Bible) -> PassageTarget? {
        // Compatibility mapping turns `：` and full-width digits into ASCII.
        let pattern = /\s*(.+?)\s*([0-9]+)(?:\s*:\s*([0-9]+))?\s*/
        guard let match = query.precomposedStringWithCompatibilityMapping.wholeMatch(of: pattern),
              let book = bookNames[fold(match.output.1)],
              let chapterNumber = Int(match.output.2) else { return nil }
        guard let verseText = match.output.3 else {
            return bible.chapterReference(book: book, number: chapterNumber).map(Self.chapter)
        }
        return Int(verseText)
            .flatMap { bible.verseReference(book: book, chapter: chapterNumber, number: $0) }
            .map(Self.verse)
    }

    /// A book name as it is looked up: lowercased, without spaces or full stops.
    private static func fold(_ name: some StringProtocol) -> String {
        String(name.precomposedStringWithCompatibilityMapping.lowercased().filter { !$0.isWhitespace && $0 != "." })
    }

    /// Every name a book is recognised by, folded.
    private static let bookNames: [String: BookID] = {
        var names: [String: BookID] = [:]
        for book in BookID.allCases {
            let metadata = book.metadata
            let all = [metadata.chineseShortName, metadata.chineseName, metadata.englishName, book.rawValue]
                + book.alternativeNames
            for name in all {
                let key = fold(name)
                assert(names[key] == nil || names[key] == book, "\(name) names two books")
                names[key] = book
            }
        }
        return names
    }()
}
