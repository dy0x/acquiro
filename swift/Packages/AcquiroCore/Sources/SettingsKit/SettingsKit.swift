import Foundation

public enum ReadingMode: String, CaseIterable, Sendable { case verse, paragraph }
public enum ReadingTheme: String, CaseIterable, Sendable {
    case system, light, sepia, dark, black
}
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
    /// Clamped to 14 through 32 points. Non-finite input uses 20.
    public init(_ points: Double) {
        self.points = points.isFinite ? min(Self.range.upperBound, max(Self.range.lowerBound, points)) : 20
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
    /// Regular width only: the order of side-by-side verses.
    public var verseOrder: VerseOrder = .englishFirst
    /// Regular width only: the edge the definition panel sits on.
    public var dictionarySide: DictionarySide = .right
    public init() {}
}

extension ReaderSettings {
    /// The reader's look: each choice, or the default when never chosen.
    public init(_ choices: PreferenceChoices) {
        self.init()
        if let v = choices.theme { theme = v }
        if let v = choices.accent { accent = v }
        if let v = choices.font { font = v }
        if let v = choices.textSize { textSize = v }
        if let v = choices.englishTextSize { englishTextSize = v }
        if let v = choices.readingMode { readingMode = v }
        if let v = choices.showEnglish { showEnglish = v }
        if let v = choices.showPinyin { showPinyin = v }
        if let v = choices.toneColoring { toneColoring = v }
        if let v = choices.verseOrder { verseOrder = v }
        if let v = choices.dictionarySide { dictionarySide = v }
    }
}

extension PreferenceChoices {
    /// The reader's look. Setting it records a choice only for the fields that change, so an
    /// untouched field stays never chosen.
    public var reader: ReaderSettings {
        get { ReaderSettings(self) }
        set {
            let old = reader
            if newValue.theme != old.theme { theme = newValue.theme }
            if newValue.accent != old.accent { accent = newValue.accent }
            if newValue.font != old.font { font = newValue.font }
            if newValue.textSize != old.textSize { textSize = newValue.textSize }
            if newValue.englishTextSize != old.englishTextSize { englishTextSize = newValue.englishTextSize }
            if newValue.readingMode != old.readingMode { readingMode = newValue.readingMode }
            if newValue.showEnglish != old.showEnglish { showEnglish = newValue.showEnglish }
            if newValue.showPinyin != old.showPinyin { showPinyin = newValue.showPinyin }
            if newValue.toneColoring != old.toneColoring { toneColoring = newValue.toneColoring }
            if newValue.verseOrder != old.verseOrder { verseOrder = newValue.verseOrder }
            if newValue.dictionarySide != old.dictionarySide { dictionarySide = newValue.dictionarySide }
        }
    }

    /// Every reader field set to `settings`, chosen or not. The migration uses this so the old
    /// app's defaults stay with the reader where they differ from this app's.
    public init(choosingAll settings: ReaderSettings) {
        self.init()
        theme = settings.theme; accent = settings.accent; font = settings.font
        textSize = settings.textSize; englishTextSize = settings.englishTextSize
        readingMode = settings.readingMode; showEnglish = settings.showEnglish
        showPinyin = settings.showPinyin; toneColoring = settings.toneColoring
    }
}
