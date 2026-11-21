import BibleKit
import Foundation

extension EnglishVersion {
    /// Flutter's `EnglishBibleVersion.displayName`.
    public var displayName: String {
        switch self {
        case .kjv: "King James Version"
        case .asv: "American Standard Version"
        case .douayRheims: "Douay-Rheims"
        case .bsb: "Berean Standard Bible"
        }
    }

    /// Flutter's `EnglishBibleVersion.shortName`: the tag beside an English line.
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

    /// The versions this app can show, in Flutter's order (KJV first).
    public static var readable: [EnglishVersion] { allCases.filter { $0.bibleVersion != nil } }

    /// The English version a loaded text is, if it is one this app can show.
    public init?(_ version: BibleVersion) {
        guard let match = Self.readable.first(where: { $0.bibleVersion == version }) else { return nil }
        self = match
    }

    /// What the reader shows for a verse this version lacks, as Flutter's verse widget does:
    /// with English under every verse the line names the version; a tapped verse does not.
    public func missingVerseText(underEveryVerse: Bool) -> String {
        underEveryVerse ? "\(shortName) verse unavailable." : "Verse unavailable."
    }

    /// The version whose text fills in verses this one leaves out: the KJV, which is bundled
    /// and has every verse the CUV has. Nil for the KJV itself. Flutter has no fallback.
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

extension EnglishLine {
    /// The short name of the text this line is from.
    public var tag: String { EnglishVersion(version)?.shortName ?? version.rawValue.uppercased() }
}

extension ExtendedSettings {
    /// The English the reader and search use. Flutter uses the first selected version
    /// (`englishBibleVersionProvider`); this app shows one version, so it takes the first
    /// selected version it can show, and KJV, Flutter's default, when there is none.
    public var readerEnglish: EnglishVersion {
        englishVersions.first { $0.bibleVersion != nil } ?? .kjv
    }

    /// The `englishBibleVersions` value that makes `version` the reader's English. Selected
    /// versions this app cannot show yet stay after it, so an imported choice is kept for
    /// when they ship; other versions this app can show are dropped, since it shows one.
    func choosingEnglish(_ version: EnglishVersion) -> StoredValue {
        let kept = englishVersions.filter { $0.bibleVersion == nil && $0 != version }
        return .array(([version] + kept).map { .string($0.rawValue) })
    }
}

/// Reads and writes the English version choice, and nothing else in the extended settings.
/// Every write starts from what the store holds now and changes only `englishBibleVersions`.
/// A store that cannot be read is never written, so nothing in it is lost.
@MainActor public struct EnglishVersionEditor {
    public enum Failure: Error, Equatable {
        /// The store holds data that does not decode. It was not written.
        case unreadable
        /// The version is not one this app ships.
        case notReadable
        case writeFailed
    }

    public static let key = "englishBibleVersions"
    private let store: any CodableStore<ExtendedSettings>

    public init(store: any CodableStore<ExtendedSettings>) { self.store = store }

    /// The stored choice; KJV when nothing is stored, as in Flutter.
    public func current() throws(Failure) -> EnglishVersion {
        try stored().readerEnglish
    }

    /// Saves `version` as the reader's English. Choosing what is already shown writes nothing.
    public func choose(_ version: EnglishVersion) throws(Failure) {
        guard version.bibleVersion != nil else { throw .notReadable }
        let settings = try stored()
        guard settings.readerEnglish != version else { return }
        let updated = settings.updating([Self.key: settings.choosingEnglish(version)])
        do { try store.save(updated) } catch { throw .writeFailed }
    }

    private func stored() throws(Failure) -> ExtendedSettings {
        do { return try store.load() ?? ExtendedSettings() } catch { throw .unreadable }
    }
}
