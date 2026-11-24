import Foundation
import Synchronization
import Testing
@testable import AIKit
import SettingsKit

private let good = "Source: 神爱世人。\nEnglish: God loves the world."
private let bad = "Sure! Here are some sentences for you. I hope they help."

private final class ScriptedGenerator: AIOnDeviceGenerating {
    private let answers: Mutex<[String]>
    let calls = Counter()
    init(_ answers: [String]) { self.answers = Mutex(answers) }
    func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        await calls.increment()
        return answers.withLock { $0.isEmpty ? "" : $0.removeFirst() }
    }
}

private func examples(provider: AIProvider, word: String = "神") -> AIRequest {
    AIRequest(task: .examples,
              selection: AISelection(selectedText: word, reading: "shén", glosses: ["God"], verseContext: "起初神创造天地。"),
              configuration: provider == .apple ? AIConfiguration(provider: .apple) : deepSeekConfig)
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct AIExamplesRetryTests {
    private func loader(_ generator: ScriptedGenerator, transport: FakeTransport = FakeTransport(reply: deepSeekReply(bad))) -> AIAnswerLoader {
        AIAnswerLoader(service: makeService(transport: transport, onDevice: generator))
    }

    @Test func onDeviceAskedOnceMoreWhenTheFirstAnswerHasNoExample() async {
        let generator = ScriptedGenerator([bad, good])
        let loader = loader(generator)
        let request = examples(provider: .apple)
        await loader.run(request, attempt: UUID())
        #expect(await generator.calls.count == 2)
        #expect(loader.phase(for: request) == .answered(.examples([ExampleSentence(source: "神爱世人。", english: "God loves the world.")])))
    }

    @Test func aTolerantlyReadAnswerIsNotAskedAgain() async {
        let generator = ScriptedGenerator(["1. 神爱世人。\n   God loves the world.", good])
        let loader = loader(generator)
        let request = examples(provider: .apple)
        await loader.run(request, attempt: UUID())
        #expect(await generator.calls.count == 1)
        #expect(loader.phase(for: request) == .answered(.examples([ExampleSentence(source: "神爱世人。", english: "God loves the world.")])))
    }

    @Test func aGoodFirstAnswerIsNotAskedAgain() async {
        let generator = ScriptedGenerator([good, bad])
        let loader = loader(generator)
        await loader.run(examples(provider: .apple), attempt: UUID())
        #expect(await generator.calls.count == 1)
    }

    @Test func twoBadAnswersShowTheFailureWithRetryAndRetryAsksAgain() async {
        let generator = ScriptedGenerator([bad, bad, good])
        let loader = loader(generator)
        let request = examples(provider: .apple), attempt = UUID()
        await loader.run(request, attempt: attempt)
        #expect(await generator.calls.count == 2)
        guard case .answered(let content) = loader.phase(for: request), let problem = content.problem else {
            Issue.record("expected the failure state")
            return
        }
        #expect(problem.message == "Could not generate example sentences.")
        #expect(problem.recovery == .retryRequest && !problem.opensSettings)
        await loader.run(request, attempt: attempt)
        #expect(await generator.calls.count == 2)
        await loader.run(request, attempt: UUID())
        #expect(await generator.calls.count == 3)
        #expect(loader.phase(for: request) == .answered(.examples([ExampleSentence(source: "神爱世人。", english: "God loves the world.")])))
    }

    @Test func aCloudProviderIsNeverAskedAgainByItself() async {
        let transport = FakeTransport(reply: deepSeekReply(bad))
        let generator = ScriptedGenerator([good])
        let loader = loader(generator, transport: transport)
        let request = examples(provider: .deepSeek), attempt = UUID()
        await loader.run(request, attempt: attempt)
        #expect(transport.callCount == 1)
        #expect(loader.phase(for: request) == .answered(.noExamples))
        await loader.run(request, attempt: attempt)
        #expect(transport.callCount == 1)
        await loader.run(request, attempt: UUID())
        #expect(transport.callCount == 2)
        #expect(await generator.calls.count == 0)
    }

    @Test func otherToolsAreNotAskedAgain() async {
        let generator = ScriptedGenerator(["I could not explain it.", "Meaning: God"])
        let loader = loader(generator)
        var request = examples(provider: .apple)
        request.task = .explain
        await loader.run(request, attempt: UUID())
        #expect(await generator.calls.count == 1)
    }

    @Test func aFailedRequestIsNotAskedAgain() async {
        let calls = Mutex(0)
        let loader = AIAnswerLoader { _ in
            calls.withLock { $0 += 1 }
            throw AIError.failed
        }
        let request = examples(provider: .apple)
        await loader.run(request, attempt: UUID())
        #expect(calls.withLock { $0 } == 1)
        #expect(loader.phase(for: request) == .failed(.failed))
    }

    @Test func aCancelledRunDoesNotAskAgain() async {
        let calls = Mutex(0)
        let gate = Gate()
        let loader = AIAnswerLoader { _ in
            calls.withLock { $0 += 1 }
            try await gate.wait()
            return bad
        }
        let request = examples(provider: .apple)
        let running = Task { await loader.run(request, attempt: UUID()) }
        await eventually("the request started") { calls.withLock { $0 } == 1 }
        running.cancel()
        await running.value
        #expect(calls.withLock { $0 } == 1)
        #expect(loader.phase(for: request) == .loading)
    }

    @Test func theAnswerWithNoExampleIsNotKept() async {
        let generator = ScriptedGenerator([bad, good])
        let service = makeService(transport: FakeTransport(reply: Reply("{}")), onDevice: generator)
        let first = try? await service.run(.examples, for: examples(provider: .apple).selection, configuration: AIConfiguration(provider: .apple))
        let second = try? await service.run(.examples, for: examples(provider: .apple).selection, configuration: AIConfiguration(provider: .apple))
        #expect(first == bad)
        #expect(second == good)
        #expect(await generator.calls.count == 2)
    }

    @Test func theFailureStateCopyIsShortAndHasNoTabAdvice() {
        let problem = AIAnswerContent.noExamples.problem
        #expect(problem?.message == "Could not generate example sentences.")
        #expect(problem?.message.contains("tab") == false)
    }
}
