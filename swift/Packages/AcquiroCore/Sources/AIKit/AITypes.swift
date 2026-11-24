import SettingsKit

public enum AITask: String, Sendable, CaseIterable {
    case explain, breakdown, translate, examples

    public var outputLimit: Int {
        switch self {
        case .explain: 220
        case .breakdown: 360
        case .translate: 240
        case .examples: 300
        }
    }
}

public enum AINativeLanguage: String, Sendable, CaseIterable {
    case english

    public var displayName: String {
        switch self {
        case .english: "English"
        }
    }
}

public struct AISelection: Sendable, Equatable {
    public var selectedText: String
    public var reading: String
    public var glosses: [String]
    public var verseContext: String?
    public var verseContextSelectionStart: Int?
    public var language: TargetLanguage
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
