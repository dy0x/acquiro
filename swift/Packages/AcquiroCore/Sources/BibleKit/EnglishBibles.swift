import Foundation

/// A verse of English as the reader shows it, and which bundled text it came from.
public struct EnglishLine: Sendable {
    public let verse: Verse
    /// The text `verse` is from. For a fallback line this is the fallback's version, not the
    /// version the reader chose, so a label built from it is honest about the source.
    public let version: BibleVersion
    /// True when the chosen version has no such verse and this is the fallback's text.
    public let isFallback: Bool
}

/// The English the reader shows: the version the reader chose, and optionally a second
/// bundled version that fills in a verse the chosen one leaves out. The BSB follows the
/// critical text and omits verses such as Matthew 17:21 that the CUV and the KJV have; the
/// fallback shows the KJV's text for those verses, and only for those, instead of a hole.
public struct EnglishBibles: Sendable {
    public let chosen: Bible
    /// A different version from `chosen`, or nil.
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
    public static let versificationMismatches: [(book: BookID, chapter: Int, verse: Int)] = [
        (.mark, 9, 44), (.mark, 9, 46), (.rom, 16, 24),
    ]

    private static func isMismatch(_ reference: VerseReference) -> Bool {
        versificationMismatches.contains {
            $0.book == reference.chapter.book && $0.chapter == reference.chapter.number && $0.verse == reference.number
        }
    }

    /// Each verse of `chinese` with its English line. Verses are matched by number, as in
    /// `Chapter.paired(with:)`. A verse the chosen version has always shows the chosen
    /// version's text; only a verse it lacks takes the fallback's, except those in
    /// `versificationMismatches`, and a verse neither has (or that is excluded) gets nil.
    public func pairs(for chinese: Chapter) -> [(verse: Verse, line: EnglishLine?)] {
        let own = chinese.paired(with: chosen.chapter(chinese.reference))
        let lacking = own.contains { $0.counterpart == nil }
        // Most chapters have every verse in both, so the fallback's chapter is read only when needed.
        let other = lacking ? fallback.map { chinese.paired(with: $0.chapter(chinese.reference)) } : nil
        return own.enumerated().map { index, row in
            if let verse = row.counterpart {
                return (row.verse, EnglishLine(verse: verse, version: chosen.version, isFallback: false))
            }
            if let fallback, !Self.isMismatch(row.verse.reference), let verse = other?[index].counterpart {
                return (row.verse, EnglishLine(verse: verse, version: fallback.version, isFallback: true))
            }
            return (row.verse, nil)
        }
    }
}
