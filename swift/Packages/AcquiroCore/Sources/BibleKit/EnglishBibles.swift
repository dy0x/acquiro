import Foundation

public struct EnglishLine: Sendable {
    init(verses: [Verse], version: BibleVersion, isFallback: Bool, isRenumbered: Bool) {
        precondition(!verses.isEmpty, "An English line shows at least one verse")
        self.verses = verses; self.version = version; self.isFallback = isFallback; self.isRenumbered = isRenumbered
    }

    /// The verses the line shows, one or more. For a fallback line these are the fallback's.
    public let verses: [Verse]
    /// The text `verses` are from. For a fallback line this is the fallback's version, not the
    /// version the reader chose.
    public let version: BibleVersion
    public let isFallback: Bool
    /// Whether the verses are not the one English verse with the Chinese verse's number, as in a
    /// mapped Deuterocanon verse. Such a line names each verse's KJV number in its text.
    public let isRenumbered: Bool

    /// The verses' text. A renumbered line puts each verse's KJV chapter and verse before it
    /// ("16:2 And Judith said, …"), so the reader can see which KJV verses they are.
    public var text: String {
        guard isRenumbered else { return verses[0].text }
        return verses.map { "\($0.reference.chapter.number):\($0.reference.number) \($0.text)" }
            .joined(separator: " ")
    }
}

public struct EnglishBibles: Sendable {
    public let chosen: Bible
    public let fallback: Bible?

    /// A fallback of the same version as `chosen` adds nothing and is dropped.
    public init(chosen: Bible, fallback: Bible? = nil) {
        self.chosen = chosen
        self.fallback = fallback.flatMap { $0.version == chosen.version ? nil : $0 }
    }

    /// CUV verses that are never filled in from the fallback, because the CUV divides the
    /// text differently from the KJV, so the KJV verse with the same number is other text:
    /// - Mark 9:44 is the second half of KJV 9:43; KJV 9:44 is "Where their worm dieth not…".
    /// - Mark 9:46 is the second half of KJV 9:45; KJV 9:46 is "Where their worm dieth not…".
    /// - Romans 16:24 is the Erastus greeting, the second half of KJV 16:23; KJV 16:24 is
    ///   "The grace of our Lord Jesus Christ be with you all. Amen."
    /// The BSB, which follows the same critical text as the CUV, has this content inside Mark
    /// 9:43, 9:45 and Romans 16:23. Pairing is by verse number, so showing the KJV here would put
    /// the wrong English under the Chinese; these keep the "unavailable" line instead. This list
    /// was reviewed by hand against `CUVS.txt`, `kjv.txt` and `bsb.txt`; a new fallback version
    /// or a changed text needs it reviewed again.
    public static let versificationMismatches: [VerseLocation] = [
        VerseLocation(.mark, 9, 44), VerseLocation(.mark, 9, 46), VerseLocation(.rom, 16, 24),
    ]

    private static func isMismatch(_ verse: VerseLocation) -> Bool { versificationMismatches.contains(verse) }

    /// Each verse of `chinese` with its English line (see `line(for:)`).
    public func pairs(for chinese: Chapter) -> [(verse: Verse, line: EnglishLine?)] {
        chinese.verses.map { ($0, line(for: VerseLocation($0.reference))) }
    }

    /// The English line for a Chinese verse, or nil for "unavailable".
    ///
    /// A verse that pairs by number (`EnglishCounterpart.sameNumber`) shows the chosen version's
    /// verse of the same number; only a verse it lacks takes the fallback's, except those in
    /// `versificationMismatches`. A mapped Deuterocanon verse shows the KJV verses its map names,
    /// from the chosen version when that is the KJV, or else from the fallback when that is; a
    /// verse whose map names none, or whose KJV verses are missing, gets nil.
    public func line(for chinese: VerseLocation) -> EnglishLine? {
        switch Self.counterpart(for: chinese) {
        case .sameNumber:
            if let verse = chosen.verseReference(chinese).flatMap(chosen.verse) {
                return EnglishLine(verses: [verse], version: chosen.version, isFallback: false, isRenumbered: false)
            }
            guard let fallback, !Self.isMismatch(chinese),
                  let verse = fallback.verseReference(chinese).flatMap(fallback.verse) else { return nil }
            return EnglishLine(verses: [verse], version: fallback.version, isFallback: true, isRenumbered: false)
        case .kjv(let spans):
            let source: (bible: Bible, isFallback: Bool)? = chosen.version == .kjv ? (chosen, false)
                : fallback.flatMap { $0.version == .kjv ? ($0, true) : nil }
            guard let source, !spans.isEmpty else { return nil }
            var verses: [Verse] = []
            for span in spans {
                guard let found = source.bible.verses(from: span.from, to: span.to) else { return nil }
                verses += found
            }
            let renumbered = verses.map { VerseLocation($0.reference) } != [chinese]
            return EnglishLine(verses: verses, version: source.bible.version, isFallback: source.isFallback, isRenumbered: renumbered)
        }
    }
}
