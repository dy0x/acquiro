import Foundation

/// Whether Chinese–English translation can run offline, as the Transcript settings status row
/// shows it. Flutter: `_TranslationReadiness` in `transcript_settings_sheet.dart`.
///
/// The settings sheet starts at `.checking` and calls `check`; the Download or Retry button moves
/// it to `.preparing` while `.translationTask` runs Apple's download, then to
/// `TranslationReadiness(setup:)`. On `.succeeded` it also calls
/// `TranscriptTranslationQueue.setupSucceeded()` and turns English translation on.
public enum TranslationReadiness: Equatable, Sendable {
    case checking
    case preparing
    case ready
    case downloadRequired
    case unavailable
    case failed(String)

    public init(_ status: TranslationResourceStatus) {
        switch status {
        case .installed: self = .ready
        case .supported: self = .downloadRequired
        case .unsupported: self = .unavailable
        }
    }

    public init(setup outcome: TranslationSetupOutcome) {
        switch outcome {
        case .succeeded: self = .ready
        case .cancelled: self = .failed("Setup cancelled. Try again when you are ready.")
        case .failed: self = .failed("Language setup failed. Check your connection and retry.")
        }
    }

    /// Asks the translator what the phone has. A failed check is retryable, not "unavailable".
    public static func check(_ translator: any Translator, source: TranslationSource) async -> TranslationReadiness {
        do { return TranslationReadiness(try await translator.resourceStatus(for: source)) }
        catch { return .failed("Unable to check language resources. Try setup again.") }
    }

    public var statusText: String {
        switch self {
        case .checking: "Checking language resources…"
        case .preparing: "Preparing Chinese–English. Follow Apple’s download prompt if needed."
        case .ready: "Chinese–English ready offline."
        case .downloadRequired: "Chinese–English download required."
        case .unavailable: "Chinese–English translation is unavailable on this device."
        case .failed(let message): message
        }
    }

    /// The setup button, or nil when there is nothing to do or something is already running.
    public var setupAction: TranslationSetupAction? {
        switch self {
        case .checking, .preparing, .ready: nil
        case .downloadRequired: .download
        case .unavailable, .failed: .retry
        }
    }
}

public enum TranslationSetupAction: Equatable, Sendable {
    case download
    case retry

    public var title: String {
        switch self {
        case .download: "Download Chinese–English"
        case .retry: "Retry setup"
        }
    }
}

/// How Apple's download prompt (`TranslationSession.prepareTranslation()`) ended.
public enum TranslationSetupOutcome: Equatable, Sendable {
    case succeeded
    case cancelled
    case failed
}
