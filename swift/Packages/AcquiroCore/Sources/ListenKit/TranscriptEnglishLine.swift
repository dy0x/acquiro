import Foundation

/// The English line under one transcript passage. Flutter: `_TranscriptEnglish` in
/// `listen_screen.dart`.
///
/// The view keeps one per passage (the passage id survives revisions) and runs its request in
/// `.task(id:)` keyed by `Request`, so a revised passage cancels the old request. The English
/// already shown stays until the new English arrives: provisional speech is revised many times
/// a second and the line must not flash "Translating…" each time.
public struct TranscriptEnglishLine: Equatable, Sendable {
    public enum Display: Equatable, Sendable {
        case translating
        case english(String)
        /// Why there is no English, shown small and quiet; the transcript stays readable.
        case unavailable(String)
    }

    /// What the line's task is keyed by: the passage text, its finality (final text skips the
    /// provisional wait) and `TranscriptSettingsModel.translationRevision`.
    public struct Request: Hashable, Sendable {
        public let text: String
        public let isFinal: Bool
        public let revision: Int

        public init(text: String, isFinal: Bool, revision: Int) {
            self.text = text
            self.isFinal = isFinal
            self.revision = revision
        }
    }

    public private(set) var display = Display.translating

    public init() {}

    /// A passage of only spaces or punctuation the recognizer left gets no line.
    public static func translates(_ text: String) -> Bool {
        text.contains { $0.isLetter || $0.isNumber }
    }

    /// A request ended. A cancelled one changes nothing: a newer request is on its way.
    public mutating func finished(_ result: Result<String, any Error>) {
        switch result {
        case .success(let english): display = .english(english)
        case .failure(is CancellationError): break
        case .failure(let error as TranslatorError): display = .unavailable(error.message)
        case .failure: display = .unavailable("Translation unavailable.")
        }
    }
}
