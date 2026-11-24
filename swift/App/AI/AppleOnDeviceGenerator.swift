#if canImport(FoundationModels)
import AIKit
import Foundation
import FoundationModels
import UIKit
import os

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
