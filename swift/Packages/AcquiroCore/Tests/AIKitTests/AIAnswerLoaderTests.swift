import Foundation
import Synchronization
import Testing
@testable import AIKit
import SettingsKit

private func request(_ word: String, _ task: AITask = .explain, provider: AIProvider = .deepSeek) -> AIRequest {
    AIRequest(task: task,
              selection: AISelection(selectedText: word, reading: "", glosses: [], verseContext: "\(word)。"),
              configuration: provider == .deepSeek ? deepSeekConfig : AIConfiguration(provider: provider))
}

private final class ScriptedModel: Sendable {
    private let gates = Mutex<[String: Gate]>([:])
    private let replies = Mutex<[String: Result<String, AIError>]>([:])
    let calls = Counter()

    private func key(_ request: AIRequest) -> String { "\(request.selection.selectedText)|\(request.task.rawValue)" }

    private func gate(for key: String) -> Gate {
        gates.withLock { gates in
            if let gate = gates[key] { return gate }
            let gate = Gate()
            gates[key] = gate
            return gate
        }
    }

    func answer(_ word: String, _ task: AITask = .explain, with reply: Result<String, AIError>) async {
        let key = "\(word)|\(task.rawValue)"
        replies.withLock { $0[key] = reply }
        await gate(for: key).open()
    }

