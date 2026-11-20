import Foundation

/// A speech voice as the system reports it, before the Mandarin rules apply. The app's
/// adapter fills these from `AVSpeechSynthesisVoice`; this package never imports AVFoundation.
public struct SystemVoice: Equatable, Sendable {
    public let identifier: String
    public let name: String
    public let language: String
    public let quality: MandarinVoice.Quality
    public let gender: MandarinVoice.Gender?

    public init(identifier: String, name: String, language: String,
                quality: MandarinVoice.Quality, gender: MandarinVoice.Gender? = nil) {
        self.identifier = identifier
        self.name = name
        self.language = language
        self.quality = quality
        self.gender = gender
    }
}

/// An installed voice that can speak Mandarin.
public struct MandarinVoice: Equatable, Hashable, Identifiable, Sendable {
    /// Ordered worst to best, so `>` means better.
    public enum Quality: Int, Comparable, Sendable {
        case standard, enhanced, premium
        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
        /// The word Flutter's voice label ends with; standard voices carry none.
        var title: String? {
            switch self {
            case .standard: nil
            case .enhanced: "Enhanced"
            case .premium: "Premium"
            }
        }
    }

    public enum Gender: String, Sendable { case male = "Male", female = "Female" }

    /// The system voice identifier. This is what is saved as the chosen voice.
    public let id: String
    public let name: String
    public let language: String
    public let quality: Quality
    public let gender: Gender?

    public init(id: String, name: String, language: String, quality: Quality, gender: Gender? = nil) {
        self.id = id
        self.name = name
        self.language = language
        self.quality = quality
        self.gender = gender
    }

    /// Flutter's label: name, language, then gender and quality when known, joined by " · ".
    public var label: String {
        [name, language, gender?.rawValue, quality.title].compactMap { $0 }.joined(separator: " · ")
    }

    /// The label as the voice list shows it, with a repeated quality word removed.
    public var displayLabel: String { Self.displayLabel(forLabel: label) }

    /// Drops the trailing " · Premium" or " · Enhanced" only when the name already says
    /// "(Premium)" or "(Enhanced)" (Apple names many voices that way). A bare quality word, or
    /// a different one, stays. Ported from Flutter's `audioVoiceLabel`.
    public static func displayLabel(forLabel label: String) -> String {
        for quality in ["Premium", "Enhanced"] {
            let suffix = " · \(quality)"
            if label.hasSuffix(suffix) && label.contains("(\(quality))") {
                return String(label.dropLast(suffix.count))
            }
        }
        return label
    }
}

public enum MandarinVoices {
    /// Language tags the iOS plugin accepts, exact match.
    static let languages: Set<String> = ["zh-CN", "zh-TW", "zh-SG", "cmn-CN", "cmn-TW"]

    /// Every installed Mandarin voice, best quality first, then by identifier. Not narrowed to
    /// Enhanced and Premium: the owner chose to list them all. Eloquence voices are the novelty
    /// synthesizers Apple ships and are skipped, as in Flutter.
    public static func available(from system: [SystemVoice]) -> [MandarinVoice] {
        system
            .filter { languages.contains($0.language) && !$0.identifier.lowercased().contains("eloquence") }
            .sorted { $0.quality != $1.quality ? $0.quality > $1.quality : $0.identifier < $1.identifier }
            .map { MandarinVoice(id: $0.identifier, name: $0.name, language: $0.language,
                                 quality: $0.quality, gender: $0.gender) }
    }

    /// The voice to use: the saved one if it is still installed, otherwise the first
    /// (best) voice, otherwise nil. A saved voice that is missing is not forgotten, so it is
    /// used again if it comes back; this only decides what plays now.
    public static func resolve(saved id: String?, in voices: [MandarinVoice]) -> MandarinVoice? {
        voices.first { $0.id == id } ?? voices.first
    }
}
