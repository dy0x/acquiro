import CredentialsKit
import Foundation
import SettingsKit

/// The on-device model, behind a seam so the cache, clipping and in-flight sharing already
/// apply to it. The adapter that wraps Apple's model is a later slice; without one, asking for
/// the on-device provider fails the way a missing plugin fails in Flutter.
public protocol AIOnDeviceGenerating: Sendable {
    func generate(prompt: String, locale: String, maxTokens: Int) async throws -> String
    /// A structured image plan: exactly one JSON field `query`, a string or null.
    /// Apple uses guided generation so model formatting cannot turn a valid plan into a failure.
    func generateImageQuery(prompt: String, locale: String, maxTokens: Int) async throws -> String
    /// A structured yes or no: would the pictures found by the image search in `prompt` show
    /// the dictionary meaning in it. Only asked about a phrase that does not repeat the meaning's words.
    func confirmImageQuery(prompt: String, locale: String) async throws -> Bool
}

extension AIOnDeviceGenerating {
    /// Text-only generators can keep the strict JSON prompt/validation contract.
    public func generateImageQuery(prompt: String, locale: String, maxTokens: Int) async throws -> String {
        try await generate(prompt: prompt, locale: locale, maxTokens: maxTokens)
    }

    /// Without structured output there is no reliable yes or no, so a phrase that does not
    /// repeat the meaning's words is not searched.
    public func confirmImageQuery(prompt: String, locale: String) async throws -> Bool { false }
}

