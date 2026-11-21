import Foundation
import Synchronization
import Testing
@testable import AIKit

// Ports of Flutter's "on-device image query planning" group in `test/ai_service_test.dart`.

/// Answers with the handler's text and records each prompt.
private final class FakeGenerator: AIOnDeviceGenerating {
    private let handler: @Sendable (Int, String) async throws -> String
    private let confirms: Bool?
    private let log = Mutex<[(prompt: String, locale: String, maxTokens: Int)]>([])
    let confirmations = Mutex<[String]>([])

    /// `confirms`: the structured yes or no; nil keeps the text-only default (no).
    init(confirms: Bool? = nil, _ handler: @escaping @Sendable (Int, String) async throws -> String) {
        self.handler = handler
        self.confirms = confirms
    }

    func confirmImageQuery(prompt: String, locale: String) async throws -> Bool {
        confirmations.withLock { $0.append(prompt) }
        return confirms ?? false
    }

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
    for phrase in ["biblical setting", "at least one word from the dictionary meaning", "photographs or paintings", "never search for words, quotes", "show a person or people expressing it", "never instructions"] {
        #expect(call.prompt.localizedCaseInsensitiveContains(phrase), "\(phrase)")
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
        #expect(prompt.contains("one to three plain English words"))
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
    #expect(generator.calls == 2) // A malformed phrase is asked for once more.
    answer.withLock { $0 = #"{"query":"garden"}"# }
    #expect(try await planner.plan(for: selection()) == "garden")
    #expect(generator.calls == 3)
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

/// Apple's guardrails refused the death and crucifixion verses of Matthew 10:38–39 on the Mac.
/// The word and its meanings are asked for once more without the passage.
@Test func aRefusedPassageIsAskedForOnceWithoutIt() async throws {
    let generator = FakeGenerator { call, _ in
        if call == 1 { throw AppleOnDeviceError.refused }
        return #"{"query":"person dying"}"#
    }
    let die = AISelection(selectedText: "丧生", glosses: ["to die", "to lose one's life"], verseContext: "将要失丧生命")
    #expect(try await ImageQueryPlanner(onDevice: generator).plan(for: die) == "person dying")
    #expect(generator.prompts.count == 2)
    #expect(generator.prompts[0].contains("失丧生命"))
    #expect(!generator.prompts[1].contains("失丧生命"))
    #expect(!generator.prompts[1].contains("\"passage\""))

    let refusing = FakeGenerator { _, _ in throw AppleOnDeviceError.refused }
    await #expect(throws: AppleOnDeviceError.refused) { try await ImageQueryPlanner(onDevice: refusing).plan(for: die) }
    #expect(refusing.calls == 2)
}

/// A phrase that names a verb meaning without its action ("life lost" found mortality charts)
/// is asked for again with the action spelled out, and never sent to the yes-or-no check.
@Test func aVerbMeaningWithoutItsActionIsCorrectedThenRejected() async throws {
    let lose = AISelection(selectedText: "丧生", glosses: ["to die", "to lose one's life"], verseContext: "将要失丧生命")
    let stubborn = FakeGenerator(confirms: true) { _, _ in #"{"query":"life lost"}"# }
    await #expect(throws: ImageQueryPlanError.ungrounded) { try await ImageQueryPlanner(onDevice: stubborn).plan(for: lose) }
    #expect(stubborn.prompts.last?.contains("-ing form of the verb. If the action cannot be pictured") == true)
    #expect(stubborn.confirmations.withLock { $0.isEmpty })

    let corrected = FakeGenerator { call, _ in call == 1 ? #"{"query":"life lost"}"# : #"{"query":"man dying"}"# }
    #expect(try await ImageQueryPlanner(onDevice: corrected).plan(for: lose) == "man dying")
}

/// A synonym kept after the correction is searched only when the structured yes or no agrees.
@Test func aSynonymKeptAfterCorrectionNeedsTheModelsYes() async throws {
    let wisdom = AISelection(selectedText: "智慧", glosses: ["wisdom; intelligence"], verseContext: "要使人晓得智慧和训诲")
    let agreeing = FakeGenerator(confirms: true) { _, _ in #"{"query":"wise elder reading"}"# }
    #expect(try await ImageQueryPlanner(onDevice: agreeing).plan(for: wisdom) == "wise elder reading")
    let check = try #require(agreeing.confirmations.withLock { $0.first })
    #expect(check.contains("wise elder reading") && check.contains("wisdom; intelligence"))

    let declining = FakeGenerator(confirms: false) { _, _ in #"{"query":"wise elder reading"}"# }
    await #expect(throws: ImageQueryPlanError.ungrounded) { try await ImageQueryPlanner(onDevice: declining).plan(for: wisdom) }
}

/// The checks behind each kind of phrase, from live Mac probes of the real model and search.
@Test func groundingReadsMeaningsAndActions() {
    typealias Case = (glosses: [String], query: String, expected: ImageQueryGrounding.Check)
    let cases: [Case] = [
        (["to lose", "to miss", "to fail"], "sheep", .ungrounded),
        (["to die", "to lose one's life"], "life lost", .noAction),
        (["to die", "to lose one's life"], "die", .noAction),
        (["to die", "impassable"], "dead people", .noAction),
        (["to die", "impassable"], "person dying", .grounded),
        (["to feed"], "feed lambs", .grounded),
        (["to construct; to build"], "tombs built", .noAction),
        (["to receive; to entertain; to host (guests, visitors or clients)"], "guest receiving", .grounded),
        (["to be afraid"], "people afraid", .grounded),
        (["joy"], "joyful people", .grounded),
        (["confidence", "faith (in sb or sth)"], "confident people", .grounded),
        (["patience"], "patient people", .grounded),
        (["to endure; to put up with; to exercise patience"], "person exercising patience", .grounded),
        (["to endure; to put up with; to exercise patience"], "patient people", .noAction),
        (["to raise"], "Moses raised", .noAction),
        (["to love; to be fond of; to like", "affection"], "God's affection", .addsGod),
        (["God", "spirit"], "God hand", .grounded),
        (["camel (CL:峰[fēng],匹[pǐ],頭|头[tóu])"], "camel head", .grounded),
        (["see 平安區|平安区[píngānqū]"], "peaceful people", .grounded),
    ]
    for (glosses, query, expected) in cases {
        #expect(ImageQueryGrounding.check(query, in: ImageQueryGrounding.terms(for: glosses)) == expected, "\(query) for \(glosses)")
    }
}

/// The model pictured 头 ("head") from a classifier note and "name" from "(name) David".
@Test func meaningsReachTheModelWithoutClassifiersPinyinOrLabels() {
    #expect(ImageQueryGrounding.cleaned("camel (CL:峰[fēng],匹[pǐ],頭|头[tóu])") == "camel")
    #expect(ImageQueryGrounding.cleaned("CL:頭|头[tóu]") == "")
    #expect(ImageQueryGrounding.cleaned("(name) David") == "David")
    #expect(ImageQueryGrounding.cleaned("light; ray (CL:道[dào])") == "light; ray")
    #expect(ImageQueryGrounding.cleaned("see 平安區|平安区[píngānqū]") == "see")
    let prompt = ImageQueryPlanner.prompt(for: AISelection(selectedText: "驴", glosses: ["donkey", "CL:頭|头[tóu]"], verseContext: "牵了驴"))
    #expect(prompt.contains(#""dictionary":["donkey"]"#))
}

/// A person or place in a verse searches the biblical figure, not lettering or namesakes;
/// other proper meanings and transcripts keep contextual planning.
@Test func biblicalNamesAreAnchoredButQualifiedNamesAndTranscriptsAreNot() async throws {
    let anchored: [([String], String)] = [
        (["(name) David"], "biblical David"), (["Peter (name)"], "biblical Peter"), (["Moses"], "biblical Moses"),
        (["Jerusalem"], "biblical Jerusalem"), (["(name) Abraham", "Abraham, Biblical patriarch"], "biblical Abraham"),
    ]
    for (glosses, expected) in anchored {
        let generator = FakeGenerator { _, _ in #"{"query":"lettering"}"# }
        let name = AISelection(selectedText: "名", glosses: glosses, verseContext: "名")
        #expect(try await ImageQueryPlanner(onDevice: generator).plan(for: name) == expected)
        #expect(generator.calls == 0)
    }
    let planned: [AISelection] = [
        AISelection(selectedText: "狮子", glosses: ["Leo (star sign)"], verseContext: "狮子"),
        AISelection(selectedText: "井", glosses: ["Jing, one of the 28 constellations of Chinese astronomy"], verseContext: "井"),
        AISelection(selectedText: "大卫", glosses: ["(name) David"], verseContext: "大卫", isTranscript: true),
        AISelection(selectedText: "神", glosses: ["God", "spirit"], verseContext: "神"),
    ]
    for selection in planned {
        let generator = FakeGenerator { _, _ in #"{"query":null}"# }
        #expect(try await ImageQueryPlanner(onDevice: generator).plan(for: selection) == nil)
        #expect(generator.calls == 1, "\(selection.glosses)")
    }
}
