import BibleKit

public extension ReaderPlace {
    init(_ page: ReaderPage) {
        switch page {
        case .title(let book): self.init(bookAbbr: book.rawValue, chapter: nil)
        case .chapter(let reference): self.init(bookAbbr: reference.book.rawValue, chapter: reference.number)
        }
    }

    var book: BookID? { BookID(rawValue: bookAbbr) }

    func sameChapter(as other: ReaderPlace) -> Bool { bookAbbr == other.bookAbbr && chapter == other.chapter }

    /// "罗马书 8", or the book name alone on a title page.
    var chineseTitle: String {
        let name = book?.metadata.chineseName ?? bookAbbr
        return chapter.map { "\(name) \($0)" } ?? name
    }

    /// "Romans 8", for accessibility labels and menu subtitles.
    var englishTitle: String {
        let name = book?.metadata.englishName ?? bookAbbr
        return chapter.map { "\(name) \($0)" } ?? name
    }

    /// The chip's book part: the CUV short name ("罗"), or the full name on a title page.
    var chipBook: String {
        guard let book else { return bookAbbr }
        return chapter == nil ? book.metadata.chineseName : book.metadata.chineseShortName
    }
}
