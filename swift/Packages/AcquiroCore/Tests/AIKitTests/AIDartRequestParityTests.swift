import Foundation
import Testing
import SettingsKit
@testable import AIKit

// Fixtures/dart-ai-requests-truth.json is ground truth from the Dart implementation, not from
// Swift. A throwaway `flutter test` (not committed) drove the real `AiService` in
// lib/services/ai_service.dart with a mock HTTP client over a fixed corpus and recorded what it
// sent and what it made of each reply: the URL, the headers, the exact request body string, and
// for every failure the message `AiService.errorMessage` gives. Strings are compared by their
// UTF-8 bytes or UTF-16 units, because Swift's String equality treats canonically equivalent
// text as equal and Dart's does not.

struct RequestTruth: Decodable, Sendable {
    var outputLimits: [String: Int]
    var requests: [RequestCase]
    var errors: [RequestCase]
    var responses: [ResponseCase]
}

struct RequestCase: Decodable, Sendable, CustomTestStringConvertible {
    var id: String
    var selected: CaseText
    var reading: CaseText
    var glosses: [CaseText]
    var context: CaseText?
    var start: Int?
    var language: String
    var transcript: Bool
    var provider: String
    var model: String
    var key: String
    var tasks: [String]
    var results: [Outcome]
    var testDescription: String { id }

    struct Outcome: Decodable, Sendable {
        var task: String
        var url: String?
        var authorization: String?
        var contentType: String?
        var body: String?
        var maxTokens: Int?
        var error: String?
    }

    var selection: AISelection {
        AISelection(
            selectedText: selected.value, reading: reading.value, glosses: glosses.map(\.value),
            verseContext: context?.value, verseContextSelectionStart: start,
            language: TargetLanguage(rawValue: language)!, isTranscript: transcript)
    }
}

struct ResponseCase: Decodable, Sendable, CustomTestStringConvertible {
    var id: String
    var provider: String
    var status: Int
    var body: String
    var text: String?
    var error: String?
    var testDescription: String { id }
}

let requestTruth: RequestTruth = {
    let url = Bundle.module.url(forResource: "dart-ai-requests-truth", withExtension: "json", subdirectory: "Fixtures")!
    return try! JSONDecoder().decode(RequestTruth.self, from: Data(contentsOf: url))
}()

@Suite(.timeLimit(.minutes(1))) struct AIDartRequestParityTests {
    @Test func theCorpusHoldsAtLeastFortyPromptAndBodyPairs() {
        let pairs = requestTruth.requests.reduce(0) { $0 + $1.results.count }
        #expect(pairs >= 40)
        #expect(requestTruth.requests.contains { $0.tasks.count == AITask.allCases.count })
    }

    @Test func outputLimitsMatchDart() {
        for task in AITask.allCases {
            #expect(task.outputLimit == requestTruth.outputLimits[task.rawValue], "\(task)")
        }
        #expect(requestTruth.outputLimits.count == AITask.allCases.count)
    }

    /// Prompt, JSON encoding, clipping, endpoint, headers and body, for every input and task.
    @Test(arguments: requestTruth.requests)
    func requestsMatchDart(_ test: RequestCase) async throws {
        let provider = try #require(AIProvider(rawValue: test.provider))
        for outcome in test.results {
            let task = try #require(AITask(rawValue: outcome.task))
            let transport = FakeTransport(reply: provider == .deepSeek ? deepSeekReply("ok") : openAIReply("ok"))
            let service = makeService(transport: transport, keys: TestKeys(openAI: test.key, deepSeek: test.key))
            let answer = try await service.run(task, for: test.selection, configuration: AIConfiguration(provider: provider, model: test.model))
            #expect(answer == "ok")
            let seen = try #require(transport.requests.first, "\(test.id) \(task)")
            #expect(seen.url.absoluteString == outcome.url, "\(test.id) \(task)")
            #expect(seen.authorization == outcome.authorization, "\(test.id) \(task)")
            #expect(seen.contentType == outcome.contentType, "\(test.id) \(task)")
            let expected = try #require(outcome.body)
            #expect(seen.body == Data(expected.utf8), "\(test.id) \(task): got \(seen.bodyText)\nDart sent \(expected)")
            #expect(outcome.maxTokens == task.outputLimit)
            #expect(transport.callCount == 1)
        }
    }

    /// Everything Dart refuses before it sends: a long selection, a missing key or model.
    @Test(arguments: requestTruth.errors)
    func refusalsMatchDartAndSendNothing(_ test: RequestCase) async throws {
        let provider = try #require(AIProvider(rawValue: test.provider))
        for outcome in test.results {
            let task = try #require(AITask(rawValue: outcome.task))
            let transport = FakeTransport(reply: openAIReply("must not be asked"))
            let service = makeService(transport: transport, keys: TestKeys(openAI: test.key, deepSeek: test.key))
            let error = await thrownAIError {
                try await service.run(task, for: test.selection, configuration: AIConfiguration(provider: provider, model: test.model))
            }
            #expect(error?.userMessage == outcome.error, "\(test.id)")
            #expect(transport.callCount == 0, "\(test.id)")
        }
    }

    /// Status handling and reading the reply, for every status and body shape in the corpus.
    @Test(arguments: requestTruth.responses)
    func responsesMatchDart(_ test: ResponseCase) async throws {
        let provider = try #require(AIProvider(rawValue: test.provider))
        let transport = FakeTransport(reply: Reply(status: test.status, test.body))
        let service = makeService(transport: transport)
        let model = provider == .deepSeek ? "deepseek-flash" : "gpt-5.4-mini"
        do {
            let text = try await service.run(.explain, for: godSelection(), configuration: AIConfiguration(provider: provider, model: model))
            let expected = try #require(test.text, "\(test.id): Dart failed with \(test.error ?? "?"), Swift returned \(text)")
            #expect(Array(text.utf16) == Array(expected.utf16), "\(test.id)")
        } catch let error as AIError {
            #expect(error.userMessage == test.error, "\(test.id): Dart gave \(test.text ?? test.error ?? "?")")
        }
        #expect(transport.callCount == 1)
    }
}

/// `AISettingsEditor` validates a model name with its own trim; the request trims with
/// `Dart.trim`. They must agree on every UTF-16 unit, or a name could be saved and then refused.
@Test func theSettingsTrimAndTheRequestTrimAgreeOnEveryCodeUnit() {
    for value in UInt16.min...UInt16.max {
        guard let scalar = Unicode.Scalar(value) else { continue }  // surrogates cannot be in a String
        let padded = String(Character(scalar)) + "m" + String(Character(scalar))
        let fromSettings = AISettingsEditor.trimmedModelName(padded)
        let fromDart = String(units: Dart.trim(Units(padded)))
        #expect(Array(fromSettings.utf16) == Array(fromDart.utf16), "U+\(String(value, radix: 16))")
    }
}
