import Foundation
import SettingsKit

extension AIProvider {
    /// Flutter's `AiProvider.label`.
    public var label: String {
        switch self {
        case .apple: "Apple on-device"
        case .openAi: "OpenAI"
        case .deepSeek: "DeepSeek"
        }
    }
}

/// Everything `AIService.run` can throw, apart from `CancellationError`. `userMessage` is
/// Flutter's text, word for word. Messages never include a response body, a key or the
/// selected text, so showing one is safe.
public enum AIError: Error, Equatable, Sendable, CustomStringConvertible {
    case selectionTooLong
    case missingKey(AIProvider)
    /// The Keychain refused the read. Flutter has no such case; it is not "no key".
    case keyUnreadable
    case missingModel
    /// 401 or 403.
    case unauthorized
    /// 429.
    case rateLimited
    /// 500 or above.
    case unavailable
    /// Any other status but 200.
    case requestFailed
    case invalidResponse
    case responseLimit
    case emptyResponse
    case timeout
    case connection
    /// Anything unexpected, including a failure of the on-device model.
    case failed

    public var userMessage: String {
        switch self {
        case .selectionTooLong: "Select a shorter passage for AI help."
        case .missingKey(let provider): "Add your \(provider.label) API key in More → AI API."
        case .keyUnreadable: "Could not read your saved API key. Tap Retry, or check More → AI API."
        case .missingModel: "Choose a model in More → AI API."
        case .unauthorized: "Check your API key and access in More → AI API."
        case .rateLimited: "AI request limit reached. Wait a moment, then tap Retry."
        case .unavailable: "AI is temporarily unavailable. Try Retry in a moment."
        case .requestFailed: "AI request failed. Check the model in More → AI API, then tap Retry."
        case .invalidResponse: "AI returned an invalid response. Tap Retry."
        case .responseLimit: "AI reached the response limit. Try a shorter selection."
        case .emptyResponse: "AI returned an empty response. Tap Retry."
        case .timeout: "AI took too long. Tap Retry to try again."
        case .connection: "Could not connect to AI. Check your connection, then tap Retry."
        case .failed: "AI could not complete this request. Tap Retry or check More → AI API."
        }
    }

    public var description: String { userMessage }

    /// Flutter's switch on a non-200 status.
    static func forStatus(_ status: Int) -> AIError {
        switch status {
        case 401, 403: .unauthorized
        case 429: .rateLimited
        case 500...: .unavailable
        default: .requestFailed
        }
    }

    /// Flutter's `AiService.errorMessage`, for any error a caller catches.
    public static func message(for error: any Error) -> String {
        if let error = error as? AIError { return error.userMessage }
        if let error = error as? URLError { return error.code == .timedOut ? AIError.timeout.userMessage : AIError.connection.userMessage }
        return AIError.failed.userMessage
    }
}
