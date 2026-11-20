import Foundation
import Observation

// What the definition sheet's AI section shows: the tool picker's labels, one request per
// word and tool, the answer as the section draws it, and the text for anything in the way.

extension AITask {
    /// The tool picker's order, as Flutter's `_AiToolPicker`.
    public static let panelOrder: [AITask] = [.explain, .examples, .breakdown, .translate]

    /// The tool picker's label.
    public var toolLabel: String {
        switch self {
        case .explain: "Explain"
        case .examples: "Examples"
        case .breakdown: "Sentence"
        case .translate: "Translate"
        }
    }

    /// The heading above an answer, as Flutter's `_AiContent` titles.
    public var answerTitle: String {
        switch self {
        case .explain: "Explain in context"
        case .examples: "Example sentences · AI"
        case .breakdown: "Sentence breakdown"
        case .translate: "Translate"
        }
    }

    /// The labels the answer is split by, for the tools that answer in labeled lines.
    var sectionLabels: [String]? {
        switch self {
        case .explain: ["Meaning", "Grammar", "Context"]
        case .translate: ["Word", "Verse", "Note"]
        case .examples, .breakdown: nil
        }
    }
}

/// One question to the model: everything `AIService.run` takes. Two equal requests ask the
/// same thing, so the sheet restarts only when one of these changes.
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

/// An answer, parsed the way Flutter's `_StructuredAiView` parses it for the tool.
public enum AIAnswerContent: Sendable, Equatable {
    /// Explain (Meaning, Grammar, Context) and Translate (Word, Verse, Note) as cards.
    case sections([LabeledSection])
    /// At most three sentence pairs.
    case examples([ExampleSentence])
    /// Examples came back with no usable pair. The answer was not cached, so asking again
    /// really asks again.
    case noExamples
    case breakdown([SentenceBreakdownItem])
    /// Any answer the tool's parser found nothing in, shown as it came, with bold kept.
    case plain([InlineSegment])

    /// Flutter's text when Examples has no pair to show, without its "Switch tabs and return to
    /// try again": the section offers Retry, as for every other failure.
    public static let noExamplesMessage = "Could not generate example sentences."

    /// The problem to show instead of the answer, with Retry, when the answer has nothing to show.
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

/// Something in the way of an answer: a setting that is missing, or a request that failed.
/// The message is Flutter's. Never contains a key or the selected text.
public struct AIProblem: Sendable, Equatable {
    public enum Recovery: Sendable, Equatable {
        /// Nothing to retry until a setting changes.
        case none
        /// Ask again: Flutter's Retry.
        case retryRequest
        /// Read the Keychain again first, since it may have refused while the phone was locked.
        case reloadKeys
        /// Ask Apple Intelligence again whether its model can run.
        case recheckOnDevice
    }

    public let message: String
    public let recovery: Recovery
    /// The message sends the reader to More → AI API, so the sheet offers to go there.
    public let opensSettings: Bool

    public init(message: String, recovery: Recovery, opensSettings: Bool) {
        self.message = message
        self.recovery = recovery
        self.opensSettings = opensSettings
    }

    /// Nil when the settings are ready.
    public init?(readiness: AIReadiness) {
        guard let hint = readiness.hint else { return nil }
        message = hint
        switch readiness {
        case .ready: return nil
        case .switchedOff, .needsKey, .needsModel: recovery = .none
        case .keyUnreadable: recovery = .reloadKeys
        // A phone that cannot run the model never will; anything else may change.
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

/// The AI section's answer for one request at a time. Port of Flutter's `_AiContentState`,
/// with the cancellation its `FutureBuilder` left out.
///
/// The sheet calls `run` from a task tied to the request (SwiftUI's `.task(id:)`), so a new
/// word, another tool, leaving the section and closing the sheet each cancel the request
/// that was running. A result that lands after its request was cancelled or replaced is
/// dropped, and `phase(for:)` never shows one request's answer under another.
///
/// Examples is the one tool whose answer can have nothing to show. With the on-device model,
/// which costs nothing and sends nothing, `run` asks once more by itself when the first answer
/// has no example sentence in it: the model's output varies from one request to the next, and
/// the first often does not follow the format. A cloud provider is paid for, so it is never
/// asked again except by the reader's Retry.
///
/// Each `run` names an attempt. A second `run` for the same request and attempt does not ask
/// again once it has an answer or a failure, so a task that SwiftUI restarts can never loop
/// on a failed paid request. Retry, and a section shown afresh, pass a new attempt. A second
/// `run` while the first is still loading waits on the same `AIService` flight, so the
/// network is asked once; it does not return early, because the first task may be the one
/// being cancelled.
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

    /// What to show for `request`: loading until its own answer or failure is in.
    public func phase(for request: AIRequest) -> Phase {
        guard let current, current.request == request else { return .loading }
        return current.phase
    }

    /// Asks for `request` and shows the outcome, unless the calling task is cancelled or a
    /// newer `run` starts first. Returns when the request ends either way, or at once when
    /// this attempt already has its outcome.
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
    /// Whether an answer with no example sentence is asked for again at once: only Examples, only
    /// with the on-device model.
    static func retriesAutomatically(_ request: AIRequest, text: String) -> Bool {
        request.task == .examples && request.configuration.provider == .apple
            && AIAnswerContent(task: .examples, text: text, selectedWord: request.selection.selectedText) == .noExamples
    }
}

extension AIError {
    /// The `AIError` for anything a request throws, as `AIError.message(for:)` words it.
    /// A cancellation nobody here asked for is a failure the reader can retry.
    public init(_ error: any Error) {
        if let error = error as? AIError { self = error; return }
        if let error = error as? URLError { self = error.code == .timedOut ? .timeout : .connection; return }
        self = .failed
    }
}
