import Foundation
import CoreFoundation
import BibleKit

public enum ReadingMode: String, CaseIterable, Sendable { case verse, paragraph }
public enum ReadingTheme: String, CaseIterable, Sendable {
    case system, light, sepia, dark, black
}
public enum ReaderAccent: String, CaseIterable, Sendable { case ink, plum, teal, umber, slate }
public enum ReaderFont: String, CaseIterable, Sendable {
    case system, sans, serif
    /// Flutter family identifiers; the app layer maps these to bundled fonts.
    public var familyIdentifier: String? {
        switch self {
        case .system: nil
        case .sans: "NotoSansSC"
        case .serif: "NotoSerifSC"
        }
    }
}

public struct TextSize: Equatable, Sendable {
    public let points: Double
    /// Dart's reader controls allow 14 through 32 points. Non-finite input uses 20.
    public init(_ points: Double) {
        self.points = points.isFinite ? min(Self.range.upperBound, max(Self.range.lowerBound, points)) : 20
    }
}

/// The chapter the reader was last on. It holds a canonical book and a chapter within that
/// book's canonical range, so a stored value never points outside the Bible.
public struct ReadingPosition: Equatable, Sendable {
    public let book: BookID
    public let chapter: Int
    public var bookAbbr: String { book.rawValue }

    public init?(book: BookID, chapter: Int) {
        guard (1...book.canonicalChapterCount).contains(chapter) else { return nil }
        self.book = book
        self.chapter = chapter
    }

    /// Storage form: the Flutter abbreviation (`Gen`, `1Sam`) and a chapter number.
    public init?(bookAbbr: String, chapter: Int) {
        guard let book = BookID(rawValue: bookAbbr) else { return nil }
        self.init(book: book, chapter: chapter)
    }

    public init(_ reference: ChapterReference) {
        book = reference.book
        chapter = reference.number
    }
}

extension Bible {
    /// Where the reader opens: the stored chapter, or Genesis 1 when nothing is stored
    /// (Genesis 1 is also the Flutter passage picker's fallback).
    public func openingChapter(for position: ReadingPosition?) -> ChapterReference {
        if let position, let reference = chapterReference(book: position.book, number: position.chapter) {
            return reference
        }
        // A Bible cannot load without Genesis, so this reference always exists.
        return chapterReference(book: .gen, number: 1)!
    }
}

extension Bible {
    /// The chapter to reopen at launch, or nil when nothing is saved: a clean install starts
    /// on the book list, as Flutter does. A saved chapter this Bible lacks opens Genesis 1.
    public func resumeChapter(for position: ReadingPosition?) -> ChapterReference? {
        position.map(openingChapter(for:))
    }
}

public struct ReaderSettings: Equatable, Sendable {
    public var theme: ReadingTheme = .system
    public var accent: ReaderAccent = .teal
    public var font: ReaderFont = .system
    public var textSize = TextSize(20)
    public var englishTextSize = TextSize(16)
    public var readingMode: ReadingMode = .verse
    public var showEnglish = false
    public var showPinyin = false
    public var toneColoring = false
    public var readingPosition: ReadingPosition?
    public init() {}
}

/// Stores are main-actor confined so a read/modify/save from the app is serialized.
///
/// The migration from the Flutter app treats every stored reader key as the user's own
/// choice, so the app writes only what the user changed: `save` stores the fields that
/// differ from what is stored, and `savePosition` stores the reading position alone.
@MainActor public protocol SettingsStore {
    func load() -> ReaderSettings
    func save(_ settings: ReaderSettings)
    func savePosition(_ position: ReadingPosition?)
}

@MainActor public final class InMemorySettingsStore: SettingsStore {
    private var settings: ReaderSettings
    public init(settings: ReaderSettings = ReaderSettings()) { self.settings = settings }
    public func load() -> ReaderSettings { settings }
    public func save(_ settings: ReaderSettings) { self.settings = settings }
    public func savePosition(_ position: ReadingPosition?) { settings.readingPosition = position }
}

