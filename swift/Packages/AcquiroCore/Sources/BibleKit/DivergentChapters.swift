import Foundation

/// A KJV verse by the KJV's own numbers, in the book of the Chinese verse it is mapped from.
public struct KJVVerseNumber: Hashable, Sendable, Comparable {
    public let chapter: Int
    public let verse: Int
    public static func < (a: Self, b: Self) -> Bool { (a.chapter, a.verse) < (b.chapter, b.verse) }
}

/// KJV verses from `from` to `to`, inclusive, in the KJV's order. It may cross a chapter.
public struct KJVSpan: Hashable, Sendable {
    public let from: KJVVerseNumber
    public let to: KJVVerseNumber
}

/// Which English a Chinese verse is shown with.
public enum EnglishCounterpart: Hashable, Sendable {
    /// The English verse with the same book, chapter and number. Every verse outside
    /// `EnglishBibles.divergentChapters`, and every verse of one that its map does not name.
    case sameNumber
    /// These KJV verses, joined. Empty when the KJV has no verse that holds the Chinese text, so
    /// the line is "unavailable".
    case kjv([KJVSpan])
}

/// A Chinese Deuterocanon chapter whose verses do not all pair with the KJV by number, because
/// the Chinese and the KJV divide or number its text differently, with the hand-reviewed map
/// from each of its Chinese verses to the KJV verses that hold the same text.
public struct DivergentChapter: Sendable, Hashable {
    public let book: BookID
    public let chapter: Int
    /// Why the chapter is on the list, for the record; the reader does not show it.
    public let reason: Reason
    /// The Chinese verses that do not pair by number, each with its KJV verses (none for a
    /// verse the KJV lacks). A verse not named pairs with the KJV verse of the same number.
    public let map: [Int: [KJVSpan]]

    public enum Reason: Sendable, Hashable {
        /// The two texts have different verse numbers in the chapter.
        case numbering
        /// The verse numbers match, but some verse holds other text in the KJV: the text runs
        /// a verse off, or a verse is divided at another point.
        case content
    }

    /// `map` is written as `;`-separated items, each Chinese verses `=` KJV verses:
    /// - `3=3-4`: Chinese 3 is KJV 3 to 4 of the same chapter; `1=41:23-42:1` crosses chapters.
    /// - `4=4+7`: Chinese 4 is KJV 4 and KJV 7, joined.
    /// - `1-6=2`: Chinese 1 to 6 are KJV 2 to 7, one each; `14=16:1` names another chapter.
    /// - `11=-` or `36-105=-`: no KJV verse holds the Chinese text.
    init(_ book: BookID, _ chapter: Int, _ reason: Reason, _ map: String = "") {
        self.book = book
        self.chapter = chapter
        self.reason = reason
        self.map = Self.parse(map, chapter: chapter)
    }

    static func parse(_ text: String, chapter: Int) -> [Int: [KJVSpan]] {
        func verse(_ text: Substring, defaultChapter: Int) -> KJVVerseNumber {
            let parts = text.split(separator: ":").map { Int($0)! }
            return parts.count == 2 ? KJVVerseNumber(chapter: parts[0], verse: parts[1])
                : KJVVerseNumber(chapter: defaultChapter, verse: parts[0])
        }
        func span(_ text: Substring) -> KJVSpan {
            let ends = text.split(separator: "-")
            let from = verse(ends[0], defaultChapter: chapter)
            let to = ends.count == 2 ? verse(ends[1], defaultChapter: from.chapter) : from
            precondition(from <= to, "Backward KJV span \(text)")
            return KJVSpan(from: from, to: to)
        }
        var map: [Int: [KJVSpan]] = [:]
        for item in text.split(separator: ";") {
            let sides = item.split(separator: "=").map { $0.trimmingCharacters(in: .whitespaces)[...] }
            precondition(sides.count == 2, "Malformed map item \(item)")
            let chinese = sides[0].split(separator: "-").map { Int($0)! }
            let first = chinese[0], last = chinese.count == 2 ? chinese[1] : chinese[0]
            func set(_ verse: Int, _ spans: [KJVSpan]) {
                precondition(map[verse] == nil, "Chinese verse \(verse) mapped twice")
                map[verse] = spans
            }
            if sides[1] == "-" {
                for verse in first...last { set(verse, []) }
            } else if first == last {
                set(first, sides[1].split(separator: "+").map(span))
            } else {
                let start = verse(sides[1], defaultChapter: chapter)
                for (offset, verse) in (first...last).enumerated() {
                    let kjv = KJVVerseNumber(chapter: start.chapter, verse: start.verse + offset)
                    set(verse, [KJVSpan(from: kjv, to: kjv)])
                }
            }
        }
        return map
    }
}

