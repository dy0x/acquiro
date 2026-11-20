import CredentialsKit
import Foundation
import Testing
import SettingsKit
@testable import AIKit

/// The API key must not reach a cache key, an error, a description or a dump. Flutter put the
/// key in its cache key; this app does not. The key below is made up and distinctive so a leak
/// is easy to see. These tests look at every place the key could surface.
@Suite(.timeLimit(.minutes(1))) struct AIKeySecrecyTests {
    private let marker = fakeKey
    /// An answer every task keeps (examples drops answers with no pair).
    private let pair = "Source: 我爱神。\nEnglish: I love God."

    private func everyRepresentation(of value: Any) -> [String] {
        var dumped = ""
        dump(value, to: &dumped)
        return [String(describing: value), String(reflecting: value), dumped]
    }

    private func assertNoMarker(_ texts: [String], _ what: String) {
        for text in texts { #expect(!text.contains(marker), "\(what) contains the key") }
    }

    @Test func noCacheKeyContainsTheKey() async throws {
        for (provider, config) in [(AIProvider.openAi, openAIConfig), (.deepSeek, deepSeekConfig)] {
            let transport = FakeTransport { $0.url.host == "api.deepseek.com" ? deepSeekReply(pair) : openAIReply(pair) }
            let keys = TestKeys(openAI: marker, deepSeek: marker)
            let service = makeService(transport: transport, keys: keys)
            for task in AITask.allCases { _ = try await service.run(task, for: godSelection(), configuration: config) }
            let cached = await service.cachedKeys
            #expect(cached.count == AITask.allCases.count, "\(provider)")
            assertNoMarker(cached.map(\.value), "cache key")
            assertNoMarker(cached.flatMap(everyRepresentation), "cache key representation")
            // The key was sent, so the test is not vacuous.
            #expect(transport.requests.allSatisfy { $0.authorization == "Bearer \(marker)" })
        }
    }

    /// Two different keys for the same request share one cached answer: the deliberate
    /// difference from Flutter, whose key included the API key.
    @Test func changingTheKeyDoesNotInvalidateTheCache() async throws {
        let transport = FakeTransport(reply: deepSeekReply("ok"))
        let keys = TestKeys(deepSeek: "first-key")
        let service = makeService(transport: transport, keys: keys)
        _ = try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        keys.set("second-key", for: .deepSeek)
        _ = try await service.run(.explain, for: godSelection(), configuration: deepSeekConfig)
        #expect(transport.callCount == 1)
        #expect(await service.cachedKeys.count == 1)
    }

    @Test func noErrorOrMessageContainsTheKeyEvenWhenTheProviderOrTransportEchoesIt() async throws {
        struct Echo: Error, CustomStringConvertible {
            let text: String
            var description: String { text }
        }
        let failures: [@Sendable (SeenRequest) async throws -> Reply] = [
            { _ in Reply(status: 401, "bad key \(fakeKey)") },
            { _ in Reply(status: 429, "{\"error\":\"\(fakeKey)\"}") },
            { _ in Reply(status: 500, fakeKey) },
            { _ in Reply(status: 200, "\(fakeKey) not json") },
            { _ in Reply(status: 200, "{\"output_text\":\"\",\"echo\":\"\(fakeKey)\"}") },
            { seen in throw Echo(text: seen.authorization ?? "") },
            { seen in throw NSError(domain: "x", code: 1, userInfo: [NSLocalizedDescriptionKey: seen.authorization ?? ""]) },
            { seen in throw URLError(.notConnectedToInternet, userInfo: [NSLocalizedFailureReasonErrorKey: seen.authorization ?? ""]) },
        ]
        for (index, handler) in failures.enumerated() {
            let service = makeService(transport: FakeTransport(handler), keys: TestKeys(openAI: marker, deepSeek: marker))
            for config in [openAIConfig, deepSeekConfig] {
                let error = try #require(await thrownAIError { try await service.run(.explain, for: godSelection(), configuration: config) }, "failure \(index)")
                assertNoMarker(everyRepresentation(of: error) + [error.userMessage, error.localizedDescription, AIError.message(for: error)], "failure \(index)")
            }
        }
    }

    @Test func aRequestAndItsDescriptionsNeverShowTheKeyOrTheVerseText() throws {
        let request = try AICloud.request(provider: .openAi, model: "gpt-5.4-mini", key: marker, prompt: "VERSE-TEXT-神", maxTokens: 220)
        assertNoMarker(everyRepresentation(of: request), "request")
        for text in everyRepresentation(of: request) { #expect(!text.contains("VERSE-TEXT")) }
        // The key is in the one place it has to be.
        #expect(request.urlRequest.value(forHTTPHeaderField: "Authorization") == "Bearer \(marker)")
        #expect(!request.body.contains(Data(marker.utf8)))
    }

    @Test func theServiceAndTheKeyAdapterNeverShowTheKey() throws {
        let store = InMemoryCredentialStore()
        try store.save(Secret(marker), for: .openAiApiKey)
        let keys = CredentialStoreKeys(store)
        let service = AIService(transport: FakeTransport(reply: Reply("{}")), keys: keys)
        assertNoMarker(everyRepresentation(of: keys), "key adapter")
        assertNoMarker(everyRepresentation(of: service), "service")
        let read = keys.readKey(for: .openAi)
        assertNoMarker(everyRepresentation(of: read), "read result")
    }

    @Test func theKeyIsNotInThePromptEither() async throws {
        let transport = FakeTransport(reply: deepSeekReply("ok"))
        let service = makeService(transport: transport, keys: TestKeys(deepSeek: marker))
        for task in AITask.allCases { _ = try await service.run(task, for: godSelection(), configuration: deepSeekConfig) }
        for seen in transport.requests { #expect(!seen.bodyText.contains(marker)) }
    }
}
