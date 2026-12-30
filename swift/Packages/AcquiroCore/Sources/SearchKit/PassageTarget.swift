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
                + (englishAbbreviations[book] ?? []) + book.alternativeNames
            for name in all {
                let key = fold(name)
                assert(names[key] == nil || names[key] == book, "\(name) names two books")
                names[key] = book
            }
        }
        return names
    }()

    /// Common English abbreviations beyond the OSIS codes (`BookID.rawValue`). None of them is
    /// shared by two books, so `Jud`, which some lists use for Judges and others for Jude,
    /// is left out.
    private static let englishAbbreviations: [BookID: [String]] = [
        .gen: ["Ge", "Gn"], .exod: ["Ex", "Exo"], .lev: ["Le", "Lv"], .num: ["Nu", "Nm"],
        .deut: ["Dt", "De"], .josh: ["Jos"], .judg: ["Jdg", "Jg"], .ruth: ["Ru", "Rt"],
        .book1Sam: ["1 Sa", "1 Sm"], .book2Sam: ["2 Sa", "2 Sm"],
        .book1Kgs: ["1 Ki", "1 Kg"], .book2Kgs: ["2 Ki", "2 Kg"],
        .book1Chr: ["1 Ch", "1 Chron"], .book2Chr: ["2 Ch", "2 Chron"],
        .ezra: ["Ezr"], .neh: ["Ne"], .esth: ["Est", "Es"], .job: ["Jb"],
        .ps: ["Psa", "Psalm", "Pss"], .prov: ["Pr", "Pro", "Prv"], .eccl: ["Ecc", "Ec", "Qoh"],
        .song: ["Song of Songs", "SoS", "Sg"], .isa: ["Is"], .jer: ["Je", "Jr"], .lam: ["La"],
        .ezek: ["Eze", "Ezk"], .dan: ["Da", "Dn"], .hos: ["Ho"], .joel: ["Jl"], .amos: ["Am"],
        .obad: ["Ob"], .jonah: ["Jon", "Jnh"], .mic: ["Mi"], .nah: ["Na"], .hab: ["Hb"],
        .zeph: ["Zep", "Zp"], .hag: ["Hg"], .zech: ["Zec", "Zc"], .mal: ["Ml"],
        .matt: ["Mt", "Mat"], .mark: ["Mk", "Mr", "Mrk"], .luke: ["Lk", "Lu", "Luk"],
        .john: ["Jn", "Jhn", "Joh"], .acts: ["Ac", "Act"], .rom: ["Ro", "Rm"],
        .book1Cor: ["1 Co"], .book2Cor: ["2 Co"], .gal: ["Ga"], .eph: ["Ephes"],
        .phil: ["Php", "Pp"], .book1Thess: ["1 Th", "1 Thes"], .book2Thess: ["2 Th", "2 Thes"],
        .book1Tim: ["1 Ti"], .book2Tim: ["2 Ti"], .titus: ["Tit"], .phlm: ["Phm", "Philem"],
        .jas: ["Jm"], .book1Pet: ["1 Pe", "1 Pt"], .book2Pet: ["2 Pe", "2 Pt"],
        .book1John: ["1 Jn", "1 Jhn", "1 Jo"], .book2John: ["2 Jn", "2 Jhn", "2 Jo"],
        .book3John: ["3 Jn", "3 Jhn", "3 Jo"], .rev: ["Re", "Rv", "Revelations"],
    ]
}
