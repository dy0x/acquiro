import Foundation
import ListenKit
import SettingsKit
import Translation

/// Listen's `Translator` over Apple's on-device Translation framework. A port of the Flutter
/// plugin's `TranscriptTranslation` (`ios/Runner/TranscriptionPlugin.swift`): Simplified or
/// Traditional Chinese to English, installed languages only, one `TranslationSession` per script
/// and mode. Fluent asks for `.highFidelity` (Apple Intelligence) and Fast for `.lowLatency`; the
/// framework falls back to the fast model when Apple Intelligence is unavailable, so Fluent never
/// fails for that reason.
///
/// Nothing here runs on the Mac or a simulator; it is a device check.
///
/// ## Setup (slice 57)
///
/// Downloading needs a session that only SwiftUI hands out. The settings sheet attaches
/// `.translationTask(AppleTranslator.setupConfiguration(for:))`, setting the configuration when the
/// Download or Retry button is tapped, and in its closure calls
/// `await AppleTranslator.prepare(session)`, then `TranslationReadiness(setup:)` and, on success,
/// `TranscriptTranslationQueue.setupSucceeded()`. Sessions this adapter made before the download
/// are dropped on their first failure, so translation picks up the new languages.
actor AppleTranslator: Translator {
    private struct SessionKey: Hashable {
        let source: TranslationSource
        let mode: TranscriptTranslationMode
    }

    private static let english = Locale.Language(identifier: "en")
    private var sessions: [SessionKey: TranslationSession] = [:]

    func resourceStatus(for source: TranslationSource) async throws -> TranslationResourceStatus {
        // `translate` asks for the fast model in Fast mode, and Fluent falls back to it, so that is
        // the model that must be installed. The default `LanguageAvailability()` checks the
        // Apple Intelligence models where there are any, and said "ready" at gate 5 while the
        // fast model was missing.
        switch await LanguageAvailability(preferredStrategy: .lowLatency).status(from: Self.language(source), to: Self.english) {
        case .installed: .installed
        case .supported: .supported
        case .unsupported: .unsupported
        @unknown default: .unsupported
        }
    }

    func translate(_ text: String, from source: TranslationSource, mode: TranscriptTranslationMode) async throws -> String {
        guard try await resourceStatus(for: source) == .installed else { throw TranslatorError.downloadRequired }
        let key = SessionKey(source: source, mode: mode)
        let cached = sessions[key] ?? TranslationSession(
            installedSource: Self.language(source),
            target: Self.english,
            preferredStrategy: mode == .fluent ? .highFidelity : .lowLatency)
        sessions[key] = cached
        // `TranslationSession` is not `Sendable`, and its `translate` runs off this actor. It is
        // still never used by two tasks at once: `TranscriptTranslationQueue` sends one request at
        // a time (the `Translator` contract), and nothing else holds this adapter.
        nonisolated(unsafe) let session = cached
        do {
            return try await session.translate(text).targetText
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            sessions[key] = nil
            if TranslationError.notInstalled ~= error {
                // The framework said "not installed" while the language check says installed (seen
                // at gate 5 beside a "ready offline" row): do not tell the reader to download.
                if (try? await resourceStatus(for: source)) == .installed {
                    throw TranslatorError.failed("Translation could not start. It will try again.")
                }
                throw TranslatorError.downloadRequired
            }
            throw TranslatorError.failed(error.localizedDescription)
        }
    }

    /// The configuration for the settings sheet's `.translationTask`.
    static func setupConfiguration(for source: TranslationSource) -> TranslationSession.Configuration {
        TranslationSession.Configuration(source: language(source), target: english, preferredStrategy: .lowLatency)
    }

    /// Runs Apple's download prompt with the session `.translationTask` provides.
    nonisolated static func prepare(_ session: TranslationSession) async -> TranslationSetupOutcome {
        do {
            try await session.prepareTranslation()
            return .succeeded
        } catch is CancellationError {
            return .cancelled
        } catch {
            return TranslationError.alreadyCancelled ~= error ? .cancelled : .failed
        }
    }

    private static func language(_ source: TranslationSource) -> Locale.Language {
        Locale.Language(identifier: source.rawValue)
    }
}
