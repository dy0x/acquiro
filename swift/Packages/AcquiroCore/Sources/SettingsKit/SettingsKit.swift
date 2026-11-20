import Foundation
import CoreFoundation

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
        self.points = points.isFinite ? min(32, max(14, points)) : 20
    }
}

/// Temporary boundary type. Reader slice must adapt this to BibleKit's reference
/// type and remove this local canonical chapter table when BibleKit is available.
public struct ReadingPosition: Equatable, Sendable {
    public let bookAbbr: String
    public let chapter: Int
    public init?(bookAbbr: String, chapter: Int) {
        guard let maximum = Self.chapters[bookAbbr], (1...maximum).contains(chapter) else { return nil }
        self.bookAbbr = bookAbbr
        self.chapter = chapter
    }
    private static let chapters: [String: Int] = [
        "Gen": 50,
        "Exod": 40,
        "Lev": 27,
        "Num": 36,
        "Deut": 34,
        "Josh": 24,
        "Judg": 21,
        "Ruth": 4,
        "1Sam": 31,
        "2Sam": 24,
        "1Kgs": 22,
        "2Kgs": 25,
        "1Chr": 29,
        "2Chr": 36,
        "Ezra": 10,
        "Neh": 13,
        "Esth": 10,
        "Job": 42,
        "Ps": 150,
        "Prov": 31,
        "Eccl": 12,
        "Song": 8,
        "Isa": 66,
        "Jer": 52,
        "Lam": 5,
        "Ezek": 48,
        "Dan": 12,
        "Hos": 14,
        "Joel": 3,
        "Amos": 9,
        "Obad": 1,
        "Jonah": 4,
        "Mic": 7,
        "Nah": 3,
        "Hab": 3,
        "Zeph": 3,
        "Hag": 2,
        "Zech": 14,
        "Mal": 4,
        "Matt": 28,
        "Mark": 16,
        "Luke": 24,
        "John": 21,
        "Acts": 28,
        "Rom": 16,
        "1Cor": 16,
        "2Cor": 13,
        "Gal": 6,
        "Eph": 6,
        "Phil": 4,
        "Col": 4,
        "1Thess": 5,
        "2Thess": 3,
        "1Tim": 6,
        "2Tim": 4,
        "Titus": 3,
        "Phlm": 1,
        "Heb": 13,
        "Jas": 5,
        "1Pet": 5,
        "2Pet": 3,
        "1John": 5,
        "2John": 1,
        "3John": 1,
        "Jude": 1,
        "Rev": 22,
    ]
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
@MainActor public protocol SettingsStore {
    func load() -> ReaderSettings
    func save(_ settings: ReaderSettings)
}

@MainActor public final class InMemorySettingsStore: SettingsStore {
    private var settings: ReaderSettings
    public init(settings: ReaderSettings = ReaderSettings()) { self.settings = settings }
    public func load() -> ReaderSettings { settings }
    public func save(_ settings: ReaderSettings) { self.settings = settings }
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

    public func save(_ settings: ReaderSettings) {
        defaults.set(settings.theme.rawValue, forKey: "themeMode")
        defaults.set(settings.accent.rawValue, forKey: "accent")
        defaults.set(settings.font.rawValue, forKey: "fontStyle")
        defaults.set(settings.readingMode.rawValue, forKey: "readingMode")
        defaults.set(settings.textSize.points, forKey: "fontSize")
        defaults.set(settings.englishTextSize.points, forKey: "englishFontSize")
        defaults.set(settings.showEnglish, forKey: "parallelMode")
        defaults.set(settings.showPinyin, forKey: "showPinyin")
        defaults.set(settings.toneColoring, forKey: "toneColoring")
        if let position = settings.readingPosition {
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
