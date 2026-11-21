import AIKit
import Foundation
import Observation

/// Plans a picture search for a word in context. `ImageQueryPlanner` is the app's; tests
/// give a fake.
public protocol ImageQueryPlanning: Sendable {
    func plan(for selection: AISelection) async throws -> String?
}

extension ImageQueryPlanner: ImageQueryPlanning {}

/// What the Images section shows for a word.
public enum ImageLookupOutcome: Sendable, Equatable {
    case images([ImageResult], query: ImageSearchQuery)
    /// The search ran and found nothing.
    case nothingFound(query: ImageSearchQuery)
    /// The on-device model judged that this meaning has no useful picture, or could not name
    /// the meaning in a search phrase.
    case noPicture
    /// The on-device model could not plan a search, and the dictionary meaning was too
    /// qualified to search on its own. `reason` says why the model could not, when known.
    case cannotPlan(reason: String?)
    case failed(ImageSearchError)

    /// The heading of an outcome with no pictures.
    public var title: String {
        switch self {
        case .images: ""
        case .nothingFound: "No pictures for this word"
        case .noPicture: "No useful picture"
        case .cannotPlan: "No picture search for this meaning"
        case .failed: "Images unavailable"
        }
    }

    /// What to tell the reader when there are no pictures.
    public var message: String {
        switch self {
        case .images: ""
        case .nothingFound(let query): "The image search found nothing for “\(query.text)”."
        case .noPicture: "This meaning is hard to show clearly in a picture."
        case .cannotPlan(let reason):
            "Apple Intelligence could not suggest a picture search, and this meaning is too specific to search by its dictionary words alone."
                + (reason.map { " " + $0 } ?? "")
        case .failed(let error): error.message
        }
    }

    /// Whether asking again might help: a network failure or a planning failure can pass;
    /// an empty search or the model's judgement will not change.
    public var canRetry: Bool {
        switch self {
        case .failed, .cannotPlan: true
        case .images, .nothingFound, .noPicture: false
        }
    }
}

/// Flutter's `_searchWithPlanning`: ask the on-device model for a query (12 seconds at
/// most), search it loosely; if planning fails, search the first dictionary meaning strictly,
/// but only when it is plain (`ImageQueries.fallback`). A model that answers `null` is
/// trusted, with no fallback.
public struct ImageLookup: Sendable {
    public static let planningTimeout: Duration = .seconds(12)

    private let planner: any ImageQueryPlanning
    private let search: @Sendable (ImageSearchQuery) async throws -> [ImageResult]
    private let sleep: @Sendable (Duration) async throws -> Void

    /// `sleep` is how the planning timeout waits; tests replace it.
    public init(
        planner: any ImageQueryPlanning,
        search: @escaping @Sendable (ImageSearchQuery) async throws -> [ImageResult],
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.planner = planner
        self.search = search
        self.sleep = sleep
    }

    public init(planner: any ImageQueryPlanning, service: ImageSearchService) {
        self.init(planner: planner, search: { try await service.search($0) })
    }

    /// Throws only `CancellationError`.
    public func run(_ selection: AISelection) async throws -> ImageLookupOutcome {
        let query: ImageSearchQuery
        switch await plan(selection) {
        case .planned(let text):
            query = ImageSearchQuery(text, kind: .planned)
        case .declined:
            return .noPicture
        case .failed(let reason, let unpicturable):
            try Task.checkCancellation()
            guard let fallback = ImageQueries.fallback(glosses: selection.glosses, selectedText: selection.selectedText) else {
                // Asking again would get the same refusal or the same unrelated subject.
                return unpicturable ? .noPicture : .cannotPlan(reason: reason)
            }
            query = fallback
        }
        try Task.checkCancellation()
        do {
            let results = try await search(query)
            return results.isEmpty ? .nothingFound(query: query) : .images(results, query: query)
        } catch {
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            return .failed(ImageSearchError(error))
        }
    }

    private enum Plan: Sendable {
        case planned(String)
        case declined
        /// `unpicturable`: the guardrails refused the word even without its passage, which a
        /// retry will not change.
        case failed(reason: String?, unpicturable: Bool = false)
    }

    private func plan(_ selection: AISelection) async -> Plan {
        let planner = planner, sleep = sleep
        do {
            let query = try await withThrowingTaskGroup(of: String?.self) { group in
                group.addTask { try await planner.plan(for: selection) }
                group.addTask {
                    try await sleep(Self.planningTimeout)
                    throw PlanningTimeout()
                }
                defer { group.cancelAll() }
                return try await group.next() ?? nil
            }
            return query.map(Plan.planned) ?? .declined
        } catch let error as AppleOnDeviceError {
            switch error {
            case .unavailable(let availability): return .failed(reason: availability.displayText)
            case .unsupportedLanguage: return .failed(reason: "Apple AI does not support English on this device.")
            case .interrupted, .generation: return .failed(reason: nil)
            case .refused: return .failed(reason: nil, unpicturable: true)
            }
        } catch ImageQueryPlanError.ungrounded {
            // The model could not name the meaning even when told its words. That is mostly an
            // abstract meaning, whose bare dictionary word finds namesakes ("pride" found rainbow
            // flags, "honor" found Honor phones), so the dictionary is not searched either.
            return .declined
        } catch {
            return .failed(reason: nil)
        }
    }

    private struct PlanningTimeout: Error {}
}

/// The Images section's state, like `AIAnswerLoader`: one word at a time, a late outcome for
/// an earlier word or attempt is dropped, and a cancelled run leaves nothing behind.
@Observable @MainActor public final class ImageLookupLoader {
    public enum Phase: Sendable, Equatable {
        case loading
        case done(ImageLookupOutcome)
    }

    private var current: (selection: AISelection, attempt: UUID, phase: Phase)?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let perform: @Sendable (AISelection) async throws -> ImageLookupOutcome

    /// `perform` must stop with `CancellationError` when its task is cancelled.
    public init(perform: @escaping @Sendable (AISelection) async throws -> ImageLookupOutcome) {
        self.perform = perform
    }

    public convenience init(lookup: ImageLookup) {
        self.init { try await lookup.run($0) }
    }

    public func phase(for selection: AISelection) -> Phase {
        guard let current, current.selection == selection else { return .loading }
        return current.phase
    }

    /// Looks up pictures for `selection` unless this attempt already has its outcome.
    public func run(_ selection: AISelection, attempt: UUID) async {
        if let current, current.selection == selection, current.attempt == attempt, current.phase != .loading { return }
        generation += 1
        let id = generation
        current = (selection, attempt, .loading)
        let outcome: ImageLookupOutcome
        do { outcome = try await perform(selection) } catch { return }
        guard id == generation, !Task.isCancelled else { return }
        current = (selection, attempt, .done(outcome))
    }
}
