import Foundation

/// Listen's transcript display: each choice, or its default where never chosen.
public struct TranscriptSettings: Equatable, Sendable {
    /// Sizes use the reader's 14 to 32 point range. The stored number is the base size; the
    /// Chinese line is not scaled again here.
    public var transcriptFontSize = 20.0
    public var transcriptEnglishFontSize = 16.0
    public var transcriptShowPinyin = false
    public var transcriptToneColoring = false
    public var transcriptShowTranslation = false
    public var transcriptTranslationMode = TranscriptTranslationMode.fast
    /// Read when a recording starts; a recording keeps the mode it started with.
    public var transcriptRecognitionMode = TranscriptRecognitionMode.faster

    public init() {}

    public init(_ choices: PreferenceChoices) {
        self.init()
        if let v = choices.transcriptFontSize { transcriptFontSize = v.points }
        if let v = choices.transcriptEnglishFontSize { transcriptEnglishFontSize = v.points }
        if let v = choices.transcriptShowPinyin { transcriptShowPinyin = v }
        if let v = choices.transcriptToneColoring { transcriptToneColoring = v }
        if let v = choices.transcriptShowTranslation { transcriptShowTranslation = v }
        if let v = choices.transcriptTranslationMode { transcriptTranslationMode = v }
        if let v = choices.transcriptRecognitionMode { transcriptRecognitionMode = v }
    }
}