/// Asks a model about a word. Port of Flutter's `AiService.run`.
///
/// Identical requests share one running request, and finished answers are kept (128 of them,
/// oldest dropped first). If every caller sharing a request cancels, the request is cancelled;
/// if only some do, it carries on for the rest. Failed requests are never cached.
///
/// Throws `AIError`, or `CancellationError` when the calling task was cancelled.
public actor AIService {
    /// Flutter waits 45 seconds for a cloud provider.
    public static let defaultTimeout: Duration = .seconds(45)

    private struct Flight {
        let id: Int
        var task: Task<Void, Never>?
        var waiters: [Int: CheckedContinuation<String, any Error>]
    }

    private enum Plan: Sendable {
        case cloud(AIHTTPRequest)
        case onDevice(prompt: String, locale: String, maxTokens: Int)
    }

    private let transport: any AITransport
    private let keys: any AIKeyProviding
    private let onDevice: (any AIOnDeviceGenerating)?
    private let timeout: Duration
    private let sleep: @Sendable (Duration) async throws -> Void
    private var cache = AIResultCache()
    private var flights: [AIRequestKey: Flight] = [:]
    private var nextID = 0

    /// `sleep` is how the timeout waits. Tests replace it so none of them waits in real time.
    public init(
        transport: any AITransport = URLSessionTransport(),
        keys: any AIKeyProviding = CredentialStoreKeys(),
        onDevice: (any AIOnDeviceGenerating)? = nil,
        timeout: Duration = AIService.defaultTimeout,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.transport = transport
        self.keys = keys
        self.onDevice = onDevice
        self.timeout = timeout
        self.sleep = sleep
    }

    public func run(
        _ task: AITask,
        for selection: AISelection,
        configuration: AIConfiguration,
        nativeLanguage: AINativeLanguage = .english
    ) async throws -> String {
        if selection.selectedText.utf16.count > AIPrompt.selectionLimit { throw AIError.selectionTooLong }
        let key = try apiKey(for: configuration.provider)
        let prompt = AIPrompt.build(selection, nativeLanguage: nativeLanguage, task: task)
        let requestKey = AIRequestKey(
            provider: configuration.provider.rawValue, model: configuration.model, task: task.rawValue,
            language: selection.language.rawValue, prompt: prompt)
        if let cached = cache.answer(for: requestKey) { return cached }
        let plan = try plan(task: task, selection: selection, configuration: configuration, key: key, prompt: prompt)
        let waiter = nextID
        nextID += 1
        let finishing = Finishing(task: task, selectedWord: selection.selectedText, provider: configuration.provider)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                join(requestKey, waiter: waiter, continuation: continuation, plan: plan, finishing: finishing)
            }
        } onCancel: {
            Task { await self.leave(requestKey, waiter: waiter) }
        }
    }

    // MARK: Keys

    /// Empty for the on-device model. Anything else needs a key with something in it.
    private func apiKey(for provider: AIProvider) throws(AIError) -> String {
        guard provider != .apple else { return "" }
        switch keys.readKey(for: provider) {
        case .found(let secret):
            let key = String(units: Dart.trim(Units(secret.withUTF8Bytes { String(decoding: $0, as: UTF8.self) })))
            if key.isEmpty { throw .missingKey(provider) }
            return key
        case .notFound: throw .missingKey(provider)
        case .failure: throw .keyUnreadable
        }
    }

    // MARK: Work

    private func plan(task: AITask, selection: AISelection, configuration: AIConfiguration, key: String, prompt: String) throws(AIError) -> Plan {
        if configuration.provider == .apple {
            return .onDevice(prompt: prompt, locale: selection.language.onDeviceLocale, maxTokens: task.outputLimit)
        }
        return .cloud(try AICloud.request(provider: configuration.provider, model: configuration.model, key: key, prompt: prompt, maxTokens: task.outputLimit))
    }

    private static func execute(
        _ plan: Plan, provider: AIProvider, transport: any AITransport, onDevice: (any AIOnDeviceGenerating)?,
        timeout: Duration, sleep: @escaping @Sendable (Duration) async throws -> Void
    ) async throws -> String {
        do {
            switch plan {
            case .onDevice(let prompt, let locale, let maxTokens):
                guard let onDevice else { throw AIError.failed }
                let text = String(units: Dart.trim(Units(try await onDevice.generate(prompt: prompt, locale: locale, maxTokens: maxTokens))))
                if text.isEmpty { throw AIError.failed }
                return text
            case .cloud(let request):
                let (data, response) = try await withDeadline(timeout, sleep: sleep) { try await transport.send(request) }
                return try AICloud.text(provider: provider, status: response.statusCode, data: data)
            }
        } catch let error as AIError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError {
            switch error.code {
            // Only a cancellation this request asked for is one. Any other `.cancelled` is a
            // failure every waiting caller should see.
            case .cancelled: throw Task.isCancelled ? CancellationError() : AIError.connection
            case .timedOut: throw AIError.timeout
            default: throw AIError.connection
            }
        } catch {
            throw AIError.failed
        }
    }

    /// Flutter's `.timeout(45s)`: gives up on a request that has not answered by then.
    private static func withDeadline<T: Sendable>(
        _ timeout: Duration, sleep: @escaping @Sendable (Duration) async throws -> Void,
        _ operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T?.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await sleep(timeout)
                return nil
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw AIError.failed }
            guard let value = first else { throw AIError.timeout }
            return value
        }
    }

    // MARK: Sharing

    /// What `finish` needs to decide whether an answer is kept.
    private struct Finishing: Sendable {
        let task: AITask
        let selectedWord: String
        let provider: AIProvider
    }

    private func join(
        _ key: AIRequestKey, waiter: Int, continuation: CheckedContinuation<String, any Error>,
        plan: Plan, finishing: Finishing
    ) {
        if Task.isCancelled {
            continuation.resume(throwing: CancellationError())
            return
        }
        if flights[key] != nil {
            flights[key]?.waiters[waiter] = continuation
            return
        }
        let id = nextID
        nextID += 1
        let transport = transport, onDevice = onDevice, timeout = timeout, sleep = sleep
        var flight = Flight(id: id, task: nil, waiters: [waiter: continuation])
        flight.task = Task {
            let result: Result<String, any Error>
            do {
                result = .success(try await Self.execute(
                    plan, provider: finishing.provider, transport: transport, onDevice: onDevice, timeout: timeout, sleep: sleep))
            } catch {
                result = .failure(error)
            }
            self.finish(key, flight: id, finishing: finishing, result: result)
        }
        flights[key] = flight
    }

    private func finish(_ key: AIRequestKey, flight id: Int, finishing: Finishing, result: Result<String, any Error>) {
        finishedRequests += 1
        // A request everyone walked away from was removed, and a newer one may now own the key.
        guard let flight = flights[key], flight.id == id else { return }
        flights[key] = nil
        if case .success(let text) = result, Self.isCacheable(text, finishing: finishing) {
            cache.store(text, for: key)
        }
        for continuation in flight.waiters.values { continuation.resume(with: result) }
    }

    /// Examples with no usable pair are returned but not kept, so Retry asks again.
    private static func isCacheable(_ text: String, finishing: Finishing) -> Bool {
        finishing.task != .examples || !ExampleSentences.parseTolerant(text, selectedWord: finishing.selectedWord).isEmpty
    }

    private func leave(_ key: AIRequestKey, waiter: Int) {
        guard var flight = flights[key], let continuation = flight.waiters.removeValue(forKey: waiter) else { return }
        continuation.resume(throwing: CancellationError())
        if flight.waiters.isEmpty {
            flight.task?.cancel()
            flights[key] = nil
        } else {
            flights[key] = flight
        }
    }

    // MARK: Test access

    var cachedKeys: [AIRequestKey] { cache.keys }
    var runningRequests: Int { flights.count }
    /// Callers currently waiting on a running request.
    var waitingCallers: Int { flights.values.reduce(0) { $0 + $1.waiters.count } }
    /// How many requests have reported back, including ones nobody was waiting for any more.
    private(set) var finishedRequests = 0
}
