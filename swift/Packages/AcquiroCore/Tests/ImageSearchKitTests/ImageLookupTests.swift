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
    #expect(outcome.message == "This meaning is hard to show clearly in a picture.")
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
        (AISelection(selectedText: "圣灵", glosses: ["holy spirit"], verseContext: "圣灵降临。"), "Holy Spirit"),
        (AISelection(selectedText: "神", glosses: ["god; deity"], verseContext: "他们事奉别神。"), "other gods"),
        (AISelection(selectedText: "神", glosses: ["God"], verseContext: "你不可有别的神。"), "other gods"),
        (AISelection(selectedText: "神", glosses: ["spirit"], verseContext: "神是一个精神概念。", isTranscript: true), "human spirit"),
        (AISelection(selectedText: "神", glosses: ["God"], verseContext: "他们谈起神。", isTranscript: true), "praying to God"),
    ]
    for (selection, expected) in cases {
        let lookup = ImageLookup(planner: ImageQueryPlanner(onDevice: SenseImageGenerator(query: expected)), search: { _ in [] })
        #expect(try await lookup.run(selection) == .nothingFound(query: ImageSearchQuery(expected, kind: .planned)))
    }
}

// MARK: Owner screenshots, Matthew 10:38–40 (2026-11-22)

/// Replays the Apple adapter's actual outputs for a selection, recorded on the Mac with the
/// bundled dictionary's glosses and the real verse. Each call takes the next answer.
private final class ReplayGenerator: AIOnDeviceGenerating, Sendable {
    private let answers: Mutex<[Result<String?, AppleOnDeviceError>]>
    let prompts = Mutex<[String]>([])
    init(_ answers: [Result<String?, AppleOnDeviceError>]) { self.answers = Mutex(answers) }
    func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String { fatalError("free text is not used") }
    func generateImageQuery(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        prompts.withLock { $0.append(prompt) }
        let next = answers.withLock { $0.isEmpty ? .success(nil) : $0.removeFirst() }
        let query = try next.get()
        return String(decoding: try JSONSerialization.data(withJSONObject: ["query": query as Any? ?? NSNull()]), as: UTF8.self)
    }
}

private let matthew10v38 = "不背着他的十字架跟从我的，也不配作我的门徒。"
private let matthew10v39 = "得着生命的，将要失丧生命；为我失丧生命的，将要得着生命。"
private let matthew10v40 = "人接待你们就是接待我；接待我就是接待那差我来的。"

private func run(_ selection: AISelection, _ answers: [Result<String?, AppleOnDeviceError>]) async throws
    -> (outcome: ImageLookupOutcome, searched: [ImageSearchQuery], prompts: [String]) {
    let log = SearchLog()
    let generator = ReplayGenerator(answers)
    let lookup = ImageLookup(planner: ImageQueryPlanner(onDevice: generator), search: { query in
        log.queries.withLock { $0.append(query) }
        return [sheep]
    })
    let outcome = try await lookup.run(selection)
    return (outcome, log.queries.withLock { $0 }, generator.prompts.withLock { $0 })
}

/// 失 "to lose": the model copied the prompt's own sheep example (4 of 4 live runs). A phrase
/// that names nothing from the selected meaning is asked for again, then never searched.
@Test func aPlanUnrelatedToTheSelectedMeaningIsNeverSearched() async throws {
    let lose = AISelection(selectedText: "失", glosses: ["to lose", "to miss", "to fail"], verseContext: matthew10v39)
    let result = try await run(lose, [.success("sheep"), .success("sheep")])
    #expect(result.searched.isEmpty)
    #expect(result.outcome == .noPicture)
    #expect(result.prompts.count == 2)
    #expect(result.prompts.allSatisfy { !$0.localizedCaseInsensitiveContains("sheep") })
    #expect(result.prompts.last?.contains("lose, miss, fail") == true)
}

/// A corrected second answer that names the meaning is searched.
@Test func anUnrelatedPlanIsAskedForAgainAndAGroundedOneSearched() async throws {
    let welcome = AISelection(selectedText: "接待", glosses: ["to receive; to entertain; to host (guests, visitors or clients)"],
                              verseContext: matthew10v40)
    let result = try await run(welcome, [.success("sheep"), .success("welcoming guests")])
    #expect(result.searched == [ImageSearchQuery("welcoming guests", kind: .planned)])
}

/// 接待: guided generation produced the string "null" (2 of 4 live runs). A sentinel is the
/// model declining, never a search for SQL and set theory.
@Test(arguments: ["null", "NULL", "None", "nil", "undefined", "no image"])
func aSentinelStringIsADeclineNotASearch(sentinel: String) async throws {
    let welcome = AISelection(selectedText: "接待", glosses: ["to receive; to entertain; to host (guests, visitors or clients)"],
                              verseContext: matthew10v40)
    let result = try await run(welcome, [.success(sentinel)])
    #expect(result.searched.isEmpty)
    #expect(result.outcome == .noPicture)
}

