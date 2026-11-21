import Foundation
import Testing
@testable import ListenKit

/// A suspension point a test opens by hand. Waiters honour task cancellation, so a gate behaves like
/// the engine and store calls it stands in for. `abort()` makes waiters throw, as `cancel()` does.
final class Gate: @unchecked Sendable {
    private let lock = NSLock()
    private var isOpen = false
    private var waiters: [UUID: CheckedContinuation<Void, any Error>] = [:]

    var waiterCount: Int { lock.withLock { waiters.count } }

    func wait() async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                lock.lock()
                if isOpen { lock.unlock(); continuation.resume(); return }
                waiters[id] = continuation
                lock.unlock()
                if Task.isCancelled { release(id, throwing: CancellationError()) }
            }
        } onCancel: {
            release(id, throwing: CancellationError())
        }
    }

    func open() {
        lock.lock()
        isOpen = true
        let pending = waiters
        waiters = [:]
        lock.unlock()
        for continuation in pending.values { continuation.resume() }
    }

    func abort() {
        lock.lock()
        let pending = waiters
        waiters = [:]
        lock.unlock()
        for continuation in pending.values { continuation.resume(throwing: CancellationError()) }
    }

    private func release(_ id: UUID, throwing error: any Error) {
        lock.lock()
        let continuation = waiters.removeValue(forKey: id)
        lock.unlock()
        continuation?.resume(throwing: error)
    }
}

/// A clock that moves only when a test says so.
final class TestClock: Clock, @unchecked Sendable {
    struct Instant: InstantProtocol {
        var offset: Duration
        func advanced(by duration: Duration) -> Instant { Instant(offset: offset + duration) }
        func duration(to other: Instant) -> Duration { other.offset - offset }
        static func < (lhs: Instant, rhs: Instant) -> Bool { lhs.offset < rhs.offset }
    }

    private let lock = NSLock()
    private var current = Instant(offset: .zero)
    private var sleepers: [UUID: (deadline: Instant, continuation: CheckedContinuation<Void, any Error>)] = [:]

    var now: Instant { lock.withLock { current } }
    var minimumResolution: Duration { .zero }
    var sleeperCount: Int { lock.withLock { sleepers.count } }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                lock.lock()
                if deadline <= current { lock.unlock(); continuation.resume(); return }
                sleepers[id] = (deadline, continuation)
                lock.unlock()
                if Task.isCancelled { cancelSleeper(id) }
            }
        } onCancel: {
            cancelSleeper(id)
        }
    }

    func advance(by duration: Duration) {
        lock.lock()
        current = current.advanced(by: duration)
        let due = sleepers.filter { $0.value.deadline <= current }
        for id in due.keys { sleepers[id] = nil }
        lock.unlock()
        for sleeper in due.values { sleeper.continuation.resume() }
    }

    private func cancelSleeper(_ id: UUID) {
        lock.lock()
        let sleeper = sleepers.removeValue(forKey: id)
        lock.unlock()
        sleeper?.continuation.resume(throwing: CancellationError())
    }
}

/// A scriptable `SpeechEngine`. Everything it is asked is recorded in `calls`; what it does is set
/// by the test before the session runs, and events are pushed with `emit`. `stop()` delivers
/// `eventsOnStop` and finishes the stream, as a finalizing engine does, unless `stopGate` holds it;
/// `cancel()` finishes the stream and aborts both gates, which is the contract the session relies on.
final class FakeSpeechEngine: SpeechEngine, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [String] = []
    private var continuation: AsyncStream<SpeechEvent>.Continuation?

    var capabilitiesValue = SpeechCapabilities(supported: true, locales: [
        .init(locale: .defaultMandarin, name: "Chinese (China mainland)"),
    ], microphoneGranted: true)
    var prepareProgress: [Double] = []
    var prepareError: (any Error)?
    var prepareGate: Gate?
    var startError: (any Error)?
    var pauseError: (any Error)?
    var resumeError: (any Error)?
    var stopError: (any Error)?
    var stopGate: Gate?
    var eventsOnStop: [SpeechEvent] = []

    var calls: [String] { lock.withLock { recorded } }
    func count(_ call: String) -> Int { calls.filter { $0 == call }.count }

    private func record(_ call: String) { lock.withLock { recorded.append(call) } }

    func capabilities() async -> SpeechCapabilities { capabilitiesValue }

    func prepare(locale: TranscriptLocale, progress: @escaping @Sendable (Double) -> Void) async throws {
        record("prepare")
        for value in prepareProgress { progress(value) }
        try await prepareGate?.wait()
        if let prepareError { throw prepareError }
    }

    func start(locale: TranscriptLocale) async throws -> AsyncStream<SpeechEvent> {
        record("start")
        if let startError { throw startError }
        let (stream, continuation) = AsyncStream.makeStream(of: SpeechEvent.self, bufferingPolicy: .unbounded)
        lock.withLock { self.continuation = continuation }
        return stream
    }

    func pause() async throws {
        record("pause")
        if let pauseError { throw pauseError }
    }

    func resume() async throws {
        record("resume")
        if let resumeError { throw resumeError }
    }

    func stop() async throws {
        record("stop")
        try await stopGate?.wait()
        if let stopError { throw stopError }
        for event in eventsOnStop { emit(event) }
        finishStream()
    }

    func cancel() async {
        record("cancel")
        prepareGate?.abort()
        stopGate?.abort()
        finishStream()
    }

    func emit(_ event: SpeechEvent) { _ = lock.withLock { continuation }?.yield(event) }
    func finishStream() { lock.withLock { continuation }?.finish() }
}

