/// Whether Apple's on-device model can answer, as the settings screen shows it. The framework's
/// reasons map onto these cases in the app's adapter; the text is the Flutter plugin's, word for
/// word.
public enum AppleIntelligenceAvailability: Sendable, Equatable, CaseIterable {
    case available
    case deviceNotEligible
    case appleIntelligenceNotEnabled
    case modelNotReady
    /// A reason this SDK does not know.
    case unavailable

    public var isAvailable: Bool { self == .available }

    /// Whether AI Powered features is on for a reader who never chose. The model is there, or
    /// still downloading, or only Apple Intelligence is off, in which case the section's hint
    /// ("Enable Apple Intelligence in your device settings.") shows the way. A device that
    /// cannot run the model, or one that says why in a way this app does not know, stays off:
    /// there is nothing the reader could do about either.
    public var enablesAIByDefault: Bool {
        switch self {
        case .available, .modelNotReady, .appleIntelligenceNotEnabled: true
        case .deviceNotEligible, .unavailable: false
        }
    }

    public var displayText: String {
        switch self {
        case .available: "Available · Runs on this device"
        case .deviceNotEligible: "This device does not support Apple on-device AI."
        case .appleIntelligenceNotEnabled: "Enable Apple Intelligence in your device settings."
        case .modelNotReady: "Apple AI is still preparing. Try again after the model downloads."
        case .unavailable: "Apple on-device AI is currently unavailable."
        }
    }
}

/// Why the on-device model gave no answer. `AIService` shows every one of these as
/// `AIError.failed`, as Flutter's `errorMessage` does with the plugin's errors; `userMessage`
/// keeps the plugin's own text for anything that wants to say more.
public enum AppleOnDeviceError: Error, Sendable, Equatable {
    case unavailable(AppleIntelligenceAvailability)
    /// The model does not support the selection's language, or English, on this phone.
    case unsupportedLanguage
    /// A newer request replaced this one, or the app went to the background.
    case interrupted
    /// The model itself failed.
    case generation
    /// Apple's safety guardrails declined the request or the model refused it, for example a
    /// verse about death or crucifixion. Asking again with the same text gives the same answer.
    case refused

    public var userMessage: String {
        switch self {
        case .unavailable(let availability): availability.displayText
        case .unsupportedLanguage: "Apple AI does not support this language on this device. Choose OpenAI or DeepSeek in More → AI API."
        case .interrupted, .generation: "Apple AI could not complete the request."
        case .refused: "Apple AI declined to answer this request."
        }
    }
}

public enum AppleOnDevice {
    /// The plugin's hard cap on response tokens, whatever the task asks for.
    public static let tokenCap = 360

    /// The language the answer is written in, which the model must also support.
    public static let answerLocale = "en"

    public static func responseTokens(for requested: Int) -> Int { min(requested, tokenCap) }
}

/// Runs on-device generations one at a time, as the Flutter plugin does. A new request cancels
/// the running one and starts once it has wound down. The replaced caller gets
/// `AppleOnDeviceError.interrupted`, and so does the running caller when `interrupt()` is
/// called (the app going to the background). A caller whose own task is cancelled gets
/// `CancellationError`, and its generation is cancelled.
public actor OnDeviceGenerationQueue {
    private var current: (id: Int, task: Task<String, any Error>)?
    private var nextID = 0

    public init() {}

    public func run(_ operation: @escaping @Sendable () async throws -> String) async throws -> String {
        let previous = current?.task
        previous?.cancel()
        let id = nextID
        nextID += 1
        let task = Task<String, any Error> {
            _ = await previous?.result
            do {
                try Task.checkCancellation()
                let text = try await operation()
                try Task.checkCancellation()
                return text
            } catch {
                // Whatever the model throws when it is stopped, a stopped generation is a cancellation.
                if Task.isCancelled { throw CancellationError() }
                throw error
            }
        }
        current = (id, task)
        defer { if current?.id == id { current = nil } }
        do {
            return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        } catch is CancellationError {
            if Task.isCancelled { throw CancellationError() }
            throw AppleOnDeviceError.interrupted
        }
    }

    /// Cancels the running generation, if any.
    public func interrupt() {
        current?.task.cancel()
    }

    /// Whether a generation is running or waiting to start. For tests.
    var isBusy: Bool { current != nil }
}
