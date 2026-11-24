import Foundation
import ListenKit
import SettingsKit
import Translation

/// Downloading needs a session that only SwiftUI hands out.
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

    static func setupConfiguration(for source: TranslationSource) -> TranslationSession.Configuration {
        TranslationSession.Configuration(source: language(source), target: english, preferredStrategy: .lowLatency)
    }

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