extension EnglishBibles {
    /// The Deuterocanon chapters where the 1933 Chinese (`c1933s.txt`) and the KJV Apocrypha
    /// (`kjv-apocrypha.txt`) do not all pair by verse number, each with its map. The audit and
    /// the review of each map are in docs/data-sources/deuterocanon-versification.md;
    /// `tool/deuterocanon_versification.py` regenerates the count comparison and checks the maps.
    /// A changed text needs them reviewed again.
    public static let divergentChapters: [DivergentChapter] = [
        // 1 Esdras 1 is 2 Chronicles 35-36 (1-50) and 2 Kings 23-24 (51-107), which FHL supplied
        // after the print's note; the KJV follows Chronicles, and 1:23-24 parallel 2 Kings
        // 23:25-27. 49-50 are the KJV's 2:1-5. 2 is the print's note alone.
        .init(.book1Esd, 1, .numbering, """
            3=3-4; 4=4-5; 11=-; 12=11; 13=12-13; 14=13-14; 15=15-16; 16=17-18; 17=19; 18=20-21; \
            19=22; 20=25; 21=26-27; 22=28-29; 23=30; 24=31-32; 25=32; 26=33; 27=33; 28=34; 29=35; \
            30=35-36; 31=37-38; 32-34=39; 35=42-43; 36=43-44; 37=45-46; 38=46; 39-42=47; \
            43=51-52; 44=52-53; 45=54; 46=55-56; 47=56-57; 48=57-58; 49=2:1-2; 50=2:3-5; \
            51-74=-; 75=23; 76=24; 77=24; 78-107=-
            """),
        .init(.book1Esd, 2, .numbering, "1=-"),
        .init(.book1Esd, 3, .numbering, "1=1-2"),
        .init(.book1Esd, 4, .numbering, "51=51-52"),
        .init(.book1Esd, 5, .numbering),
        // 2 Esdras 7:36-105 are the missing fragment, which the KJV lacks.
        .init(.book2Esd, 7, .numbering, "36-105=-; 106-140=36"),
        .init(.book2Esd, 9, .numbering, "46=46-47"),
        .init(.book2Esd, 14, .numbering, "2=2-3"),
        .init(.book2Esd, 16, .numbering, "30=30-31; 31-34=32; 47=47-48"),
        .init(.tob, 11, .numbering),
        .init(.jdt, 15, .numbering, "14=16:1"),
        .init(.jdt, 16, .content, "1-6=2; 7=8"),
        // The print's six sections of the Rest of Esther, in the KJV's 10:4-16:24.
        .init(.addEsth, 1, .numbering, "1-11=11:2; 12-17=12:1"),
        .init(.addEsth, 2, .numbering, "1-7=13:1"),
        .init(.addEsth, 3, .numbering, "1-11=13:8; 12-30=14:1"),
        .init(.addEsth, 4, .numbering, "1-10=15:1; 11=15:10; 12=15:11-12; 13-16=15:13"),
        .init(.addEsth, 5, .numbering, "1-24=16:1"),
        .init(.addEsth, 6, .numbering, "1-10=10:4; 11=11:1"),
        // Sirach: where the print lacks a verse of the KJV's longer text, the rest still pair by
        // number; where it joins verses, its verse holds several KJV verses.
        .init(.sir, 1, .numbering),
        .init(.sir, 3, .numbering),
        .init(.sir, 10, .numbering, "16=15-16; 32=31"),
        .init(.sir, 13, .numbering),
        .init(.sir, 17, .numbering, "4=4+7"),
        .init(.sir, 18, .numbering),
        .init(.sir, 19, .numbering, "2=2-3"),
        .init(.sir, 20, .numbering),
        .init(.sir, 21, .content, "20=21; 21=20"),
        .init(.sir, 22, .numbering, "9-10=7"),
        .init(.sir, 23, .numbering),
        .init(.sir, 24, .numbering, "5=5-8"),
        .init(.sir, 25, .numbering, "7=7-8"),
        .init(.sir, 28, .numbering, "8=8-9"),
        .init(.sir, 37, .numbering, "20=20-21"),
        .init(.sir, 41, .numbering, "20=21; 21=20-21"),
        .init(.sir, 42, .content, "1=41:23-42:1"),
        .init(.sir, 43, .numbering, "6=6-7"),
        .init(.sir, 44, .numbering, "24=45:1"),
        .init(.sir, 47, .numbering, "24=24-25"),
        .init(.bel, 1, .content, "12-13=-; 31=32; 32=31"),
        .init(.prMan, 1, .content, "4=3; 5=4-5"),
        .init(.book1Macc, 1, .numbering, "5=5-6; 62=62-63; 63=64"),
        .init(.book1Macc, 3, .numbering, "47=47-48"),
        .init(.book1Macc, 4, .numbering, "3=3-4; 60=60-61"),
        .init(.book1Macc, 6, .numbering, "22=22-24"),
        .init(.book1Macc, 9, .numbering, "28=28-29"),
        .init(.book1Macc, 10, .numbering, "25=25-26"),
        .init(.book1Macc, 13, .content, "45=45-46; 46=47"),
        .init(.book1Macc, 15, .numbering, "11=11-12"),
        .init(.book2Macc, 1, .numbering, "20=20-21"),
        .init(.book2Macc, 2, .numbering, "30=30-31; 31=32"),
    ]

    private static let maps: [ChapterKey: [Int: [KJVSpan]]] = Dictionary(
        uniqueKeysWithValues: divergentChapters.map { (ChapterKey(book: $0.book, chapter: $0.chapter), $0.map) })

    /// The English a Chinese verse is shown with.
    public static func counterpart(book: BookID, chapter: Int, verse: Int) -> EnglishCounterpart {
        maps[ChapterKey(book: book, chapter: chapter)]?[verse].map(EnglishCounterpart.kjv) ?? .sameNumber
    }

    /// Whether the chapter is in `divergentChapters`.
    public static func isDivergent(book: BookID, chapter: Int) -> Bool {
        maps[ChapterKey(book: book, chapter: chapter)] != nil
    }

    private struct ChapterKey: Hashable { let book: BookID; let chapter: Int }
}