/// An in-memory store that can be told to fail or to hold a save.
final class FakeStore: TranscriptStoring, @unchecked Sendable {
    struct Failure: Error, LocalizedError {
        var errorDescription: String? { "The disk is full." }
    }

    private let lock = NSLock()
    private var sessions: [UUID: TranscriptSession] = [:]
    private var saveLog: [TranscriptSession] = []
    var failSaves = false
    var saveGate: Gate?

    var saves: [TranscriptSession] { lock.withLock { saveLog } }
    var saved: [TranscriptSession] { lock.withLock { Array(sessions.values) } }
    func stored(_ id: UUID) -> TranscriptSession? { lock.withLock { sessions[id] } }

    func put(_ session: TranscriptSession) { lock.withLock { sessions[session.id] = session } }

    func save(_ session: TranscriptSession) async throws {
        try await saveGate?.wait()
        if failSaves { throw Failure() }
        let kept = session.keepingOnlyFinalSegments()
        lock.withLock {
            sessions[session.id] = kept
            saveLog.append(kept)
        }
    }

    func read(_ id: UUID) async throws -> TranscriptSession? { stored(id) }
    func list() async throws -> [TranscriptSession] { saved.sorted { $0.startedAt > $1.startedAt } }
    func delete(_ id: UUID) async throws { _ = lock.withLock { sessions.removeValue(forKey: id) } }
}

enum Fixed {
    static let sessionID = UUID(uuidString: "6F1C2A90-3B7D-4E58-9A41-0C5D8E7B2F13")!
    static let startedAt = Date(timeIntervalSince1970: 1_790_000_000)
    static let endedAt = Date(timeIntervalSince1970: 1_790_000_900)
}

/// What every session test builds: a session over a fake engine, a fake store and a clock that
/// does not move, with a fixed id and times.
@MainActor
struct Rig {
    static var sessionID: UUID { Fixed.sessionID }
    static var startedAt: Date { Fixed.startedAt }
    static var endedAt: Date { Fixed.endedAt }

    let engine = FakeSpeechEngine()
    let store = FakeStore()
    let clock = TestClock()
    let session: ListenSession

    init(engine configure: (FakeSpeechEngine) -> Void = { _ in }, store configureStore: (FakeStore) -> Void = { _ in }) {
        configure(engine)
        configureStore(store)
        let ticks = Ticks()
        session = ListenSession(engine: engine, store: store, clock: clock, finalizeTimeout: .seconds(15),
                                now: { ticks.next() }, makeID: { Fixed.sessionID }, makeTitle: { _ in "Lecture" })
    }

    /// Starts and waits until recording. The first `now()` is the start, the next the end.
    func startRecording() async throws {
        try await session.start(locale: .defaultMandarin)
        #expect(session.snapshot.status == .recording)
    }

    func emit(_ text: String, _ start: Int, _ end: Int, final isFinal: Bool) {
        engine.emit(.result(SpeechResult(text: text, startMs: start, endMs: end, isFinal: isFinal)!))
    }

    /// Waits for the session to publish something that satisfies `condition`.
    func wait(_ comment: Comment = "", sourceLocation: SourceLocation = #_sourceLocation,
              until condition: (ListenSnapshot) -> Bool) async {
        for _ in 0..<3000 {
            if condition(session.snapshot) { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("Timed out waiting. Last snapshot: \(session.snapshot) \(comment)", sourceLocation: sourceLocation)
    }

    func waitFor(_ status: TranscriptionStatus, sourceLocation: SourceLocation = #_sourceLocation) async {
        await wait("for \(status)", sourceLocation: sourceLocation) { $0.status == status }
    }

    func waitUntil(_ comment: Comment = "", sourceLocation: SourceLocation = #_sourceLocation, _ condition: () -> Bool) async {
        for _ in 0..<3000 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("Timed out waiting. \(comment)", sourceLocation: sourceLocation)
    }

    var texts: [String] { session.snapshot.session?.segments.map(\.text) ?? [] }
}

/// The session's first `now()` is its start, every later one an end.
final class Ticks: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false
    func next() -> Date {
        lock.withLock {
            defer { used = true }
            return used ? Fixed.endedAt : Fixed.startedAt
        }
    }
}
