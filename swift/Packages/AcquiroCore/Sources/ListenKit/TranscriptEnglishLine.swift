import Foundation

public struct TranscriptEnglishLine: Equatable, Sendable {
    public enum Display: Equatable, Sendable {
        case translating
        case english(String)
        case unavailable(String)
    }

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

    public static func translates(_ text: String) -> Bool {
        text.contains { $0.isLetter || $0.isNumber }
    }

    public mutating func finished(_ result: Result<String, any Error>) {
        switch result {
        case .success(let english): display = .english(english)
        case .failure(is CancellationError): break
        case .failure(let error as TranslatorError): display = .unavailable(error.message)
        case .failure: display = .unavailable("Translation unavailable.")
        }
    }
}
