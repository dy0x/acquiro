import Foundation
import Synchronization
import Testing
@testable import AIKit
import SettingsKit

// Examples with no sentence in the answer: the on-device model is asked once more, by itself,
// because it costs nothing and sends nothing. A cloud provider is paid for and is never asked
// again except by the reader's Retry. Fakes only: no network, no key, no model.

private let good = "Source: 神爱世人。\nEnglish: God loves the world."
private let bad = "Sure! Here are some sentences for you. I hope they help."

/// An on-device model that gives one scripted answer per request.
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

    /// An answer in another shape the parser reads is an answer: no second request.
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

    /// Two bad answers: one automatic retry, then the failure with Retry. Retry asks anew.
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
        // The same attempt run again (SwiftUI restarting its task) does not ask again.
        await loader.run(request, attempt: attempt)
        #expect(await generator.calls.count == 2)
        // The reader's Retry is a new attempt.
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

    /// A failure is a failure: only an answer with no example is retried by itself.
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

    /// Leaving the word while the first answer is read: no second request.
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

    /// The service does not keep the answer with no example, so the second request really asks.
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
