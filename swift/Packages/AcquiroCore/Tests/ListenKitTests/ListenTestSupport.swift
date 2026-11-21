import Foundation
import Testing
@testable import ListenKit

/// A suspension point a test opens by hand.
///
/// - `honoursCancellation`: cancelling the waiting task releases it with `CancellationError`, as
///   a call that looks at task cancellation does. A permission prompt or a model download may not.
/// - `abortedByCancel`: `abort()`, which the fake engine calls from `cancel()`, releases it.
///   Neither flag set makes a call that nothing but `open()` ends, an engine that is stuck.
final class Gate: @unchecked Sendable {
    private let lock = NSLock()
    private let honoursCancellation: Bool
    private let abortedByCancel: Bool
    private var isOpen = false
    private var waiters: [UUID: CheckedContinuation<Void, any Error>] = [:]

    init(honoursCancellation: Bool = true, abortedByCancel: Bool = true) {
        self.honoursCancellation = honoursCancellation
        self.abortedByCancel = abortedByCancel
    }

    var waiterCount: Int { lock.withLock { waiters.count } }

    func wait() async throws {
        let id = UUID()
        if honoursCancellation {
            try await withTaskCancellationHandler {
                try await park(id)
            } onCancel: {
                release(id, throwing: CancellationError())
            }
        } else {
            try await park(id)
        }
    }

    private func park(_ id: UUID) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            lock.lock()
            if isOpen { lock.unlock(); continuation.resume(); return }
            waiters[id] = continuation
            lock.unlock()
            if honoursCancellation, Task.isCancelled { release(id, throwing: CancellationError()) }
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