    func perform(_ request: AIRequest) async throws -> String {
        await calls.increment()
        let key = key(request)
        try await gate(for: key).wait()
        return try replies.withLock { $0[key]! }.get()
    }
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct AIAnswerLoaderTests {
    @Test func aRequestLoadsThenShowsItsAnswer() async {
        let model = ScriptedModel()
        let loader = AIAnswerLoader { try await model.perform($0) }
        let a = request("神")
        let running = Task { await loader.run(a, attempt: UUID()) }
        await model.calls.wait(for: 1)
        #expect(loader.phase(for: a) == .loading)
        await model.answer("神", with: .success("Meaning: God\nGrammar: noun\nContext: subject"))
        await running.value
        #expect(loader.phase(for: a) == .answered(.sections([
            LabeledSection(label: "Meaning", text: "God"),
            LabeledSection(label: "Grammar", text: "noun"),
            LabeledSection(label: "Context", text: "subject"),
        ])))
    }

    @Test func aNewerRequestWinsOverALateAnswerToAnOlderOne() async {
        let model = ScriptedModel()
        let loader = AIAnswerLoader { try await model.perform($0) }
        let first = request("神"), second = request("天")
        let old = Task { await loader.run(first, attempt: UUID()) }
        await model.calls.wait(for: 1)
        let new = Task { await loader.run(second, attempt: UUID()) }
        await model.calls.wait(for: 2)
        await model.answer("天", with: .success("heaven"))
        await new.value
        await model.answer("神", with: .success("God"))
        await old.value
        #expect(loader.phase(for: second) == .answered(.plain([InlineSegment("heaven", style: .plain)])))
        #expect(loader.phase(for: first) == .loading)
    }

    @Test func changingToolNeverShowsThePreviousToolsAnswer() async {
        let model = ScriptedModel()
        let loader = AIAnswerLoader { try await model.perform($0) }
        let explain = request("神", .explain), translate = request("神", .translate)
        await model.answer("神", .explain, with: .success("Meaning: God"))
        await loader.run(explain, attempt: UUID())
        let running = Task { await loader.run(translate, attempt: UUID()) }
        await model.calls.wait(for: 2)
        #expect(loader.phase(for: translate) == .loading)
        await model.answer("神", .translate, with: .success("Word: God"))
        await running.value
        #expect(loader.phase(for: translate) == .answered(.sections([LabeledSection(label: "Word", text: "God")])))
    }

    @Test func cancellingTheTaskStopsTheRequestAndShowsNoFailure() async {
        let model = ScriptedModel()
        let loader = AIAnswerLoader { try await model.perform($0) }
        let a = request("神")
        let running = Task { await loader.run(a, attempt: UUID()) }
        await model.calls.wait(for: 1)
        running.cancel()
        await running.value
        #expect(loader.phase(for: a) == .loading)
    }

    @Test func anAnswerThatLandsAfterCancellationIsDropped() async {
        let gate = DeafGate()
        let calls = Counter()
        let loader = AIAnswerLoader { _ in
            await calls.increment()
            await gate.wait()
            return "late"
        }
        let a = request("神")
        let running = Task { await loader.run(a, attempt: UUID()) }
        await calls.wait(for: 1)
        running.cancel()
        await gate.open()
        await running.value
        #expect(loader.phase(for: a) == .loading)
    }

    @Test func runningTheSameAttemptAgainDoesNotAskAgain() async {
        let transport = FakeTransport(reply: deepSeekReply("Meaning: God"))
        let loader = AIAnswerLoader(service: makeService(transport: transport))
        let a = request("神"), attempt = UUID()
        for _ in 0..<3 { await loader.run(a, attempt: attempt) }
        #expect(transport.callCount == 1)
        #expect(loader.phase(for: a) == .answered(.sections([LabeledSection(label: "Meaning", text: "God")])))
    }

    @Test func aFailureIsNotResentUntilANewAttempt() async {
        let transport = FakeTransport(reply: Reply(status: 401, "{}"))
        let loader = AIAnswerLoader(service: makeService(transport: transport))
        let a = request("神"), attempt = UUID()
        for _ in 0..<3 { await loader.run(a, attempt: attempt) }
        #expect(transport.callCount == 1)
        #expect(loader.phase(for: a) == .failed(.unauthorized))
        await loader.run(a, attempt: UUID())
        #expect(transport.callCount == 2)
    }

    @Test func aSecondRunWhileLoadingSharesTheRequest() async {
        let gate = Gate()
        let transport = FakeTransport { _ in
            try await gate.wait()
            return deepSeekReply("heaven")
        }
        let service = makeService(transport: transport)
        let loader = AIAnswerLoader(service: service)
        let a = request("天"), attempt = UUID()
        let first = Task { await loader.run(a, attempt: attempt) }
        await transport.started.wait(for: 1)
        let second = Task { await loader.run(a, attempt: attempt) }
        await eventually("both runs wait on one flight") { await service.waitingCallers == 2 }
        await gate.open()
        await first.value
        await second.value
        #expect(transport.callCount == 1)
        #expect(loader.phase(for: a) == .answered(.plain([InlineSegment("heaven", style: .plain)])))
    }

    @Test func retryAfterAFailureAsksAgain() async {
        let attempts = Mutex(0)
        let loader = AIAnswerLoader { _ in
            let attempt = attempts.withLock { $0 += 1; return $0 }
            if attempt == 1 { throw AIError.connection }
            return "Meaning: God"
        }
        let a = request("神")
        await loader.run(a, attempt: UUID())
        #expect(loader.phase(for: a) == .failed(.connection))
        await loader.run(a, attempt: UUID())
        #expect(loader.phase(for: a) == .answered(.sections([LabeledSection(label: "Meaning", text: "God")])))
        #expect(attempts.withLock { $0 } == 2)
    }

    @Test func errorsThatAreNotAIErrorsAreWordedAsFlutterWordsThem() async {
        let thrown: [any Error] = [URLError(.timedOut), URLError(.notConnectedToInternet), CancellationError(), CocoaError(.fileNoSuchFile)]
        for error in thrown {
            let loader = AIAnswerLoader { _ in throw error }
            await loader.run(request("神"), attempt: UUID())
            guard case .failed(let shown) = loader.phase(for: request("神")) else {
                Issue.record("\(error) was not shown as a failure")
                continue
            }
            #expect(shown.userMessage == AIError.message(for: error))
        }
    }

    @Test func steppingWordsThroughTheServiceCancelsTheFirstRequest() async {
        let gate = Gate()
        let transport = FakeTransport { seen in
            if seen.bodyText.contains("神") { try await gate.wait() }
            return deepSeekReply("heaven")
        }
        let loader = AIAnswerLoader(service: makeService(transport: transport))
        let first = request("神"), second = request("天")
        let old = Task { await loader.run(first, attempt: UUID()) }
        await transport.started.wait(for: 1)
        old.cancel()
        await old.value
        await loader.run(second, attempt: UUID())
        await transport.cancelled.wait(for: 1)
        #expect(loader.phase(for: second) == .answered(.plain([InlineSegment("heaven", style: .plain)])))
        #expect(loader.phase(for: first) == .loading)
        #expect(transport.callCount == 2)
    }
}

@Test func explainAndTranslateBecomeCardsWithTheirOwnLabels() {
    #expect(AIAnswerContent(task: .explain, text: "Meaning: **God**\nContext: subject", selectedWord: "神") == .sections([
        LabeledSection(label: "Meaning", text: "**God**"), LabeledSection(label: "Context", text: "subject"),
    ]))
    #expect(AIAnswerContent(task: .translate, text: "Word: God\nVerse: In the beginning\nMeaning: x", selectedWord: "神") == .sections([
        LabeledSection(label: "Word", text: "God"), LabeledSection(label: "Verse", text: "In the beginning\nMeaning: x"),
    ]))
}

