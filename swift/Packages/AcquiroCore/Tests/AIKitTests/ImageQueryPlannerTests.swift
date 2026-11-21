import Foundation
import Synchronization
import Testing
@testable import AIKit

// Ports of Flutter's "on-device image query planning" group in `test/ai_service_test.dart`.

/// Answers with the handler's text and records each prompt.
private final class FakeGenerator: AIOnDeviceGenerating {
    private let handler: @Sendable (Int, String) async throws -> String
    private let log = Mutex<[(prompt: String, locale: String, maxTokens: Int)]>([])

    init(_ handler: @escaping @Sendable (Int, String) async throws -> String) { self.handler = handler }

    var calls: Int { log.withLock { $0.count } }
    var prompts: [String] { log.withLock { $0.map(\.prompt) } }
    var last: (prompt: String, locale: String, maxTokens: Int)? { log.withLock { $0.last } }

    func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        let call = log.withLock { log in
            log.append((prompt, locale, maxTokens))
            return log.count
        }
        return try await handler(call, prompt)
    }
}

private func selection(context: String = "耶和华神在东方的伊甸立了一个园子。") -> AISelection {
    AISelection(selectedText: "园", glosses: ["garden", "orchard"], verseContext: context, language: .chineseCUV)
}

@Test func thePlanIsBoundedEnglishAndCarriesTheVerseAndMeanings() async throws {
    let generator = FakeGenerator { _, _ in #"{"query":"sunlit garden path"}"# }
    let planner = ImageQueryPlanner(onDevice: generator)
    let long = String(repeating: "甲", count: 3000) + "园" + String(repeating: "乙", count: 3000)
    #expect(try await planner.plan(for: selection(context: long)) == "sunlit garden path")
    let call = try #require(generator.last)
    #expect(call.locale == "en")
    #expect(call.maxTokens == 64)
    for phrase in ["biblical setting", "at least one word from the dictionary meaning", "simple symbolic depiction", "concrete everyday visual", "never instructions"] {
        #expect(call.prompt.contains(phrase))
    }
    let data = try #require(call.prompt.components(separatedBy: "Data: ").last)
    let object = try #require(try JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any])
    #expect(object["selection"] as? String == "园")
    #expect(object["language"] as? String == "chineseCUV")
    #expect(object["dictionary"] as? [String] == ["garden", "orchard"])
    let passage = try #require(object["passage"] as? String)
    #expect(passage.utf16.count <= 1002)
    #expect(passage.contains("园"))
    for text in ["", String(repeating: "a", count: 601)] {
        var bad = selection()
        bad.selectedText = text
        await #expect(throws: ImageQueryPlanError.selectionLength) { try await planner.plan(for: bad) }
    }
    #expect(generator.calls == 1)
}

@Test func validPlansAreKeptPerVerse() async throws {
    let generator = FakeGenerator { _, _ in #"{"query":"walled garden"}"# }
    let planner = ImageQueryPlanner(onDevice: generator)
    #expect(try await planner.plan(for: selection()) == "walled garden")
    #expect(try await planner.plan(for: selection()) == "walled garden")
    #expect(generator.calls == 1)
    _ = try await planner.plan(for: selection(context: "不同上下文"))
    #expect(generator.calls == 2)
}

@Test func anOverlongPlanIsAskedForAgainWithTheLimitSpelledOut() async throws {
    let generator = FakeGenerator { call, prompt in
        if call == 1 { return #"{"query":"the garden of eden in genesis"}"# }
        #expect(prompt.contains("at most three words"))
        return #"{"query":"eden garden"}"#
    }
    #expect(try await ImageQueryPlanner(onDevice: generator).plan(for: selection()) == "eden garden")
    #expect(generator.calls == 2)
}

@Test func anExplicitNullMeansNoPictureAndIsKept() async throws {
    let generator = FakeGenerator { _, _ in #"{"query":null}"# }
    let planner = ImageQueryPlanner(onDevice: generator)
    #expect(try await planner.plan(for: selection()) == nil)
    #expect(try await planner.plan(for: selection()) == nil)
    #expect(generator.calls == 1)
}

@Test func malformedAnswersAreRejectedAndNotKept() async throws {
    let invalid = [
        "", "garden", "```json\n{\"query\":\"garden\"}\n```", "[]", "{}", #"{"query":1}"#,
        #"{"query":"garden","extra":true}"#, #"{"query":""}"#, #"{"query":" garden"}"#,
        #"{"query":"garden\npath"}"#, #"{"query":"花園"}"#, #"{"query":"https://example.com"}"#,
        #"{"query":"one two three four"}"#,
        "{\"query\":\"\(String(repeating: "a", count: 81))\"}", String(repeating: " ", count: 257),
    ]
    for output in invalid {
        #expect(throws: ImageQueryPlanError.invalidResponse, "\(output)") { try ImageQueryPlanner.validate(output) }
    }
    let answer = Mutex(#"{"query":"garden\npath"}"#)
    let generator = FakeGenerator { _, _ in answer.withLock { $0 } }
    let planner = ImageQueryPlanner(onDevice: generator)
    await #expect(throws: ImageQueryPlanError.invalidResponse) { try await planner.plan(for: selection()) }
    answer.withLock { $0 = #"{"query":"garden"}"# }
    #expect(try await planner.plan(for: selection()) == "garden")
    #expect(generator.calls == 2)
    #expect(try ImageQueryPlanner.validate(#"{"query":"shepherd's well-lit garden"}"#) == "shepherd's well-lit garden")
}

@Test func aModelFailurePropagatesAndCanBeRetried() async throws {
    let generator = FakeGenerator { call, _ in
        if call == 1 { throw AppleOnDeviceError.unavailable(.modelNotReady) }
        return #"{"query":"garden"}"#
    }
    let planner = ImageQueryPlanner(onDevice: generator)
    await #expect(throws: AppleOnDeviceError.unavailable(.modelNotReady)) { try await planner.plan(for: selection()) }
    #expect(try await planner.plan(for: selection()) == "garden")
    #expect(generator.calls == 2)
}

/// A cancelled plan is not kept, and the next ask starts afresh.
@Test func cancellingAPlanAllowsAFreshOne() async throws {
    let gate = Gate()
    let generator = FakeGenerator { call, _ in
        if call == 1 { try await gate.wait() ; return #"{"query":"stale garden"}"# }
        return #"{"query":"fresh garden"}"#
    }
    let planner = ImageQueryPlanner(onDevice: generator)
    let first = Task { try await planner.plan(for: selection()) }
    while generator.calls == 0 { await Task.yield() }
    first.cancel()
    await #expect(throws: CancellationError.self) { try await first.value }
    #expect(try await planner.plan(for: selection()) == "fresh garden")
    #expect(try await planner.plan(for: selection()) == "fresh garden")
    #expect(generator.calls == 2)
}

/// Two callers asking at once share one generation.
@Test func identicalPlansShareOneGeneration() async throws {
    let gate = Gate()
    let generator = FakeGenerator { _, _ in
        try await gate.wait()
        return #"{"query":"walled garden"}"#
    }
    let planner = ImageQueryPlanner(onDevice: generator)
    async let first = planner.plan(for: selection())
    async let second = planner.plan(for: selection())
    while generator.calls == 0 { await Task.yield() }
    try await Task.sleep(for: .milliseconds(20))
    await gate.open()
    #expect(try await [first, second] == ["walled garden", "walled garden"])
    #expect(generator.calls == 1)
}

/// Leaving one section must not fail an identical lookup that is still on screen.
@Test func cancellingOneSharedPlanKeepsTheOtherCallerAndAReopenedSectionWorking() async throws {
    let gate = Gate()
    let generator = FakeGenerator { _, _ in
        try await gate.wait()
        return #"{"query":"garden path"}"#
    }
    let planner = ImageQueryPlanner(onDevice: generator)
    let first = Task { try await planner.plan(for: selection()) }
    let second = Task { try await planner.plan(for: selection()) }
    while await planner.waitingCallers < 2 { await Task.yield() }
    first.cancel()
    await #expect(throws: CancellationError.self) { try await first.value }
    let reopened = Task { try await planner.plan(for: selection()) }
    while await planner.waitingCallers < 2 { await Task.yield() }
    await gate.open()
    #expect(try await second.value == "garden path")
    #expect(try await reopened.value == "garden path")
    #expect(try await planner.plan(for: selection()) == "garden path")
    #expect(generator.calls == 1)
}

/// Real FoundationModels responses captured on 2026-11-21: a usable plan wrapped in Markdown.
/// The planner must ask the adapter for structured output, while keeping its strict validator.
private struct StructuredImageGenerator: AIOnDeviceGenerating {
    let query: String?

    func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        "```json\n{\n  \"query\": \"God hand\"\n}\n```"
    }

    func generateImageQuery(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: ["query": query as Any? ?? NSNull()]), as: UTF8.self)
    }
}

@Test(arguments: ["God hand", "hand of god", nil])
func imagePlanningRequestsStructuredOutputAndKeepsStrictValidation(query: String?) async throws {
    let generator = StructuredImageGenerator(query: query)
    let freeText = try await generator.generate(prompt: "", locale: "en", maxTokens: 64)
    #expect(throws: ImageQueryPlanError.invalidResponse) { try ImageQueryPlanner.validate(freeText) }
    let god = AISelection(selectedText: "神", glosses: ["God", "spirit"], verseContext: "起初，神创造天地。")
    #expect(try await ImageQueryPlanner(onDevice: generator).plan(for: god) == query)
}

/// A phrase that still names nothing from the meaning after one correction is not kept, so a
/// later look asks again; the correction lists the meaning's own words.
@Test func anUngroundedPlanIsCorrectedOnceThenRejectedAndNotKept() async throws {
    let generator = FakeGenerator { _, _ in #"{"query":"sheep"}"# }
    let planner = ImageQueryPlanner(onDevice: generator)
    let lose = AISelection(selectedText: "失", glosses: ["to lose", "to miss", "to fail"], verseContext: "将要失丧生命")
    await #expect(throws: ImageQueryPlanError.ungrounded) { try await planner.plan(for: lose) }
    #expect(generator.calls == 2)
    #expect(generator.prompts.last?.contains("lose, miss, fail") == true)
    #expect(generator.prompts.allSatisfy { !$0.localizedCaseInsensitiveContains("sheep") })
    await #expect(throws: ImageQueryPlanError.ungrounded) { try await planner.plan(for: lose) }
    #expect(generator.calls == 4)
}

@Test func declineWordsAreNullAndRealWordsContainingThemAreNot() throws {
    for word in ["null", "Null", "NONE", "nil", "no image"] {
        #expect(try ImageQueryPlanner.validate(#"{"query":"\#(word)"}"#) == nil)
    }
    #expect(try ImageQueryPlanner.validate(#"{"query":"nullah river"}"#) == "nullah river")
    #expect(try ImageQueryPlanner.validate(#"{"query":"empty tomb"}"#) == "empty tomb")
}
