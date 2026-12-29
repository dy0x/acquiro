import Foundation

/// A Chinese chapter whose verses are not paired with English verses by number, because the
/// Chinese and the KJV divide or number its text differently. Every English line in it is
/// "unavailable", whichever version is chosen and whether or not the KJV fills in.
///
/// Issue 179 replaces this with a hand-reviewed map from each Chinese verse to the KJV verses
/// that hold its text: a chapter then carries its map, and a Chinese verse with no counterpart
/// stays unavailable.
public struct DivergentChapter: Sendable, Hashable {
    public let book: BookID
    public let chapter: Int
    /// Why the chapter is on the list, for the record; the reader does not show it.
    public let reason: Reason

    public enum Reason: Sendable, Hashable {
        /// The two texts have different verse numbers in the chapter.
        case numbering
        /// The verse numbers match, but some verse with a number holds other text in the KJV:
        /// the text runs a verse off, or a verse is divided at another point.
        case content
    }

    init(_ book: BookID, _ chapter: Int, _ reason: Reason) {
        self.book = book
        self.chapter = chapter
        self.reason = reason
    }
}

extension EnglishBibles {
    /// The Deuterocanon chapters where the 1933 Chinese (`c1933s.txt`) and the KJV Apocrypha
    /// (`kjv-apocrypha.txt`) are not paired by verse number. The audit behind it, with what was
    /// found in each chapter and how it was checked, is
    /// docs/data-sources/deuterocanon-versification.md; `tool/deuterocanon_versification.py`
    /// regenerates the count comparison. A changed text needs it reviewed again.
    public static let divergentChapters: [DivergentChapter] = [
        // 1 Esdras: chapter 1 adds the Chronicles and Kings parallel (107 verses against 58);
        // chapter 2 is the print's note alone; 3 and 4 join verses; 5 stops at verse 6.
        .init(.book1Esd, 1, .numbering), .init(.book1Esd, 2, .numbering), .init(.book1Esd, 3, .numbering),
        .init(.book1Esd, 4, .numbering), .init(.book1Esd, 5, .numbering),
        // 2 Esdras 7 has the missing fragment (140 verses against 70).
        .init(.book2Esd, 7, .numbering), .init(.book2Esd, 9, .numbering), .init(.book2Esd, 14, .numbering),
        .init(.book2Esd, 16, .numbering),
        .init(.tob, 11, .numbering),
        // Judith 15:14 is KJV 16:1, so 16:1-8 run a verse behind the KJV until 16:9.
        .init(.jdt, 15, .numbering), .init(.jdt, 16, .content),
        // The print numbers the Rest of Esther in six sections; the KJV has 10:4 to 16:24.
        .init(.addEsth, 1, .numbering), .init(.addEsth, 2, .numbering), .init(.addEsth, 3, .numbering),
        .init(.addEsth, 4, .numbering), .init(.addEsth, 5, .numbering), .init(.addEsth, 6, .numbering),
        .init(.sir, 1, .numbering), .init(.sir, 3, .numbering), .init(.sir, 10, .numbering),
        .init(.sir, 13, .numbering), .init(.sir, 17, .numbering), .init(.sir, 18, .numbering),
        .init(.sir, 19, .numbering), .init(.sir, 20, .numbering),
        // Sirach 21:20 and 21 hold KJV 21:21 and 20, the other way round.
        .init(.sir, 21, .content),
        .init(.sir, 22, .numbering), .init(.sir, 23, .numbering), .init(.sir, 24, .numbering),
        .init(.sir, 25, .numbering), .init(.sir, 28, .numbering), .init(.sir, 37, .numbering),
        .init(.sir, 41, .numbering),
        // Sirach 42:1 begins with KJV 41:23-24.
        .init(.sir, 42, .content),
        .init(.sir, 43, .numbering), .init(.sir, 44, .numbering), .init(.sir, 47, .numbering),
        // Bel 31 and 32 hold KJV 32 and 31, and 11-13 tell the story differently from the KJV.
        .init(.bel, 1, .content),
        // Prayer of Manasses 3-5 divide KJV 3-5 at other points.
        .init(.prMan, 1, .content),
        .init(.book1Macc, 1, .numbering), .init(.book1Macc, 3, .numbering), .init(.book1Macc, 4, .numbering),
        .init(.book1Macc, 6, .numbering), .init(.book1Macc, 9, .numbering), .init(.book1Macc, 10, .numbering),
        // 1 Maccabees 13:45-47 divide KJV 13:45-47 at other points.
        .init(.book1Macc, 13, .content),
        .init(.book1Macc, 15, .numbering),
        .init(.book2Macc, 1, .numbering), .init(.book2Macc, 2, .numbering),
    ]

    private static let divergent = Set(divergentChapters.map { ChapterKey(book: $0.book, chapter: $0.chapter) })

    /// Whether the chapter is in `divergentChapters`, so its verses are never paired by number.
    public static func isDivergent(book: BookID, chapter: Int) -> Bool {
        divergent.contains(ChapterKey(book: book, chapter: chapter))
    }

    public static func isDivergent(_ chapter: ChapterReference) -> Bool {
        isDivergent(book: chapter.book, chapter: chapter.number)
    }

    private struct ChapterKey: Hashable { let book: BookID; let chapter: Int }
}
