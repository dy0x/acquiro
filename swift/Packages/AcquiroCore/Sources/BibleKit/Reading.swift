import Foundation

extension BookID {
    /// Chapter count of the book in the bundled Chinese text: the shared 66-book canon, which
    /// every bundled version has, and the Deuterocanon as the 1933 edition divides it. Stored
    /// positions can be validated with it before any Bible has loaded.
    public var canonicalChapterCount: Int { Self.chapterCounts[Self.allCases.firstIndex(of: self)!] }

    /// The tag of the Chinese text this book is read in: the CUV, or for the Deuterocanon the
    /// 1933 edition.
    public var chineseTextTag: String { metadata.group == .deuterocanon ? "次经全书" : "和合本" }

    /// Tone-marked pinyin of the CUV name.
    public var pinyin: String { Self.pinyinTable[Self.allCases.firstIndex(of: self)!] }

    /// The passage picker's book filter: any name, the abbreviation or the VPL code contains the
    /// query, or the toneless pinyin contains the toneless query with spaces and apostrophes
    /// ignored.
    public func matches(search query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if query.isEmpty { return true }
        let meta = metadata
        let names = [meta.chineseName, meta.englishName, meta.latinName, meta.greekName, rawValue, meta.vplCode]
        if names.contains(where: { $0.lowercased().contains(query) }) { return true }
        func compact(_ text: String) -> String {
            String(text.folding(options: .diacriticInsensitive, locale: nil)
                .filter { !$0.isWhitespace && $0 != "'" })
        }
        return compact(pinyin).contains(compact(query))
    }

    private static let chapterCounts = [
        50, 40, 27, 36, 34, 24, 21, 4, 31, 24, 22, 25, 29, 36, 10, 13, 10, 42, 150, 31, 12, 8, 66, 52, 5, 48,
        12, 14, 3, 9, 1, 4, 7, 3, 3, 3, 2, 14, 4,
        5, 16, 14, 16, 6, 19, 51, 6, 1, 1, 1, 1, 16, 15,
        28, 16, 24, 21, 28, 16, 16, 13, 6, 6, 4, 4, 5, 3, 6, 4, 3,
        1, 13, 5, 5, 3, 5, 1, 1, 1, 22,
    ]

    private static let pinyinTable = [
        "chuàngshìjì",
        "chū'āijíjì",
        "lìwèijì",
        "mínshùjì",
        "shēnmìngjì",
        "yuēshūyàjì",
        "shìshījì",
        "lùdéjì",
        "sāmǔ'ěrjì shàng",
        "sāmǔ'ěrjì xià",
        "lièwángjì shàng",
        "lièwángjì xià",
        "lìdàizhì shàng",
        "lìdàizhì xià",
        "yǐsīlājì",
        "níxīmǐjì",
        "yǐsītiějì",
        "yuēbójì",
        "shīpiān",
        "zhēnyán",
        "chuándàoshū",
        "yǎgē",
        "yǐsàiyàshū",
        "yēlìmǐshū",
        "yēlìmǐ āigē",
        "yǐxījiéshū",
        "dànyǐlǐshū",
        "héxī'āshū",
        "yuē'ěrshū",
        "āmósīshū",
        "ébādǐyàshū",
        "yuēnáshū",
        "míjiāshū",
        "nàhóngshū",
        "hābāgǔshū",
        "xīfānyǎshū",
        "hāgāishū",
        "sājiālìyàshū",
        "mǎlājīshū",
        "yǐsīlā xùbiān shàngjuàn",
        "yǐsīlā xùbiān xiàjuàn",
        "duōbǐzhuàn",
        "yóudīzhuàn",
        "yǐsītiě bǔbiān",
        "suǒluómén zhìxùn",
        "biànxīlā zhìxùn",
        "bālùshū",
        "sāntónggē",
        "sūsānázhuàn",
        "bǐlè yǔ dàlóng",
        "mǎnáxī dǎoyán",
        "mǎkābǐzhuàn shàngjuàn",
        "mǎkābǐzhuàn xiàjuàn",
        "mǎtài fúyīn",
        "mǎkě fúyīn",
        "lùjiā fúyīn",
        "yuēhàn fúyīn",
        "shǐtú xíngzhuàn",
        "luómǎshū",
        "gēlínduō qiánshū",
        "gēlínduō hòushū",
        "jiālātàishū",
        "yǐfúsuǒshū",
        "féilìbǐshū",
        "gēluóxīshū",
        "tiěsāluóníjiā qiánshū",
        "tiěsāluóníjiā hòushū",
        "tímótài qiánshū",
        "tímótài hòushū",
        "tíduōshū",
        "féilìménshū",
        "xībóláishū",
        "yǎgèshū",
        "bǐdé qiánshū",
        "bǐdé hòushū",
        "yuēhàn yīshū",
        "yuēhàn èrshū",
        "yuēhàn sānshū",
        "yóudàshū",
        "qǐshìlù",
    ]
}

public enum ReaderPage: Hashable, Sendable {
    case title(BookID)
    case chapter(ChapterReference)

    public var book: BookID {
        switch self {
        case .title(let book): book
        case .chapter(let reference): reference.book
        }
    }
}

/// Every reader page of a Bible in reading order, with constant-time neighbours.
public struct ReadingSequence: Sendable {
    public let pages: [ReaderPage]
    private let indices: [ReaderPage: Int]

    public init(_ bible: Bible) {
        pages = bible.books.flatMap { book in
            [ReaderPage.title(book.id)] + book.chapters.map { .chapter($0.reference) }
        }
        indices = Dictionary(uniqueKeysWithValues: pages.enumerated().map { ($1, $0) })
    }

    public func index(of page: ReaderPage) -> Int? { indices[page] }

    public func page(before page: ReaderPage) -> ReaderPage? {
        guard let index = indices[page], index > 0 else { return nil }
        return pages[index - 1]
    }

    public func page(after page: ReaderPage) -> ReaderPage? {
        guard let index = indices[page], index + 1 < pages.count else { return nil }
        return pages[index + 1]
    }
}