@Test func anAnswerWithNoLabelsShowsAsTextWithBold() {
    let expected = AIAnswerContent.plain([InlineSegment("It means ", style: .plain), InlineSegment("God", style: .bold)])
    for task in [AITask.explain, .translate, .breakdown] {
        #expect(AIAnswerContent(task: task, text: "It means **God**", selectedWord: "神") == expected)
    }
}

@Test func examplesAreCappedAtThreeAndAnEmptyAnswerSaysSo() {
    let text = (1...4).map { "Source: 神\($0)。\nEnglish: God \($0)." }.joined(separator: "\n")
    guard case .examples(let pairs) = AIAnswerContent(task: .examples, text: text, selectedWord: "神") else {
        Issue.record("no examples")
        return
    }
    #expect(pairs.count == 3)
    #expect(AIAnswerContent(task: .examples, text: "Source: 神\nEnglish: God", selectedWord: "神") == .noExamples)
    #expect(AIAnswerContent(task: .examples, text: "Sorry.", selectedWord: "神") == .noExamples)
}

@Test func aBreakdownBecomesItsPhrases() {
    let content = AIAnswerContent(task: .breakdown, text: "Phrase: 起初; Meaning: In the beginning; Grammar: Time phrase.", selectedWord: "神")
    #expect(content == .breakdown([SentenceBreakdownItem(segment: "起初", meaning: "In the beginning", explanation: "Time phrase.")]))
}

private let everyError: [AIError] = [
    .selectionTooLong, .missingKey(.openAi), .missingKey(.deepSeek), .keyUnreadable, .missingModel, .unauthorized,
    .rateLimited, .unavailable, .requestFailed, .invalidResponse, .responseLimit, .emptyResponse, .timeout, .connection, .failed,
]

@Test func theSettingsButtonAppearsExactlyWhenTheMessageNamesMoreAIAPI() {
    for error in everyError {
        let problem = AIProblem(error: error)
        #expect(problem.opensSettings == error.userMessage.contains("More → AI API"), "\(error)")
        #expect(problem.message == error.userMessage)
    }
}

@Test func everyFailureCanBeRetriedAndAnUnreadableKeyIsReadAgainFirst() {
    for error in everyError {
        #expect(AIProblem(error: error).recovery == (error == .keyUnreadable ? .reloadKeys : .retryRequest), "\(error)")
    }
}

@Test func eachSettingsStateHasFlutterHintAndTheRightRecovery() {
    #expect(AIProblem(readiness: .ready(deepSeekConfig)) == nil)
    let cases: [(AIReadiness, AIProblem.Recovery)] = [
        (.switchedOff, .none), (.needsKey(.openAi), .none), (.needsModel(.deepSeek), .none), (.keyUnreadable, .reloadKeys),
        (.unavailable(.deviceNotEligible), .none), (.unavailable(.appleIntelligenceNotEnabled), .recheckOnDevice),
        (.unavailable(.modelNotReady), .recheckOnDevice), (.unavailable(.unavailable), .recheckOnDevice),
    ]
    for (readiness, recovery) in cases {
        let problem = AIProblem(readiness: readiness)
        #expect(problem?.message == readiness.hint)
        #expect(problem?.recovery == recovery, "\(readiness)")
        #expect(problem?.opensSettings == readiness.hint?.contains("More → AI API"), "\(readiness)")
    }
}

@Test func onlyAReadyCombinationAsksTheModel() {
    for premium in [false, true] {
        for provider in AIProvider.allCases {
            for key in [AIKeyState.notSaved, .saved, .unreadable] {
                for model in ["", "deepseek-flash"] {
                    for onDevice in AppleIntelligenceAvailability.allCases {
                        let settings = AISettings(provider: provider, openAiModel: model, deepSeekModel: model, premiumEnabled: premium)
                        let readiness = AIReadiness(settings: settings, key: key, onDevice: onDevice)
                        let ready = if case .ready = readiness { true } else { false }
                        #expect(ready == (AIProblem(readiness: readiness) == nil))
                        if !premium { #expect(readiness == .switchedOff) }
                        if ready { #expect(premium) }
                    }
                }
            }
        }
    }
}
