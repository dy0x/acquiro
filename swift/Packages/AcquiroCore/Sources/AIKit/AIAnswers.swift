import Foundation
import Observation

extension AITask {
    public static let panelOrder: [AITask] = [.explain, .examples, .breakdown, .translate]

    public var toolLabel: String {
        switch self {
        case .explain: "Explain"
        case .examples: "Examples"
        case .breakdown: "Sentence"
        case .translate: "Translate"
        }
    }

    public var answerTitle: String {
        switch self {
        case .explain: "Explain in context"
        case .examples: "Example sentences · AI"
        case .breakdown: "Sentence breakdown"
        case .translate: "Translate"
        }
    }

    var sectionLabels: [String]? {
        switch self {
        case .explain: ["Meaning", "Grammar", "Context"]
        case .translate: ["Word", "Verse", "Note"]
        case .examples, .breakdown: nil
        }
    }
}

public struct AIRequest: Sendable, Equatable {
    public var task: AITask
    public var selection: AISelection
    public var configuration: AIConfiguration
    public var nativeLanguage: AINativeLanguage

    public init(task: AITask, selection: AISelection, configuration: AIConfiguration, nativeLanguage: AINativeLanguage = .english) {
        self.task = task
        self.selection = selection
        self.configuration = configuration
        self.nativeLanguage = nativeLanguage
    }
}

public enum AIAnswerContent: Sendable, Equatable {
    case sections([LabeledSection])
    case examples([ExampleSentence])
    case noExamples
    case breakdown([SentenceBreakdownItem])
    case plain([InlineSegment])

    public static let noExamplesMessage = "Could not generate example sentences."

    public var problem: AIProblem? {
        switch self {
        case .noExamples: AIProblem(message: Self.noExamplesMessage, recovery: .retryRequest, opensSettings: false)
        case .sections, .examples, .breakdown, .plain: nil
        }
    }

    public init(task: AITask, text: String, selectedWord: String) {
        switch task {
        case .examples:
            let pairs = ExampleSentences.parseTolerant(text, selectedWord: selectedWord)
            self = pairs.isEmpty ? .noExamples : .examples(pairs)
        case .breakdown:
            let items = SentenceBreakdown.parse(text)
            self = items.isEmpty ? .plain(InlineMarkup.segments(in: text)) : .breakdown(items)
        case .explain, .translate:
            let sections = LabeledSections.parse(text, labels: task.sectionLabels ?? [])
            self = sections.isEmpty ? .plain(InlineMarkup.segments(in: text)) : .sections(sections)
        }
    }
}

public struct AIProblem: Sendable, Equatable {
    public enum Recovery: Sendable, Equatable {
        case none
        case retryRequest
        case reloadKeys
        case recheckOnDevice
    }

    public let message: String
    public let recovery: Recovery
    public let opensSettings: Bool

    public init(message: String, recovery: Recovery, opensSettings: Bool) {
        self.message = message
        self.recovery = recovery
        self.opensSettings = opensSettings
    }

    public init?(readiness: AIReadiness) {
        guard let hint = readiness.hint else { return nil }
        message = hint
        switch readiness {
        case .ready: return nil
        case .switchedOff, .needsKey, .needsModel: recovery = .none
        case .keyUnreadable: recovery = .reloadKeys
        case .unavailable(let availability): recovery = availability == .deviceNotEligible ? .none : .recheckOnDevice
        }
        opensSettings = hint.contains("More → AI API")
    }

    public init(error: AIError) {
        message = error.userMessage
        recovery = error == .keyUnreadable ? .reloadKeys : .retryRequest
        opensSettings = switch error {
        case .missingKey, .keyUnreadable, .missingModel, .unauthorized, .requestFailed, .failed: true
        case .selectionTooLong, .rateLimited, .unavailable, .invalidResponse, .responseLimit, .emptyResponse, .timeout, .connection: false
        }
    }
}

@Observable @MainActor public final class AIAnswerLoader {
    public enum Phase: Sendable, Equatable {
        case loading
        case answered(AIAnswerContent)
        case failed(AIError)
    }

    private var current: (request: AIRequest, attempt: UUID, phase: Phase)?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let perform: @Sendable (AIRequest) async throws -> String

    /// `perform` asks the model. It must stop with `CancellationError` when its task is
    /// cancelled, as `AIService.run` does.
    public init(perform: @escaping @Sendable (AIRequest) async throws -> String) {
        self.perform = perform
    }

    public convenience init(service: AIService) {
        self.init { request in
            try await service.run(request.task, for: request.selection, configuration: request.configuration,
                                  nativeLanguage: request.nativeLanguage)
        }
    }

    public func phase(for request: AIRequest) -> Phase {
        guard let current, current.request == request else { return .loading }
        return current.phase
    }

    public func run(_ request: AIRequest, attempt: UUID) async {
        if let current, current.request == request, current.attempt == attempt, current.phase != .loading { return }
        generation += 1
        let id = generation
        current = (request, attempt, .loading)
        let outcome: Result<String, any Error>
        do {
            var text = try await perform(request)
            if Self.retriesAutomatically(request, text: text), !Task.isCancelled {
                text = try await perform(request)
            }
            outcome = .success(text)
        } catch { outcome = .failure(error) }
        guard id == generation, !Task.isCancelled else { return }
        switch outcome {
        case .success(let text):
            current = (request, attempt, .answered(AIAnswerContent(task: request.task, text: text, selectedWord: request.selection.selectedText)))
        case .failure(let error):
            current = (request, attempt, .failed(AIError(error)))
        }
    }
}

extension AIAnswerLoader {
    static func retriesAutomatically(_ request: AIRequest, text: String) -> Bool {
        request.task == .examples && request.configuration.provider == .apple
            && AIAnswerContent(task: .examples, text: text, selectedWord: request.selection.selectedText) == .noExamples
    }
}

extension AIError {
    public init(_ error: any Error) {
        if let error = error as? AIError { self = error; return }
        if let error = error as? URLError { self = error.code == .timedOut ? .timeout : .connection; return }
        self = .failed
    }
}
