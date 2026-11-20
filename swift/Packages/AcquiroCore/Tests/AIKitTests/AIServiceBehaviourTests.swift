import CredentialsKit
import Foundation
import Testing
import SettingsKit
import Synchronization
@testable import AIKit

/// The cache, sharing and cancellation rules, and each way a request can fail.
@Suite(.timeLimit(.minutes(1))) struct AIServiceBehaviourTests {
    private func selection(_ n: Int) -> AISelection {
        AISelection(selectedText: "字\(n)", reading: "zi", glosses: ["word \(n)"], verseContext: "上下文\(n)")
    }

    // MARK: Cache

    @Test func aFinishedAnswerIsServedFromTheCacheUntilTheRequestChanges() async throws {
        let transport = FakeTransport { $0.url.host == "api.deepseek.com" ? deepSeekReply("Result") : openAIReply("Result") }
        let service = makeService(transport: transport)
        _ = try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        _ = try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        #expect(transport.callCount == 1)
        // A different task, model, passage or provider is a different request.
        _ = try await service.run(.explain, for: godSelection(), configuration: AIConfiguration(provider: .deepSeek, model: "deepseek-v4-pro"))
        _ = try await service.run(.explain, for: godSelection(context: "别的上下文"), configuration: deepSeekConfig)
        _ = try await service.run(.explain, for: godSelection(), configuration: openAIConfig)
        #expect(transport.callCount == 4)
    }

    @Test func theCacheHoldsOneHundredTwentyEightAnswersAndDropsTheOldestFirst() async throws {
        let transport = FakeTransport(reply: deepSeekReply("Result"))
        let service = makeService(transport: transport)
        for n in 0..<129 { _ = try await service.run(.explain, for: selection(n), configuration: deepSeekConfig) }
        #expect(await service.cachedKeys.count == AIResultCache.capacity)
        #expect(AIResultCache.capacity == 128)
        #expect(transport.callCount == 129)
        // Entry 0 was dropped; entry 1 is still held.
        _ = try await service.run(.explain, for: selection(1), configuration: deepSeekConfig)
        #expect(transport.callCount == 129)
        _ = try await service.run(.explain, for: selection(0), configuration: deepSeekConfig)
        #expect(transport.callCount == 130)
    }

    @Test func aHitRefreshesAnEntryLikeFlutter() async throws {
        let transport = FakeTransport(reply: deepSeekReply("Result"))
        let service = makeService(transport: transport)
        for n in 0..<128 { _ = try await service.run(.explain, for: selection(n), configuration: deepSeekConfig) }
        _ = try await service.run(.explain, for: selection(0), configuration: deepSeekConfig)  // hit: 0 is now newest
        _ = try await service.run(.explain, for: selection(128), configuration: deepSeekConfig)  // evicts 1, not 0
        let before = transport.callCount
        _ = try await service.run(.explain, for: selection(0), configuration: deepSeekConfig)
        #expect(transport.callCount == before)
        _ = try await service.run(.explain, for: selection(1), configuration: deepSeekConfig)
        #expect(transport.callCount == before + 1)
    }

    @Test func examplesWithNoUsablePairAreReturnedButNotKept() async throws {
        let transport = FakeTransport(reply: deepSeekReply("I cannot write examples."))
        let service = makeService(transport: transport)
        for _ in 0..<2 {
            #expect(try await service.run(.examples, for: godSelection(), configuration: deepSeekConfig) == "I cannot write examples.")
        }
        #expect(transport.callCount == 2)
        // The same text for another task is an ordinary answer and is kept.
        for _ in 0..<2 { _ = try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) }
        #expect(transport.callCount == 3)
    }

    @Test func examplesWithAPairAreKept() async throws {
        let transport = FakeTransport(reply: deepSeekReply("Source: 我爱神。\nEnglish: I love God."))
        let service = makeService(transport: transport)
        for _ in 0..<2 { _ = try await service.run(.examples, for: godSelection(), configuration: deepSeekConfig) }
        #expect(transport.callCount == 1)
    }

    // MARK: In-flight sharing and concurrency

    @Test func manyCallersAskingTheSameThingShareOneRequestAndOneFailure() async throws {
        let gate = Gate()
        let transport = FakeTransport { _ in
            try await gate.wait()
            return Reply(status: 503, "down")
        }
        let service = makeService(transport: transport)
        let callers = (0..<20).map { _ in
            Task { await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) } }
        }
        await transport.started.wait(for: 1)
        // Every caller has joined before the answer arrives.
        await eventually("all 20 callers wait on the request") { await service.waitingCallers == 20 }
        await gate.open()
        for caller in callers { #expect(await caller.value == .unavailable) }
        #expect(transport.callCount == 1)
        #expect(await service.runningRequests == 0)
        // A failure is not kept, so the next call asks again.
        _ = await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) }
        #expect(transport.callCount == 2)
    }

    @Test func concurrentCallersWithMixedRequestsEachGetTheirOwnAnswer() async throws {
        let transport = FakeTransport { seen in
            let content = (seen.json["messages"] as? [[String: String]])?.first?["content"] ?? ""
            let n = content.contains("字0") ? "zero" : content.contains("字1") ? "one" : "two"
            return deepSeekReply("answer \(n)")
        }
        let service = makeService(transport: transport)
        let results = await withTaskGroup(of: (Int, String).self) { group in
            for caller in 0..<60 {
                group.addTask {
                    let n = caller % 3
                    let answer = (try? await service.run(.explain, for: AISelection(selectedText: "字\(n)", verseContext: "同"), configuration: deepSeekConfig)) ?? "failed"
                    return (n, answer)
                }
            }
            return await group.reduce(into: [(Int, String)]()) { $0.append($1) }
        }
        let names = ["zero", "one", "two"]
        #expect(results.count == 60)
        #expect(results.allSatisfy { $0.1 == "answer \(names[$0.0])" })
        #expect(transport.callCount <= 60 && transport.callCount >= 3)
        #expect(await service.cachedKeys.count == 3)
    }

    // MARK: Cancellation

    @Test func cancellingOneCallerLeavesTheSharedRequestRunningForTheOthers() async throws {
        let gate = Gate()
        let transport = FakeTransport { _ in
            try await gate.wait()
            return deepSeekReply("Shared answer")
        }
        let service = makeService(transport: transport)
        let leaving = Task { try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) }
        let staying = Task { try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) }
        await transport.started.wait(for: 1)
        await eventually("both callers wait on the request") { await service.waitingCallers == 2 }
        leaving.cancel()
        await #expect(throws: CancellationError.self) { try await leaving.value }
        // The request is still going, and was not cancelled.
        #expect(await service.runningRequests == 1)
        #expect(await transport.cancelled.count == 0)
        await gate.open()
        #expect(try await staying.value == "Shared answer")
        #expect(transport.callCount == 1)
        // And its answer was kept.
        _ = try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        #expect(transport.callCount == 1)
    }

    @Test func cancellingEveryCallerCancelsTheRequestAndAllowsARetry() async throws {
        let gate = Gate()
        let transport = FakeTransport { seen in
            try await gate.wait()
            return deepSeekReply("late")
        }
        let service = makeService(transport: transport)
        let callers = (0..<3).map { _ in Task { try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) } }
        await transport.started.wait(for: 1)
        await eventually("all three callers wait on the request") { await service.waitingCallers == 3 }
        callers.forEach { $0.cancel() }
        for caller in callers { await #expect(throws: CancellationError.self) { try await caller.value } }
        await transport.cancelled.wait(for: 1)
        #expect(await service.runningRequests == 0)
        #expect(await service.cachedKeys.isEmpty)
        // A retry asks again and gets an answer.
        await gate.open()
        #expect(try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) == "late")
        #expect(transport.callCount == 2)
    }

    @Test func aRequestThatFinishesAfterEveryoneLeftIsNeitherKeptNorGivenToTheRetry() async throws {
        let stale = DeafGate()
        let fresh = Gate()
        let attempts = Mutex(0)
        let transport = FakeTransport { _ in
            if attempts.withLock({ $0 += 1; return $0 }) == 1 {
                await stale.wait()  // ignores cancellation, as a stuck connection might
                return deepSeekReply("stale answer")
            }
            try await fresh.wait()
            return deepSeekReply("fresh answer")
        }
        let service = makeService(transport: transport)
        let first = Task { try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) }
        await transport.started.wait(for: 1)
        first.cancel()
        await #expect(throws: CancellationError.self) { try await first.value }
        let retry = Task { try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) }
        await transport.started.wait(for: 2)
        await stale.open()
        // The abandoned request reports back, and is ignored.
        await eventually("the abandoned request has reported back") { await service.finishedRequests == 1 }
        // The late answer did not complete the retry or enter the cache.
        #expect(await service.cachedKeys.isEmpty)
        #expect(await service.runningRequests == 1)
        await fresh.open()
        #expect(try await retry.value == "fresh answer")
        #expect(try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) == "fresh answer")
    }

    @Test func aCallerCancelledBeforeItStartsNeverSendsAnything() async throws {
        let transport = FakeTransport(reply: deepSeekReply("x"))
        let service = makeService(transport: transport)
        let task = Task {
            while !Task.isCancelled { await Task.yield() }
            return try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(transport.callCount == 0)
    }

    // MARK: Failures

    @Test func aSlowProviderTimesOutAndTheRequestIsCancelled() async throws {
        let gate = Gate()
        let transport = FakeTransport { _ in
            try await gate.wait()
            return deepSeekReply("never")
        }
        let service = makeService(transport: transport, timeout: .seconds(45), sleep: { duration in
            #expect(duration == .seconds(45))  // Flutter waits 45 seconds
        })
        let error = await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) }
        #expect(error == .timeout)
        #expect(AIError.timeout.userMessage == "AI took too long. Tap Retry to try again.")
        await transport.cancelled.wait(for: 1)
        #expect(await service.cachedKeys.isEmpty)
    }

    @Test(arguments: [
        (URLError(.notConnectedToInternet), AIError.connection), (URLError(.cannotFindHost), .connection),
        (URLError(.networkConnectionLost), .connection), (URLError(.secureConnectionFailed), .connection),
        (URLError(.badServerResponse), .connection), (URLError(.timedOut), .timeout),
    ] as [(URLError, AIError)])
    func networkErrorsMapToFlutterMessages(error: URLError, expected: AIError) async throws {
        let transport = FakeTransport { _ in throw error }
        let service = makeService(transport: transport)
        #expect(await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: openAIConfig) } == expected)
    }

    @Test func aCancelledURLSessionTaskNobodyAskedToCancelIsAConnectionFailure() async throws {
        let transport = FakeTransport { _ in throw URLError(.cancelled) }
        let service = makeService(transport: transport)
        #expect(await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: openAIConfig) } == .connection)
    }

    @Test func aCallerWhoNeverCancelledDoesNotSeeACancellationWhenAnotherLeaves() async throws {
        // The transport is cancelled by the system (not by us) while two callers wait. Neither
        // asked for it, so both get the connection error.
        let gate = Gate()
        let transport = FakeTransport { _ in
            try await gate.wait()
            throw URLError(.cancelled)
        }
        let service = makeService(transport: transport)
        let callers = (0..<2).map { _ in Task { await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) } } }
        await eventually("both callers wait") { await service.waitingCallers == 2 }
        await gate.open()
        for caller in callers { #expect(await caller.value == .connection) }
    }

    @Test func anUnexpectedTransportErrorGivesTheGenericMessage() async throws {
        struct Odd: Error, CustomStringConvertible { var description: String { "secret detail" } }
        let transport = FakeTransport { _ in throw Odd() }
        let service = makeService(transport: transport)
        let error = await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: openAIConfig) }
        #expect(error == .failed)
        #expect(error?.userMessage == "AI could not complete this request. Tap Retry or check More → AI API.")
    }

    @Test func everyMessageIsFlutters() {
        let expected: [(AIError, String)] = [
            (.selectionTooLong, "Select a shorter passage for AI help."),
            (.missingKey(.openAi), "Add your OpenAI API key in More → AI API."),
            (.missingKey(.deepSeek), "Add your DeepSeek API key in More → AI API."),
            (.missingModel, "Choose a model in More → AI API."),
            (.unauthorized, "Check your API key and access in More → AI API."),
            (.rateLimited, "AI request limit reached. Wait a moment, then tap Retry."),
            (.unavailable, "AI is temporarily unavailable. Try Retry in a moment."),
            (.requestFailed, "AI request failed. Check the model in More → AI API, then tap Retry."),
            (.invalidResponse, "AI returned an invalid response. Tap Retry."),
            (.responseLimit, "AI reached the response limit. Try a shorter selection."),
            (.emptyResponse, "AI returned an empty response. Tap Retry."),
            (.timeout, "AI took too long. Tap Retry to try again."),
            (.connection, "Could not connect to AI. Check your connection, then tap Retry."),
            (.failed, "AI could not complete this request. Tap Retry or check More → AI API."),
        ]
        for (error, message) in expected { #expect(error.userMessage == message) }
    }

    // MARK: Keys

    @Test func aMissingKeyGivesFlutterMessageAndSendsNothing() async throws {
        let transport = FakeTransport(reply: deepSeekReply("x"))
        let keys = TestKeys(openAI: nil, deepSeek: nil)
        let service = makeService(transport: transport, keys: keys)
        #expect(await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: openAIConfig) } == .missingKey(.openAi))
        #expect(await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) } == .missingKey(.deepSeek))
        #expect(transport.callCount == 0)
    }

    @Test func aKeyThatCannotBeReadIsNotReportedAsMissing() async throws {
        let transport = FakeTransport(reply: deepSeekReply("x"))
        let keys = TestKeys()
        keys.fail(.openAi, with: .interactionNotAllowed(-25308))
        let service = makeService(transport: transport, keys: keys)
        let error = await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: openAIConfig) }
        #expect(error == .keyUnreadable)
        #expect(error?.userMessage != AIError.missingKey(.openAi).userMessage)
        #expect(transport.callCount == 0)
    }

    @Test func theKeyIsReadOnEveryRequestAndTrimmed() async throws {
        let transport = FakeTransport(reply: deepSeekReply("x"))
        let keys = TestKeys(deepSeek: "  first-key \n")
        let service = makeService(transport: transport, keys: keys)
        _ = try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        keys.set("second-key", for: .deepSeek)
        _ = try await service.run(.translate, for: godSelection(), configuration: deepSeekConfig)
        #expect(transport.requests.map(\.authorization) == ["Bearer first-key", "Bearer second-key"])
    }

    @Test func onlyTheProvidersOwnKeyIsSent() async throws {
        let transport = FakeTransport(reply: deepSeekReply("x"))
        let service = makeService(transport: transport, keys: TestKeys(openAI: "openai-only", deepSeek: "deepseek-only"))
        _ = try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        let seen = try #require(transport.requests.first)
        #expect(seen.authorization == "Bearer deepseek-only")
        #expect(!seen.bodyText.contains("openai-only") && !seen.bodyText.contains("deepseek-only"))
    }

    @Test func theCredentialStoreAdapterReadsEachProvidersAccount() throws {
        let store = InMemoryCredentialStore()
        try store.save(Secret("deepseek-key"), for: .deepSeekApiKey)
        let keys = CredentialStoreKeys(store)
        guard case .found(let secret) = keys.readKey(for: .deepSeek) else { Issue.record("no key"); return }
        #expect(secret.withUTF8Bytes { String(decoding: $0, as: UTF8.self) } == "deepseek-key")
        guard case .notFound = keys.readKey(for: .openAi) else { Issue.record("expected none"); return }
        guard case .notFound = keys.readKey(for: .apple) else { Issue.record("apple has no key"); return }
    }

    // MARK: On-device provider

    @Test func theOnDeviceProviderUsesTheSeamNeedsNoKeyAndIsCached() async throws {
        let calls = Counter()
        struct Fake: AIOnDeviceGenerating {
            let calls: Counter
            func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String {
                await calls.increment()
                #expect(locale == "zh-Hans" && maxTokens == 300)
                #expect(prompt.contains("Biblical Chinese"))
                return "  Source: 我爱神。\nEnglish: I love God.\n"
            }
        }
        struct NoKeys: AIKeyProviding {
            func readKey(for provider: AIProvider) -> CredentialReadResult {
                Issue.record("the on-device model must not read a key")
                return .notFound
            }
        }
        let transport = FakeTransport(reply: Reply("{}"))
        let service = AIService(transport: transport, keys: NoKeys(), onDevice: Fake(calls: calls))
        for _ in 0..<2 {
            #expect(try await service.run(.examples, for: godSelection(), configuration: AIConfiguration(provider: .apple)) == "Source: 我爱神。\nEnglish: I love God.")
        }
        #expect(await calls.count == 1)
        #expect(transport.callCount == 0)
    }

    @Test func theOnDeviceProviderWithoutAnAdapterFailsInsteadOfGoingToTheNetwork() async throws {
        let transport = FakeTransport(reply: Reply("{}"))
        let service = makeService(transport: transport)
        #expect(await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: AIConfiguration(provider: .apple)) } == .failed)
        #expect(transport.callCount == 0)
    }

    @Test func theLocaleFollowsTheTargetLanguage() {
        #expect(TargetLanguage.chineseCUV.onDeviceLocale == "zh-Hans")
        #expect(TargetLanguage.latin.onDeviceLocale == "la")
        #expect(TargetLanguage.ancientGreek.onDeviceLocale == "grc")
        #expect(TargetLanguage.hebrew.onDeviceLocale == "he")
    }
}
