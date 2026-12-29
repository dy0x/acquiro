import BibleKit
import Foundation

extension EnglishVersion {
    public var displayName: String {
        switch self {
        case .kjv: "King James Version"
        case .asv: "American Standard Version"
        case .douayRheims: "Douay-Rheims"
        case .bsb: "Berean Standard Bible"
        }
    }

    /// The tag beside an English line.
    public var shortName: String {
        switch self {
        case .kjv: "KJV"
        case .asv: "ASV"
        case .douayRheims: "DRA"
        case .bsb: "BSB"
        }
    }

    /// The text this app bundles for the version, or nil for one it does not ship yet.
    public var bibleVersion: BibleVersion? {
        switch self {
        case .kjv: .kjv
        case .bsb: .bsb
        case .asv, .douayRheims: nil
        }
    }

    /// The versions this app can show, KJV first.
    public static var readable: [EnglishVersion] { allCases.filter { $0.bibleVersion != nil } }

    public init?(_ version: BibleVersion) {
        guard let match = Self.readable.first(where: { $0.bibleVersion == version }) else { return nil }
        self = match
    }

    /// What the reader shows for a verse this version lacks: with English under every verse the
    /// line names the version; a tapped verse does not.
    public func missingVerseText(underEveryVerse: Bool) -> String {
        underEveryVerse ? "\(shortName) verse unavailable." : "Verse unavailable."
    }

    /// The version whose text fills in verses this one leaves out: the KJV, which is bundled
    /// and has every verse the CUV has, and the Deuterocanon (the BSB has none). Nil for the KJV
    /// itself.
    public var fallback: EnglishVersion? { self == .kjv ? nil : .kjv }

    /// The English line's text for a verse: the line's own text, which is the fallback's for a
    /// verse this version lacks, or the missing-verse text when neither version has it.
    public func lineText(_ line: EnglishLine?, underEveryVerse: Bool) -> String {
        line?.verse.text ?? missingVerseText(underEveryVerse: underEveryVerse)
    }

    /// The version tag beside an English line, or nil for none. With English under every verse
    /// every line has one, naming the text it came from (the fallback's, not this version's, for
    /// a verse filled in). A tapped-open verse has none, except a filled-in one, which names
    /// its source so the reader is never shown KJV text as if it were this version's.
    public func tag(for line: EnglishLine?, underEveryVerse: Bool) -> String? {
        guard let line else { return underEveryVerse ? shortName : nil }
        return underEveryVerse || line.isFallback ? line.tag : nil
    }
}

extension BibleVersion {
    /// The version's short name ("KJV").
    public var tag: String { EnglishVersion(self)?.shortName ?? rawValue.uppercased() }
}

extension EnglishLine {
    public var tag: String { version.tag }
}

extension PreferenceChoices {
    /// The English the reader and search use: the first selected version this app can show, or
    /// the KJV when there is none.
    public var readerEnglish: EnglishVersion {
        (englishVersions ?? []).first { $0.bibleVersion != nil } ?? .kjv
    }

    /// Makes `version` the reader's English. Listed versions this app does not ship yet stay
    /// after it, so a later build can offer them. A version this app cannot show is ignored.
    public mutating func chooseEnglish(_ version: EnglishVersion) {
        guard version.bibleVersion != nil, version != readerEnglish else { return }
        let kept = (englishVersions ?? []).filter { $0.bibleVersion == nil && $0 != version }
        englishVersions = [version] + kept
    }
}
