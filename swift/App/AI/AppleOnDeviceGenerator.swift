#if canImport(FoundationModels)
import AIKit
import Foundation
import FoundationModels
import UIKit
import os

/// Apple's on-device model behind `AIOnDeviceGenerating`. A port of the Flutter app's
/// `AppleAiPlugin`: the same availability text, language check, 360-token cap, one generation
/// at a time, and cancellation when the app goes to the background. The rules live in `AIKit`
/// (`AppleIntelligenceAvailability`, `OnDeviceGenerationQueue`, `AppleOnDevice`) and are tested
/// there. What is left here only calls FoundationModels, and only a phone with Apple
/// Intelligence on can prove it works.
///
/// The prompt is `AIService`'s, sent as it is, in a fresh session with no instructions or
/// history, as the plugin does. Not wired up yet: the panel slice hands one to `AIService`.
final class AppleOnDeviceGenerator: AIOnDeviceGenerating {
    private let queue = OnDeviceGenerationQueue()
    private let background: Task<Void, Never>

    init() {
        let queue = queue
        background = Task {
            for await _ in NotificationCenter.default.notifications(named: UIApplication.didEnterBackgroundNotification) {
                await queue.interrupt()
            }
        }
    }

    deinit { background.cancel() }

    /// What the settings screen shows. Read it again when it is shown: a model can finish
    /// downloading, or Apple Intelligence can be turned on, while the app runs.
    static var availability: AppleIntelligenceAvailability {
        switch SystemLanguageModel.default.availability {
        case .available: .available
        case .unavailable(.deviceNotEligible): .deviceNotEligible
        case .unavailable(.appleIntelligenceNotEnabled): .appleIntelligenceNotEnabled
        case .unavailable(.modelNotReady): .modelNotReady
        case .unavailable: .unavailable
        }
    }

    func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        try await respond(prompt: prompt, locale: locale, maxTokens: maxTokens, output: .text)
    }

    func generateImageQuery(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        try await respond(prompt: prompt, locale: locale, maxTokens: maxTokens, output: .imageQuery)
    }

    func confirmImageQuery(prompt: String, locale: String) async throws -> Bool {
        try await respond(prompt: prompt, locale: locale, maxTokens: 16, output: .imageVerdict) == "true"
    }

    private enum Output { case text, imageQuery, imageVerdict }

    private func respond(prompt: String, locale: String, maxTokens: Int, output: Output) async throws -> String {
        let availability = Self.availability
        guard availability.isAvailable else { throw AppleOnDeviceError.unavailable(availability) }
        let model = SystemLanguageModel.default
        guard model.supportsLocale(Locale(identifier: locale)),
              model.supportsLocale(Locale(identifier: AppleOnDevice.answerLocale)) else {
            throw AppleOnDeviceError.unsupportedLanguage
        }
        let options = GenerationOptions(maximumResponseTokens: AppleOnDevice.responseTokens(for: maxTokens))
        return try await queue.run {
            let signposter = OSSignposter(subsystem: Bundle.main.bundleIdentifier ?? "Acquiro", category: "AppleAI")
            let interval = signposter.beginInterval("Generation")
            defer { signposter.endInterval("Generation", interval) }
            do {
                let session = LanguageModelSession(model: model)
                switch output {
                case .text:
                    return try await session.respond(to: prompt, options: options).content
                case .imageQuery:
                    return try await AppleImageQueryResponse.generate(session: session, prompt: prompt, options: options)
                case .imageVerdict:
                    return try await AppleImageQueryVerdict.generate(session: session, prompt: prompt, options: options) ? "true" : "false"
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw Self.isRefusal(error) ? AppleOnDeviceError.refused : AppleOnDeviceError.generation
            }
        }
    }

    /// The guardrails or the model declined the content. On a Mac running macOS 27, a verse
    /// about death or crucifixion (Matthew 10:38–39) raised these every time.
    static func isRefusal(_ error: any Error) -> Bool {
        if #available(iOS 27.0, *), let error = error as? LanguageModelError {
            switch error {
            case .guardrailViolation, .refusal: return true
            default: return false
            }
        }
        if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .guardrailViolation, .refusal: return true
            default: return false
            }
        }
        return false
    }
}
#endif