    /// What the engine's `cancel()` does to a call in flight.
    func abort() {
        guard abortedByCancel else { return }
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
/// by the test, also while a session runs, and events are pushed with `emit`. Every field a test can
/// change sits behind one lock, because the session calls in from other tasks.
///
/// `stop()` delivers `eventsOnStop` and finishes its stream, as a finalizing engine does, unless
/// `stopGate` holds it. `cancel()` aborts the gates that allow it and, unless `cancelFinishesStream`
/// is off (an engine slow to honour it), finishes every stream: the contract the session relies on.
/// `overlapped` is set if `prepare`, `start`, `pause`, `resume` or `stop` is ever called while another
/// of them is in flight, across sessions too, which the session promises never to do. A gate that is
/// neither honoured on cancellation nor aborted by `cancel()` makes a call that returns only when
/// the test lets it, which is how a call that unwinds after `cancel()` is simulated.
final class FakeSpeechEngine: SpeechEngine, @unchecked Sendable {
    private struct State {
        var calls: [String] = []
        var continuations: [AsyncStream<SpeechEvent>.Continuation] = []
        var inFlight = 0
        var overlapped = false
        var capabilities = SpeechCapabilities(supported: true, locales: [
            .init(locale: .defaultMandarin, name: "Chinese (China mainland)"),
        ], microphoneGranted: true)
        var prepareProgress: [Double] = []
        var prepareError: (any Error)?
        var prepareGate: Gate?
        var startError: (any Error)?
        var startGate: Gate?
        var pauseError: (any Error)?
        var pauseGate: Gate?
        var resumeError: (any Error)?
        var resumeGate: Gate?
        var stopError: (any Error)?
        var stopGate: Gate?
        var eventsOnStop: [SpeechEvent] = []
        var eventsOnStart: [SpeechEvent] = []
        var cancelFinishesStream = true
    }

    private let lock = NSLock()
    private var state = State()

    private func read<T>(_ keyPath: KeyPath<State, T>) -> T { lock.withLock { state[keyPath: keyPath] } }
    private func write<T>(_ keyPath: WritableKeyPath<State, T>, _ value: T) { lock.withLock { state[keyPath: keyPath] = value } }

    var capabilitiesValue: SpeechCapabilities { get { read(\.capabilities) } set { write(\.capabilities, newValue) } }
    var prepareProgress: [Double] { get { read(\.prepareProgress) } set { write(\.prepareProgress, newValue) } }
    var prepareError: (any Error)? { get { read(\.prepareError) } set { write(\.prepareError, newValue) } }
    var prepareGate: Gate? { get { read(\.prepareGate) } set { write(\.prepareGate, newValue) } }
    var startError: (any Error)? { get { read(\.startError) } set { write(\.startError, newValue) } }
    var startGate: Gate? { get { read(\.startGate) } set { write(\.startGate, newValue) } }
    var pauseError: (any Error)? { get { read(\.pauseError) } set { write(\.pauseError, newValue) } }
    var pauseGate: Gate? { get { read(\.pauseGate) } set { write(\.pauseGate, newValue) } }
    var resumeError: (any Error)? { get { read(\.resumeError) } set { write(\.resumeError, newValue) } }
    var resumeGate: Gate? { get { read(\.resumeGate) } set { write(\.resumeGate, newValue) } }
    var stopError: (any Error)? { get { read(\.stopError) } set { write(\.stopError, newValue) } }
    var stopGate: Gate? { get { read(\.stopGate) } set { write(\.stopGate, newValue) } }
    var eventsOnStop: [SpeechEvent] { get { read(\.eventsOnStop) } set { write(\.eventsOnStop, newValue) } }
    var eventsOnStart: [SpeechEvent] { get { read(\.eventsOnStart) } set { write(\.eventsOnStart, newValue) } }
    var cancelFinishesStream: Bool { get { read(\.cancelFinishesStream) } set { write(\.cancelFinishesStream, newValue) } }

    var calls: [String] { read(\.calls) }
    var overlapped: Bool { read(\.overlapped) }
    var streamCount: Int { lock.withLock { state.continuations.count } }
    func count(_ call: String) -> Int { calls.filter { $0 == call }.count }

    private func record(_ call: String) { lock.withLock { state.calls.append(call) } }

    /// Brackets pause, resume and stop so a second one starting while one is in flight is noticed.
    private func exclusive<T>(_ call: String, _ body: () async throws -> T) async rethrows -> T {
        lock.withLock {
            state.calls.append(call)
            if state.inFlight > 0 { state.overlapped = true }
            state.inFlight += 1
        }
        defer { lock.withLock { state.inFlight -= 1 } }
        return try await body()
    }

    func capabilities() async -> SpeechCapabilities { capabilitiesValue }

    func prepare(locale: TranscriptLocale, progress: @escaping @Sendable (Double) -> Void) async throws {
        try await exclusive("prepare") {
            for value in prepareProgress { progress(value) }
            try await prepareGate?.wait()
            if let prepareError { throw prepareError }
        }
    }

    func start(locale: TranscriptLocale) async throws -> AsyncStream<SpeechEvent> {
        try await exclusive("start") {
            try await startGate?.wait()
            if let startError { throw startError }
            let (stream, continuation) = AsyncStream.makeStream(of: SpeechEvent.self, bufferingPolicy: .unbounded)
            for event in eventsOnStart { continuation.yield(event) }
            lock.withLock { state.continuations.append(continuation) }
            return stream
        }
    }

    func pause() async throws {
        try await exclusive("pause") {
            try await pauseGate?.wait()
            if let pauseError { throw pauseError }
        }
    }

    func resume() async throws {
        try await exclusive("resume") {
            try await resumeGate?.wait()
            if let resumeError { throw resumeError }
        }
    }

    func stop() async throws {
        // The stream of the session being stopped, whatever starts after.
        let mine = lock.withLock { state.continuations.last }
        try await exclusive("stop") {
            try await stopGate?.wait()
            if let stopError { throw stopError }
            for event in eventsOnStop { mine?.yield(event) }
            mine?.finish()
        }
    }

    func cancel() async {
        record("cancel")
        let gates = lock.withLock { [state.prepareGate, state.startGate, state.pauseGate, state.resumeGate, state.stopGate] }
        for gate in gates { gate?.abort() }
        if cancelFinishesStream { lock.withLock { state.continuations }.forEach { $0.finish() } }
    }

    /// Pushes an event into a stream: the newest, or the one that `start` returned `stream`th.
    func emit(_ event: SpeechEvent, stream: Int? = nil) {
        let continuation = lock.withLock { stream.map { state.continuations[$0] } ?? state.continuations.last }
        _ = continuation?.yield(event)
    }

    func finishStream() { lock.withLock { state.continuations.last }?.finish() }
}

/// An in-memory store that can be told to fail, to hold every save at the gate, or to park each
/// save on a gate of its own so a test decides the order they finish in. Its fields sit behind one
/// lock.
final class FakeStore: TranscriptStoring, @unchecked Sendable {
    struct Failure: Error, LocalizedError {
        var errorDescription: String? { "The disk is full." }
    }

    private struct State {
        var sessions: [UUID: TranscriptSession] = [:]
        var saveLog: [TranscriptSession] = []
        var failingSaves = 0
        var saveGate: Gate?
        var parkSaves = false
        var parked: [Gate] = []
    }

    private let lock = NSLock()
    private var state = State()

    /// Every save fails until this is turned off.
    var failSaves: Bool {
        get { lock.withLock { state.failingSaves == .max } }
        set { lock.withLock { state.failingSaves = newValue ? .max : 0 } }
    }
    /// The next `count` saves fail, then saves work again.
    func failNextSaves(_ count: Int) { lock.withLock { state.failingSaves = count } }
    var saveGate: Gate? {
        get { lock.withLock { state.saveGate } }
        set { lock.withLock { state.saveGate = newValue } }
    }
    var parkSaves: Bool {
        get { lock.withLock { state.parkSaves } }
        set { lock.withLock { state.parkSaves = newValue } }
    }
    var parkedCount: Int { lock.withLock { state.parked.count } }
    /// Lets the most recently parked save go on. False if none is parked.
    @discardableResult func releaseNewestParked() -> Bool {
        guard let gate = lock.withLock({ state.parked.popLast() }) else { return false }
        gate.open()
        return true
    }

    var saves: [TranscriptSession] { lock.withLock { state.saveLog } }
    var saved: [TranscriptSession] { lock.withLock { Array(state.sessions.values) } }
    func stored(_ id: UUID) -> TranscriptSession? { lock.withLock { state.sessions[id] } }
    func put(_ session: TranscriptSession) { lock.withLock { state.sessions[session.id] = session } }

    func save(_ session: TranscriptSession) async throws {
        let parking: Gate? = lock.withLock {
            guard state.parkSaves else { return nil }
            let gate = Gate(honoursCancellation: false, abortedByCancel: false)
            state.parked.append(gate)
            return gate
        }
        try await parking?.wait()
        try await saveGate?.wait()
        let fails: Bool = lock.withLock {
            guard state.failingSaves > 0 else { return false }
            if state.failingSaves != .max { state.failingSaves -= 1 }
            return true
        }
        if fails { throw Failure() }
        let kept = session.keepingOnlyFinalSegments()
        lock.withLock {
            state.sessions[session.id] = kept
            state.saveLog.append(kept)
        }
    }

    func read(_ id: UUID) async throws -> TranscriptSession? { stored(id) }
    func list() async throws -> [TranscriptSession] { saved.sorted { $0.startedAt > $1.startedAt } }
    func delete(_ id: UUID) async throws { _ = lock.withLock { state.sessions.removeValue(forKey: id) } }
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

    /// `backing` replaces the fake store, for the tests that need the real one.
    init(engine configure: (FakeSpeechEngine) -> Void = { _ in }, store configureStore: (FakeStore) -> Void = { _ in },
         backing: (any TranscriptStoring)? = nil) {
        configure(engine)
        configureStore(store)
        let ticks = Ticks()
        session = ListenSession(engine: engine, store: backing ?? store, clock: clock, finalizeTimeout: .seconds(15),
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