/// Keys and Flutter migration correspondence are recorded in docs/swift-settings-keys.md.
@MainActor public final class UserDefaultsSettingsStore: SettingsStore {
    private let defaults: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func load() -> ReaderSettings {
        var result = ReaderSettings()
        result.theme = value("themeMode", fallback: result.theme)
        result.accent = value("accent", fallback: result.accent)
        result.font = value("fontStyle", fallback: result.font)
        result.readingMode = value("readingMode", fallback: result.readingMode)
        result.textSize = size("fontSize", fallback: 20)
        result.englishTextSize = size("englishFontSize", fallback: 16)
        result.showEnglish = boolean("parallelMode")
        result.showPinyin = boolean("showPinyin")
        result.toneColoring = boolean("toneColoring")
        if let raw = defaults.dictionary(forKey: "readingPosition"),
           let book = raw["bookAbbr"] as? String,
           let number = raw["chapter"] as? NSNumber,
           CFGetTypeID(number) != CFBooleanGetTypeID(),
           let chapter = Int(exactly: number.doubleValue) {
            result.readingPosition = ReadingPosition(bookAbbr: book, chapter: chapter)
        }
        return result
    }

    /// Writes only the keys whose stored value differs, so an unchanged field keeps no key.
    public func save(_ settings: ReaderSettings) {
        let stored = load()
        func write<Value: Equatable>(_ key: String, _ field: KeyPath<ReaderSettings, Value>, _ value: (Value) -> Any) {
            if settings[keyPath: field] != stored[keyPath: field] { defaults.set(value(settings[keyPath: field]), forKey: key) }
        }
        write("themeMode", \.theme) { $0.rawValue }
        write("accent", \.accent) { $0.rawValue }
        write("fontStyle", \.font) { $0.rawValue }
        write("readingMode", \.readingMode) { $0.rawValue }
        write("fontSize", \.textSize) { $0.points }
        write("englishFontSize", \.englishTextSize) { $0.points }
        write("parallelMode", \.showEnglish) { $0 }
        write("showPinyin", \.showPinyin) { $0 }
        write("toneColoring", \.toneColoring) { $0 }
        if settings.readingPosition != stored.readingPosition { savePosition(settings.readingPosition) }
    }

    /// Writes all nine reader keys. Only the migration uses this: an imported field counts as
    /// set, so Flutter's defaults stay pinned even where they equal Swift's.
    public func saveEveryField(_ settings: ReaderSettings) {
        defaults.set(settings.theme.rawValue, forKey: "themeMode")
        defaults.set(settings.accent.rawValue, forKey: "accent")
        defaults.set(settings.font.rawValue, forKey: "fontStyle")
        defaults.set(settings.readingMode.rawValue, forKey: "readingMode")
        defaults.set(settings.textSize.points, forKey: "fontSize")
        defaults.set(settings.englishTextSize.points, forKey: "englishFontSize")
        defaults.set(settings.showEnglish, forKey: "parallelMode")
        defaults.set(settings.showPinyin, forKey: "showPinyin")
        defaults.set(settings.toneColoring, forKey: "toneColoring")
        savePosition(settings.readingPosition)
    }

    public func savePosition(_ position: ReadingPosition?) {
        if let position {
            defaults.set(["bookAbbr": position.bookAbbr, "chapter": position.chapter], forKey: "readingPosition")
        } else {
            defaults.removeObject(forKey: "readingPosition")
        }
    }

    private func value<T: RawRepresentable>(_ key: String, fallback: T) -> T where T.RawValue == String {
        guard let raw = defaults.object(forKey: key) as? String else { return fallback }
        return T(rawValue: raw) ?? fallback
    }
    private func boolean(_ key: String) -> Bool {
        guard let raw = defaults.object(forKey: key) as? NSNumber,
              CFGetTypeID(raw) == CFBooleanGetTypeID() else { return false }
        return raw.boolValue
    }
    private func size(_ key: String, fallback: Double) -> TextSize {
        guard let raw = defaults.object(forKey: key) as? NSNumber,
              CFGetTypeID(raw) != CFBooleanGetTypeID(), raw.doubleValue.isFinite else { return TextSize(fallback) }
        return TextSize(raw.doubleValue)
    }
}
