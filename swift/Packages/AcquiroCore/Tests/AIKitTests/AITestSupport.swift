import CredentialsKit
import Foundation
import Synchronization
import Testing
@testable import AIKit
import SettingsKit

actor Gate {
    private var waiters: [Int: CheckedContinuation<Void, any Error>] = [:]
    private var isOpen = false
    private var next = 0

    func wait() async throws {
        if isOpen { return }
        let id = next
        next += 1
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    waiters[id] = continuation
                }
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
    }

    func open() {
        isOpen = true
        for continuation in waiters.values { continuation.resume() }
        waiters = [:]
    }

    private func cancel(_ id: Int) { waiters.removeValue(forKey: id)?.resume(throwing: CancellationError()) }
}

actor DeafGate {
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var isOpen = false

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        for continuation in waiters { continuation.resume() }
        waiters = []
    }
}

actor Counter {
    private(set) var count = 0

    func increment() { count += 1 }

    @discardableResult
    func wait(for target: Int, timeout: Duration = .seconds(10), sourceLocation: SourceLocation = #_sourceLocation) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while count < target {
            if ContinuousClock.now >= deadline {
                Issue.record("timed out waiting for \(target) events, saw \(count)", sourceLocation: sourceLocation)
                return false
            }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return true
    }
}

@discardableResult
func eventually(
    _ what: String, timeout: Duration = .seconds(10), sourceLocation: SourceLocation = #_sourceLocation,
    _ condition: @Sendable () async -> Bool
) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while !(await condition()) {
        if ContinuousClock.now >= deadline {
            Issue.record("timed out waiting until \(what)", sourceLocation: sourceLocation)
            return false
        }
        try? await Task.sleep(for: .milliseconds(2))
    }
    return true
}

struct Reply: Sendable {
    var status = 200
    var body: Data
    init(status: Int = 200, _ body: String) {
        self.status = status
        self.body = Data(body.utf8)
    }
    init(status: Int = 200, data: Data) {
        self.status = status
        body = data
    }
}

struct SeenRequest: Sendable {
    let url: URL
    let authorization: String?
    let contentType: String?
    let body: Data
    var bodyText: String { String(decoding: body, as: UTF8.self) }
    var json: [String: Any] { (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:] }
}

final class FakeTransport: AITransport {
    typealias Handler = @Sendable (SeenRequest) async throws -> Reply
    private let seen = Mutex<[SeenRequest]>([])
    private let handler: Handler
    let started = Counter()
    let cancelled = Counter()

    init(_ handler: @escaping Handler) { self.handler = handler }

    convenience init(reply: Reply) { self.init { _ in reply } }

    var requests: [SeenRequest] { seen.withLock { $0 } }
    var callCount: Int { requests.count }

    func send(_ request: AIHTTPRequest) async throws -> (Data, HTTPURLResponse) {
        let urlRequest = request.urlRequest
        let record = SeenRequest(
            url: request.url,
            authorization: urlRequest.value(forHTTPHeaderField: "Authorization"),
            contentType: urlRequest.value(forHTTPHeaderField: "Content-Type"),
            body: request.body)
        seen.withLock { $0.append(record) }
        await started.increment()
        do {
            let reply = try await handler(record)
            let response = HTTPURLResponse(url: request.url, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: nil)!
            return (reply.body, response)
        } catch {
            if Task.isCancelled || error is CancellationError { await cancelled.increment() }
            throw error
        }
    }
}

func deepSeekReply(_ content: String) -> Reply {
    Reply("{\"choices\":[{\"message\":{\"content\":\(DartJSON.string(content).encoded)}}]}")
}

func openAIReply(_ text: String) -> Reply {
    Reply("{\"output_text\":\(DartJSON.string(text).encoded)}")
}

let fakeKey = "sk-test-FAKE-0123456789-NOT-A-REAL-KEY"

final class TestKeys: AIKeyProviding {
    private let state = Mutex<[AIProvider: CredentialReadResult]>([:])

    init(openAI: String? = "test-openai", deepSeek: String? = "test-deepseek") {
        set(openAI, for: .openAi)
        set(deepSeek, for: .deepSeek)
    }

    func set(_ key: String?, for provider: AIProvider) {
        state.withLock { $0[provider] = key.map { .found(Secret($0)) } ?? .notFound }
    }

    func fail(_ provider: AIProvider, with failure: CredentialFailure) {
        state.withLock { $0[provider] = .failure(failure) }
    }

    func readKey(for provider: AIProvider) -> CredentialReadResult {
        state.withLock { $0[provider] } ?? .notFound
    }
}

func makeService(
    transport: any AITransport,
    keys: any AIKeyProviding = TestKeys(),
    onDevice: (any AIOnDeviceGenerating)? = nil,
    timeout: Duration = .seconds(45),
    sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
) -> AIService {
    AIService(transport: transport, keys: keys, onDevice: onDevice, timeout: timeout, sleep: sleep)
}

let openAIConfig = AIConfiguration(provider: .openAi, model: "gpt-5.4-mini")
let deepSeekConfig = AIConfiguration(provider: .deepSeek, model: "deepseek-flash")

func godSelection(context: String? = "起初神创造天地。", start: Int? = nil, language: TargetLanguage = .chineseCUV) -> AISelection {
    AISelection(selectedText: "神", reading: "shén", glosses: ["God", "spirit"], verseContext: context,
                verseContextSelectionStart: start, language: language)
}

func thrownAIError(_ body: () async throws -> some Any) async -> AIError? {
    do { _ = try await body() } catch let error as AIError { return error } catch { return nil }
    return nil
}
