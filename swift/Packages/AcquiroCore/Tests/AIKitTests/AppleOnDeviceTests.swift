import Testing
@testable import AIKit

/// The rules of Flutter's `AppleAiPlugin` that hold without the model: its text, its token cap,
/// and one generation at a time. The FoundationModels calls themselves are device checks.
@Suite(.timeLimit(.minutes(1))) struct AppleOnDeviceTests {
    @Test func availabilityTextIsThePluginsWordForWord() {
        #expect(AppleIntelligenceAvailability.available.displayText == "Available · Runs on this device")
        #expect(AppleIntelligenceAvailability.deviceNotEligible.displayText == "This device does not support Apple on-device AI.")
        #expect(AppleIntelligenceAvailability.appleIntelligenceNotEnabled.displayText == "Enable Apple Intelligence in your device settings.")
        #expect(AppleIntelligenceAvailability.modelNotReady.displayText == "Apple AI is still preparing. Try again after the model downloads.")
        #expect(AppleIntelligenceAvailability.unavailable.displayText == "Apple on-device AI is currently unavailable.")
        #expect(AppleIntelligenceAvailability.allCases.filter(\.isAvailable) == [.available])
    }

    @Test func noTaskGetsMoreThanThreeHundredSixtyTokens() {
        #expect(AppleOnDevice.tokenCap == 360)
        for task in AITask.allCases { #expect(AppleOnDevice.responseTokens(for: task.outputLimit) == task.outputLimit) }
        #expect(AppleOnDevice.responseTokens(for: 500) == 360)
        #expect(AppleOnDeviceError.unsupportedLanguage.userMessage
            == "Apple AI does not support this language on this device. Choose OpenAI or DeepSeek in More → AI API.")
    }

    @Test func anAnswerOrAFailurePassesThrough() async throws {
        let queue = OnDeviceGenerationQueue()
        #expect(try await queue.run { "答案" } == "答案")
        await #expect(throws: AppleOnDeviceError.generation) { try await queue.run { throw AppleOnDeviceError.generation } }
        #expect(await !queue.isBusy)
    }

    @Test func aNewRequestReplacesTheRunningOneAndStartsAfterItStops() async throws {
        let queue = OnDeviceGenerationQueue()
        let log = Log()
        let first = Task {
            try await queue.run {
                await log.add("first started")
                do { try await Task.sleep(for: .seconds(30)) } catch { await log.add("first stopped") }
                return "first"
            }
        }
        await log.waitFor("first started")
        let second = try await queue.run {
            await log.add("second started")
            return "second"
        }
        #expect(second == "second")
        await #expect(throws: AppleOnDeviceError.interrupted) { try await first.value }
        #expect(await log.entries == ["first started", "first stopped", "second started"])
    }

    @Test func cancellingTheCallerCancelsTheGeneration() async throws {
        let queue = OnDeviceGenerationQueue()
        let log = Log()
        let caller = Task {
            try await queue.run {
                await log.add("started")
                do { try await Task.sleep(for: .seconds(30)) } catch { await log.add("stopped") }
                return "too late"
            }
        }
        await log.waitFor("started")
        caller.cancel()
        await #expect(throws: CancellationError.self) { try await caller.value }
        #expect(await log.entries == ["started", "stopped"])
        #expect(await !queue.isBusy)
    }

    @Test func goingToTheBackgroundStopsTheGenerationWithoutAnAnswer() async throws {
        let queue = OnDeviceGenerationQueue()
        let log = Log()
        let caller = Task { try await queue.run {
            await log.add("started")
            try? await Task.sleep(for: .seconds(30))
            return "too late"
        } }
        await log.waitFor("started")
        await queue.interrupt()
        await #expect(throws: AppleOnDeviceError.interrupted) { try await caller.value }
        #expect(try await queue.run { "after" } == "after")
    }

    @Test func theServiceShowsAnOnDeviceFailureAsTheGenericMessage() async throws {
        struct Unavailable: AIOnDeviceGenerating {
            func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String {
                throw AppleOnDeviceError.unavailable(.appleIntelligenceNotEnabled)
            }
        }
        let service = AIService(transport: FakeTransport(reply: openAIReply("unused")), onDevice: Unavailable())
        await #expect(throws: AIError.failed) {
            try await service.run(.explain, for: godSelection(), configuration: AIConfiguration(provider: .apple))
        }
    }
}

private actor Log {
    private(set) var entries: [String] = []
    func add(_ entry: String) { entries.append(entry) }
    func waitFor(_ entry: String) async {
        while !entries.contains(entry) { await Task.yield() }
    }
}
