public enum AppleIntelligenceAvailability: Sendable, Equatable, CaseIterable {
    case available
    case deviceNotEligible
    case appleIntelligenceNotEnabled
    case modelNotReady
    case unavailable

    public var isAvailable: Bool { self == .available }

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

public enum AppleOnDeviceError: Error, Sendable, Equatable {
    case unavailable(AppleIntelligenceAvailability)
    case unsupportedLanguage
    case interrupted
    case generation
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
    public static let tokenCap = 360

    public static let answerLocale = "en"

    public static func responseTokens(for requested: Int) -> Int { min(requested, tokenCap) }
}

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

    public func interrupt() {
        current?.task.cancel()
    }

    var isBusy: Bool { current != nil }
}
