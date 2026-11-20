import Foundation

/// Why a word could not be spoken. The messages are Flutter's, word for word.
public enum WordAudioError: Error, Equatable, Sendable {
    /// The text is empty or only whitespace.
    case invalidText
    /// No Mandarin voice is installed, or the requested one no longer is.
    case missingVoice
    /// The audio session or synthesizer would not start. Carries the system's description.
    case audioFailed(String)

    public var message: String {
        switch self {
        case .invalidText: "Select a word to hear its pronunciation."
        case .missingVoice: "Download a Mandarin voice in Settings → Accessibility → Read & Speak → Voices."
        case .audioFailed(let reason): "Could not start word audio: \(reason)"
        }
    }
}

/// Everything else the audio flow tells the reader. Flutter's wording.
public enum WordAudioText {
    /// What a failed action shows when the error is not a `WordAudioError`.
    public enum Fallback {
        public static let play = "Could not play word audio."
        public static let preview = "Could not preview this voice."
        public static let saveVoice = "Could not save the selected voice."
    }

    /// The title of an alert for a failed play or save. Flutter's name for its audio section.
    public static let title = "Word audio"
    public static let noVoiceInstalled = "No Mandarin voice installed"
    public static let checkingVoices = "Checking voices…"
    public static let addVoicesTitle = "Add a Mandarin voice"
    /// Where to download a voice. The app cannot open that page, so this is guidance only.
    public static let addVoicesMessage = "Open Settings › Accessibility › Read & Speak › Voices › Chinese, then download a Mandarin voice. Come back here and reopen this screen."
    public static let mandarinOnly = "Word audio supports Mandarin only."
    public static let previewSentence = "你好，很高兴认识你。"
    public static let previewNote = "Plays offline with Apple speech."

    /// The text to show for a failed action: a `WordAudioError`'s own message, else `fallback`.
    public static func message(for error: any Error, fallback: String) -> String {
        (error as? WordAudioError)?.message ?? fallback
    }
}
