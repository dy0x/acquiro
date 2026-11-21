import SettingsKit

/// What the reader asks the model to do with a selection. Flutter's `AiTask`.
public enum AITask: String, Sendable, CaseIterable {
    case explain, breakdown, translate, examples

    /// The most tokens the model may write. Flutter's `AiService.outputLimit`.
    public var outputLimit: Int {
        switch self {
        case .explain: 220
        case .breakdown: 360
        case .translate: 240
        case .examples: 300
        }
    }
}

/// The language answers are written in. Flutter has only English.
public enum AINativeLanguage: String, Sendable, CaseIterable {
    case english

    public var displayName: String {
        switch self {
        case .english: "English"
        }
    }
}

/// What the prompt is built from. The caller resolves the dictionary entry first, so `glosses`
/// is the list the panel shows (with 圣经's scriptural sense first), not the raw entry.
public struct AISelection: Sendable, Equatable {
    public var selectedText: String
    public var reading: String
    public var glosses: [String]
    /// The verse (or transcript passage) the word sits in. Nil sends the selection alone.
    public var verseContext: String?
    /// Where the selection starts in `verseContext`, in UTF-16 code units as Flutter counts.
    /// Nil searches for the first occurrence of the selection.
    public var verseContextSelectionStart: Int?
    public var language: TargetLanguage
    /// Spoken Mandarin from a transcript rather than Biblical Chinese.
    public var isTranscript: Bool

    public init(
        selectedText: String,
        reading: String = "",
        glosses: [String] = [],
        verseContext: String? = nil,
        verseContextSelectionStart: Int? = nil,
        language: TargetLanguage = .chineseCUV,
        isTranscript: Bool = false
    ) {
        self.selectedText = selectedText
        self.reading = reading
        self.glosses = glosses
        self.verseContext = verseContext
        self.verseContextSelectionStart = verseContextSelectionStart
        self.language = language
        self.isTranscript = isTranscript
    }
}
