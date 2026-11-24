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

    var chineseTitle: String {
        let name = book?.metadata.chineseName ?? bookAbbr
        return chapter.map { "\(name) \($0)" } ?? name
    }

    var englishTitle: String {
        let name = book?.metadata.englishName ?? bookAbbr
        return chapter.map { "\(name) \($0)" } ?? name
    }

    var chipBook: String {
        guard let book else { return bookAbbr }
        return chapter == nil ? book.metadata.chineseName : book.metadata.chineseShortName
    }
}
