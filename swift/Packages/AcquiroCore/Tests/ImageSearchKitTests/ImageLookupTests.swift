import AIKit
import Foundation
import Synchronization
import Testing
@testable import ImageSearchKit

// Flutter's `_ImagesContentState._searchWithPlanning`: plan, fall back, search, and what the
// section says for each outcome.

private struct FakePlanner: ImageQueryPlanning {
    let answer: @Sendable () async throws -> String?
    func plan(for selection: AISelection) async throws -> String? { try await answer() }
}

private final class SearchLog: Sendable {
    let queries = Mutex<[ImageSearchQuery]>([])
}

private func word(_ glosses: [String]) -> AISelection {
    AISelection(selectedText: "羊", glosses: glosses, verseContext: "耶和华是我的牧者")
}

private let sheep = ImageResult(
    title: "Sheep", thumbnailURL: URL(string: "https://example.org/t.jpg")!, imageURL: URL(string: "https://example.org/i.jpg")!,
    sourceURL: URL(string: "https://example.org/p")!, provider: .bing)

private func lookup(
    planner: @escaping @Sendable () async throws -> String?,
    results: [ImageResult] = [sheep],
    failure: (any Error)? = nil,
    log: SearchLog = SearchLog(),
    sleep: @escaping @Sendable (Duration) async throws -> Void = { _ in try await Task.sleep(for: .seconds(60)) }
) -> ImageLookup {
    ImageLookup(planner: FakePlanner(answer: planner), search: { query in
        log.queries.withLock { $0.append(query) }
        if let failure { throw failure }
        return results
    }, sleep: sleep)
}

@Test func aPlannedQueryIsSearchedLoosely() async throws {
    let log = SearchLog()
    let outcome = try await lookup(planner: { "grazing sheep" }, log: log).run(word(["sheep"]))
    #expect(outcome == .images([sheep], query: ImageSearchQuery("grazing sheep", kind: .planned)))
    #expect(log.queries.withLock { $0 } == [ImageSearchQuery("grazing sheep", kind: .planned)])
}

/// A model that says the meaning has no picture is trusted: no fallback search.
@Test func aDeclinedPlanShowsNoPictureWithoutSearching() async throws {
    let log = SearchLog()
    let outcome = try await lookup(planner: { nil }, log: log).run(word(["sheep"]))
    #expect(outcome == .noPicture)
    #expect(outcome.message == "This meaning is hard to show in a picture.")
    #expect(!outcome.canRetry)
    #expect(log.queries.withLock { $0 }.isEmpty)
}

@Test func aFailedPlanSearchesAPlainMeaningStrictly() async throws {
    let log = SearchLog()
    let outcome = try await lookup(planner: { throw AppleOnDeviceError.generation }, log: log).run(word(["sheep"]))
    #expect(outcome == .images([sheep], query: ImageSearchQuery("sheep", kind: .dictionary)))
}

@Test func aFailedPlanWithAQualifiedMeaningSaysWhyAndOffersRetry() async throws {
    let log = SearchLog()
    let outcome = try await lookup(planner: { throw AppleOnDeviceError.unavailable(.appleIntelligenceNotEnabled) }, log: log)
        .run(word(["Lot (nephew of Abraham)"]))
    #expect(outcome == .cannotPlan(reason: AppleIntelligenceAvailability.appleIntelligenceNotEnabled.displayText))
    #expect(outcome.message.hasSuffix("Enable Apple Intelligence in your device settings."))
    #expect(outcome.canRetry)
    #expect(log.queries.withLock { $0 }.isEmpty)
}

/// Flutter gives the planner 12 seconds, then falls back.
@Test func aSlowPlanTimesOutIntoTheFallback() async throws {
    let waited = Mutex<Duration?>(nil)
    let outcome = try await lookup(planner: {
        try await Task.sleep(for: .seconds(60))
        return "late"
    }, sleep: { duration in waited.withLock { $0 = duration } }).run(word(["sheep"]))
    #expect(waited.withLock { $0 } == .seconds(12))
    #expect(outcome == .images([sheep], query: ImageSearchQuery("sheep", kind: .dictionary)))
}

