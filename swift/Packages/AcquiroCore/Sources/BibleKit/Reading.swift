import Foundation

extension BookID {
    /// Chapter count of the book in the bundled Chinese text: the shared 66-book canon, which
    /// every bundled version has, and the Deuterocanon as the 1933 edition divides it. Stored
    /// positions can be validated with it before any Bible has loaded.
    public var canonicalChapterCount: Int { Self.chapterCounts[Self.allCases.firstIndex(of: self)!] }

    /// The tag of the Chinese text this book is read in: the CUV, or for the Deuterocanon the
    /// 1933 edition.
    public var chineseTextTag: String { isDeuterocanon ? "次经全书" : "和合本" }

    /// Tone-marked pinyin of the CUV name.
    public var pinyin: String { Self.pinyinTable[Self.allCases.firstIndex(of: self)!] }

    /// The books the book list and passage picker offer, in canon order, filtered by `query`
    /// as `matches(search:)` does. Hiding the Deuterocanon only takes it out of these lists:
    /// a saved verse, study tab or place inside it still opens.
    public static func listed(showingDeuterocanon: Bool, matching query: String = "") -> [BookID] {
        allCases.filter { $0.isShown(showingDeuterocanon: showingDeuterocanon) && $0.matches(search: query) }
    }

    /// Whether the book is offered when the Deuterocanon is shown or hidden: every book of the
    /// 66, and the Deuterocanon only when it is shown.
    public func isShown(showingDeuterocanon: Bool) -> Bool { showingDeuterocanon || !isDeuterocanon }

    /// The passage picker's book filter: any name, an alternative name, the abbreviation or the
    /// VPL code contains the query, or the toneless pinyin contains the toneless query with spaces and apostrophes
    /// ignored.
    public func matches(search query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if query.isEmpty { return true }
        let meta = metadata
        let names = [meta.chineseName, meta.englishName, meta.latinName, meta.greekName, rawValue, meta.vplCode]
            + alternativeNames
        if names.contains(where: { $0.lowercased().contains(query) }) { return true }
        func compact(_ text: String) -> String {
            String(text.folding(options: .diacriticInsensitive, locale: nil)
                .filter { !$0.isWhitespace && $0 != "'" })
        }
        return compact(pinyin).contains(compact(query))
    }

    /// Other names the book goes by, in English and Chinese, beyond its metadata and OSIS code:
    /// abbreviations, Anglican, Catholic and Protestant titles. Only the Deuterocanon has them
    /// here; the 66 books' English abbreviations are in `PassageTarget`. None names another book,
    /// so `Ecc`, `Pr`, `Est` and `Sg`, which other books use, are left out.
    public var alternativeNames: [String] { Self.alternativeNameTable[self] ?? [] }

    private static let alternativeNameTable: [BookID: [String]] = [
        .book1Esd: ["1 Esdr", "以斯拉续编上"],
        .book2Esd: ["2 Esdr", "以斯拉续编下"],
        .tob: ["Tb", "Tobias", "多俾亚传"],
        .jdt: ["Jth", "Jdth", "友弟德传"],
        .addEsth: ["Additions to Esther", "Esther (Greek)", "Add Est"],
        .wis: ["Wisdom of Solomon", "Wisd", "Ws", "智慧篇"],
        .sir: ["Ecclesiasticus", "Ecclus", "Ben Sira", "德训篇"],
        .bar: ["Ba", "巴路克"],
        .sgThree: ["Song of Three", "Song of the Three Young Men", "Song of the Three Holy Children",
                   "Prayer of Azariah", "Pr Azar"],
        .sus: ["Su"],
        .bel: ["Bel and Dragon"],
        .prMan: ["Prayer of Manasseh", "Pr Manasseh"],
        .book1Macc: ["1 Mac", "1 Ma", "1 Mc", "马加比传上", "马加比传上卷", "马加比上", "马加比一书",
                     "玛喀比传上", "玛加伯上"],
        .book2Macc: ["2 Mac", "2 Ma", "2 Mc", "马加比传下", "马加比传下卷", "马加比下", "马加比二书",
                     "玛喀比传下", "玛加伯下"],
    ]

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
