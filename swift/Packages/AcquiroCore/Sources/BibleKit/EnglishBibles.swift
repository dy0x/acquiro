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

    /// Each verse of `chinese` with its English line. Verses are matched by number, as in
    /// `Chapter.paired(with:)`. A verse the chosen version has always shows the chosen
    /// version's text; only a verse it lacks takes the fallback's, and a verse neither has
    /// gets nil.
    public func pairs(for chinese: Chapter) -> [(verse: Verse, line: EnglishLine?)] {
        let own = chinese.paired(with: chosen.chapter(chinese.reference))
        let lacking = own.contains { $0.counterpart == nil }
        // Most chapters have every verse in both, so the fallback's chapter is read only when needed.
        let other = lacking ? fallback.map { chinese.paired(with: $0.chapter(chinese.reference)) } : nil
        return own.enumerated().map { index, row in
            if let verse = row.counterpart {
                return (row.verse, EnglishLine(verse: verse, version: chosen.version, isFallback: false))
            }
            if let fallback, let verse = other?[index].counterpart {
                return (row.verse, EnglishLine(verse: verse, version: fallback.version, isFallback: true))
            }
            return (row.verse, nil)
        }
    }
}