@Test func emptyAndFailedSearchesSayWhatHappened() async throws {
    let empty = try await lookup(planner: { "sheep" }, results: []).run(word(["sheep"]))
    #expect(empty == .nothingFound(query: ImageSearchQuery("sheep", kind: .planned)))
    #expect(empty.message == "The image search found nothing for “sheep”.")
    #expect(!empty.canRetry)
    let offline = try await lookup(planner: { "sheep" }, failure: ImageSearchError.offline).run(word(["sheep"]))
    #expect(offline == .failed(.offline))
    #expect(offline.canRetry)
    #expect(offline.message == ImageSearchError.offline.message)
}

@MainActor @Test func theLoaderDropsAnOutcomeForAnEarlierWord() async throws {
    let gate = Mutex<CheckedContinuation<Void, Never>?>(nil)
    let loader = ImageLookupLoader { selection in
        if selection.selectedText == "slow" {
            await withCheckedContinuation { continuation in gate.withLock { $0 = continuation } }
        }
        return .noPicture
    }
    var slow = word(["sheep"])
    slow.selectedText = "slow"
    let fast = word(["sheep"])
    let first = Task { await loader.run(slow, attempt: UUID()) }
    while gate.withLock({ $0 == nil }) { await Task.yield() }
    await loader.run(fast, attempt: UUID())
    #expect(loader.phase(for: fast) == .done(.noPicture))
    gate.withLock { $0?.resume() }
    await first.value
    #expect(loader.phase(for: slow) == .loading)
    #expect(loader.phase(for: fast) == .done(.noPicture))
}

/// The dictionary's primary biblical sense of 神 (also 上帝) is exactly "God".
/// A syntactically valid action from the verse must never displace that selected meaning.
private struct UnrelatedImageGenerator: AIOnDeviceGenerating {
    func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        #"{"query":"hand-making"}"#
    }
}

@Test(arguments: ["神", "上帝"])
func theProperGodSenseSearchesForTheChristianGod(selectedText: String) async throws {
    let log = SearchLog()
    let lookup = ImageLookup(planner: ImageQueryPlanner(onDevice: UnrelatedImageGenerator()), search: { query in
        log.queries.withLock { $0.append(query) }
        return []
    })
    let selection = AISelection(selectedText: selectedText, glosses: ["God"], verseContext: "起初，\(selectedText)创造天地。")
    #expect(try await lookup.run(selection) == .nothingFound(query: ImageSearchQuery("Christian God", kind: .planned)))
    #expect(log.queries.withLock { $0 } == [ImageSearchQuery("Christian God", kind: .planned)])
}

private struct SenseImageGenerator: AIOnDeviceGenerating {
    let query: String
    func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: ["query": query]), as: UTF8.self)
    }
}

/// A proper dictionary label must not overwrite a different sense or a transcript selection.
@Test func biblicalGodAnchoringKeepsOtherSensesDistinct() async throws {
    let cases: [(AISelection, String)] = [
        (AISelection(selectedText: "圣灵", glosses: ["Holy Ghost", "Holy Spirit"], verseContext: "圣灵降临。"), "Holy Spirit"),
        (AISelection(selectedText: "神", glosses: ["god; deity"], verseContext: "他们事奉别神。"), "other gods"),
        (AISelection(selectedText: "神", glosses: ["God"], verseContext: "你不可有别的神。"), "other gods"),
        (AISelection(selectedText: "神", glosses: ["spirit"], verseContext: "神是一个精神概念。", isTranscript: true), "human spirit"),
        (AISelection(selectedText: "神", glosses: ["God"], verseContext: "他们谈起神。", isTranscript: true), "religious belief"),
    ]
    for (selection, expected) in cases {
        let lookup = ImageLookup(planner: ImageQueryPlanner(onDevice: SenseImageGenerator(query: expected)), search: { _ in [] })
        #expect(try await lookup.run(selection) == .nothingFound(query: ImageSearchQuery(expected, kind: .planned)))
    }
}