/// 丧生 "to die": Apple's guardrail refused the death verse (4 of 4), and the dictionary
/// fallback stripped "to" so "die" found dice. Asked again without the verse, the model can
/// name the action; refused again, a verb meaning is never searched bare.
@Test func aRefusedVerbMeaningIsAskedWithoutTheVerseAndNeverSearchedBare() async throws {
    let die = AISelection(selectedText: "丧生", glosses: ["to die", "to lose one's life"], verseContext: matthew10v39)
    let retried = try await run(die, [.failure(.refused), .success("person dying")])
    #expect(retried.searched == [ImageSearchQuery("person dying", kind: .planned)])
    #expect(!retried.prompts[1].contains("失丧生命"))
    let refused = try await run(die, [.failure(.refused), .failure(.refused)])
    #expect(refused.searched.isEmpty)
    #expect(refused.outcome == .noPicture)
}

/// 十字架, the owner's correct control: when the verse and the bare word are both refused,
/// the plain noun meaning "cross" is still searched from the dictionary.
@Test func aRefusedConcreteNounStillSearchesItsDictionaryMeaning() async throws {
    let cross = AISelection(selectedText: "十字架", glosses: ["cross", "crucifix", "yoke one has to endure"], verseContext: matthew10v38)
    let result = try await run(cross, [.failure(.refused), .failure(.refused)])
    #expect(result.searched == [ImageSearchQuery("cross", kind: .dictionary)])
}

/// An abstract meaning the model cannot name finds namesakes when searched bare ("pride"
/// found rainbow flags, "honor" found Honor phones), so it shows no useful picture instead.
@Test func anUngroundedPlanDoesNotFallBackToABareDictionaryWord() async throws {
    let pride = AISelection(selectedText: "骄傲", glosses: ["pride", "arrogance", "conceited"], verseContext: "那骄傲、狂妄")
    let result = try await run(pride, [.success("rainbow flag"), .success("rainbow flag")])
    #expect(result.searched.isEmpty)
    #expect(result.outcome == .noPicture)
    #expect(result.outcome.title == "No useful picture")
}

/// Grounding is about meaning, not one character: varied concrete, action, abstract and
/// name senses keep a phrase that names them and reject one that does not.
@Test func plansMustNameTheSelectedMeaningAcrossKindsOfWords() async throws {
    let grounded: [(String, [String], String)] = [
        ("羊", ["sheep; goat"], "grazing sheep"),
        ("十字架", ["cross", "crucifix"], "wooden cross"),
        ("祷告", ["to pray", "prayer"], "praying hands"),
        ("哭", ["to cry; to weep"], "weeping woman"),
        ("光", ["light; ray (CL:道[dào])", "bright; shiny"], "sunlight"),
        ("恩典", ["favor", "grace"], "divine grace"),
        ("门徒", ["disciple"], "disciples"),
        ("喂", ["to feed"], "feed lambs"),
        ("船", ["boat", "vessel", "ship"], "fishing boat"),
    ]
    for (word, glosses, query) in grounded {
        let result = try await run(AISelection(selectedText: word, glosses: glosses, verseContext: word), [.success(query)])
        #expect(result.searched == [ImageSearchQuery(query, kind: .planned)], "\(word) \(query)")
    }
    let unrelated: [(String, [String], String)] = [
        ("接待", ["to receive; to entertain; to host (guests, visitors or clients)"], "sheep"),
        ("丧生", ["to die", "to lose one's life"], "die"),
        ("爱", ["to love; to be fond of; to like", "affection"], "to love"),
        ("恩典", ["favor", "grace"], "open hands"),
        ("跟从", ["to follow"], "shepherd"),
        ("失", ["to lose", "to miss", "to fail"], "life lost"),
        ("爱", ["to love; to be fond of; to like", "affection"], "God's affection"),
    ]
    for (word, glosses, query) in unrelated {
        let result = try await run(AISelection(selectedText: word, glosses: glosses, verseContext: word), [.success(query), .success(query)])
        #expect(!result.searched.contains(ImageSearchQuery(query, kind: .planned)), "\(word) searched \(query)")
    }
}

/// Switching words while a plan is in flight: each word shows only its own outcome.
@MainActor @Test func aSlowPlanForOneWordNeverShowsUnderTheNextWord() async throws {
    let gate = Mutex<CheckedContinuation<Void, Never>?>(nil)
    let lose = AISelection(selectedText: "失", glosses: ["to lose"], verseContext: matthew10v39)
    let cross = AISelection(selectedText: "十字架", glosses: ["cross"], verseContext: matthew10v38)
    let loader = ImageLookupLoader { selection in
        if selection == lose {
            await withCheckedContinuation { continuation in gate.withLock { $0 = continuation } }
            return .images([sheep], query: ImageSearchQuery("sheep", kind: .planned))
        }
        return .images([sheep], query: ImageSearchQuery("cross", kind: .dictionary))
    }
    let first = Task { await loader.run(lose, attempt: UUID()) }
    while gate.withLock({ $0 == nil }) { await Task.yield() }
    await loader.run(cross, attempt: UUID())
    gate.withLock { $0?.resume() }
    await first.value
    #expect(loader.phase(for: cross) == .done(.images([sheep], query: ImageSearchQuery("cross", kind: .dictionary))))
    #expect(loader.phase(for: lose) == .loading)
}
