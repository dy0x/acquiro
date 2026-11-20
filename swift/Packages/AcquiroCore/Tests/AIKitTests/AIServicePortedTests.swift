import Foundation
import Testing
import SettingsKit
@testable import AIKit

// Flutter's test/ai_service_test.dart, minus the eight on-device image-query planning tests,
// which belong to the slices that build that code (the Apple adapter and image search), plus
// test/ai_api_settings_test.dart's provider default (see SettingsKitTests/AISettingsEditorTests).

@Suite(.timeLimit(.minutes(1))) struct AIServicePortedTests {
    /// 'recovery messages are actionable and never expose response bodies'
    @Test(arguments: [401, 403, 429, 500, 400, 200])
    func failuresGiveAnActionableMessageAndNeverTheBody(status: Int) async throws {
        let transport = FakeTransport(reply: Reply(status: status, "sensitive provider body"))
        let service = makeService(transport: transport)
        let error = await thrownAIError {
            try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        }
        let message = try #require(error).userMessage
        #expect(!message.contains("sensitive"))
        #expect(message.contains("Retry") || message.contains("More → AI API"))
        #expect(transport.callCount == 1)
    }

    @Test func errorMessageCoversTimeoutsConnectionsAndUnknownErrors() {
        #expect(AIError.message(for: AIError.timeout).contains("Retry"))
        #expect(AIError.message(for: URLError(.timedOut)).contains("Retry"))
        #expect(AIError.message(for: URLError(.notConnectedToInternet)).contains("connection"))
        #expect(AIError.message(for: AIError.connection).contains("connection"))
        struct Secretive: Error { let detail = "secret" }
        #expect(!AIError.message(for: Secretive()).contains("secret"))
    }

    /// 'context clipping keeps selection offsets aligned with leading whitespace'
    @Test(arguments: AITask.allCases)
    func clippingKeepsOffsetsAlignedWithLeadingWhitespace(task: AITask) {
        let passage = String(repeating: " ", count: 800) + String(repeating: "甲", count: 600) + "神" + String(repeating: "乙", count: 1500)
        let selection = AISelection(selectedText: "神", verseContext: passage, verseContextSelectionStart: 1400)
        let prompt = AIPrompt.build(selection, nativeLanguage: .english, task: task)
        #expect(prompt.contains("神" + String(repeating: "乙", count: 10)))
    }

    /// 'DeepSeek uses its own endpoint, short output and no thinking'
    @Test func deepSeekUsesItsOwnEndpointShortOutputAndNoThinking() async throws {
        let transport = FakeTransport(reply: deepSeekReply("Meaning:\nGod"))
        let service = makeService(transport: transport)
        let answer = try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        #expect(answer == "Meaning:\nGod")
        let seen = try #require(transport.requests.first)
        #expect(seen.url.host == "api.deepseek.com")
        #expect(seen.authorization == "Bearer test-deepseek")
        let body = seen.json
        #expect(body["model"] as? String == "deepseek-flash")
        #expect(body["thinking"] as? [String: String] == ["type": "disabled"])
        #expect(body["max_tokens"] as? Int == 220)
        #expect((body["messages"] as? [Any])?.count == 1)
        #expect(!seen.bodyText.contains("test-openai"))
    }

    /// 'OpenAI uses low verbosity, no reasoning and parses Responses output'
    @Test func openAIUsesLowVerbosityNoReasoningAndParsesResponsesOutput() async throws {
        let transport = FakeTransport(reply: Reply(#"{"output":[{"content":[{"text":"Sentence breakdown:\n起初"}]}]}"#))
        let service = makeService(transport: transport)
        let answer = try await service.run(.breakdown, for: godSelection(), configuration: openAIConfig)
        #expect(answer.contains("起初"))
        let seen = try #require(transport.requests.first)
        #expect(seen.url.host == "api.openai.com")
        let body = seen.json
        #expect(body["reasoning"] as? [String: String] == ["effort": "none"])
        #expect(body["text"] as? [String: String] == ["verbosity": "low"])
        #expect(body["max_output_tokens"] as? Int == 360)
        #expect(body["store"] as? Bool == false)
    }

    /// 'matching in-flight and completed requests are reused; tasks stay separate'
    @Test func matchingInFlightAndCompletedRequestsAreReusedAndTasksStaySeparate() async throws {
        let gate = Gate()
        let transport = FakeTransport { _ in
            try await gate.wait()
            return deepSeekReply("Result")
        }
        let service = makeService(transport: transport)
        async let first = service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        async let second = service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        await transport.started.wait(for: 1)
        await gate.open()
        _ = try await (first, second)
        _ = try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        #expect(transport.callCount == 1)
        _ = try await service.run(.translate, for: godSelection(), configuration: deepSeekConfig)
        #expect(transport.callCount == 2)
    }

    /// 'failed calls are not cached and never switch providers'
    @Test func failedCallsAreNotCachedAndNeverSwitchProviders() async throws {
        let transport = FakeTransport(reply: Reply(status: 429, #"{"error":{"message":"Rate limited"}}"#))
        let service = makeService(transport: transport)
        for _ in 0..<2 {
            let error = await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig) }
            #expect(error == .rateLimited)
        }
        #expect(transport.callCount == 2)
        #expect(transport.requests.allSatisfy { $0.url.host == "api.deepseek.com" })
    }

    /// 'long transcript context stays bounded around the selected word'
    @Test func longContextStaysBoundedAroundTheSelectedWord() {
        let passage = String(repeating: "a", count: 3000) + "神" + String(repeating: "b", count: 3000)
        let context = AIPrompt.context(for: godSelection(context: passage))
        #expect(context.utf16.count <= 1002)
        #expect(context.contains("神"))
        let greek = AIPrompt.build(godSelection(language: .ancientGreek), nativeLanguage: .english, task: .explain)
        #expect(greek.contains("Biblical Ancient Greek"))
    }

    /// 'Apple failures never issue HTTP requests'
    @Test func onDeviceFailuresNeverIssueHTTPRequests() async throws {
        struct NotReady: AIOnDeviceGenerating {
            func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String {
                #expect(locale == "zh-Hans")
                throw NSError(domain: "apple", code: 1, userInfo: [NSLocalizedDescriptionKey: "Model not ready"])
            }
        }
        let transport = FakeTransport(reply: Reply("{}"))
        let service = makeService(transport: transport, onDevice: NotReady())
        let error = await thrownAIError {
            try await service.run(.explain, for: godSelection(), configuration: AIConfiguration(provider: .apple))
        }
        #expect(error == .failed)
        #expect(transport.callCount == 0)
    }
}
