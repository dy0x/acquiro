import Foundation
import SettingsKit

public struct ListenSnapshot: Equatable, Sendable {
    public let sequence: Int
    public let status: TranscriptionStatus
    public let session: TranscriptSession?
    public let error: ListenError?
    public let progress: Double?
    /// The session the recording writes to, from the moment its file is created until it is
    /// completed, failed or dropped. It is hidden from the saved transcripts and cannot be deleted.
    public let activeSessionID: UUID?
}

public struct ListenError: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case engine(SpeechEngineError)
        case interrupted
        case finalizeTimedOut
        case storage(String)
        case sessionFileUnavailable(String)
        /// Not a failure: the recording ended with no finished text, so it was not kept.
        case nothingTranscribed
    }

    public let kind: Kind
    public let saveFailure: String?

    public var message: String {
        let base: String
        switch kind {
        case .engine(let error): base = error.errorDescription ?? "Transcription failed."
        case .interrupted: base = "Audio was interrupted. Start a new session to resume listening."
        case .finalizeTimedOut: base = "Transcription finalization timed out. Any finished text has been saved."
        case .storage(let detail): base = "Transcript saving failed: \(detail)"
        case .sessionFileUnavailable(let detail): base = "Could not start a new transcript: \(detail)"
        case .nothingTranscribed: base = "Nothing was transcribed, so no transcript was saved."
        }
        guard let saveFailure else {
            if case .storage = kind { return "\(base) The transcript was saved when the recording stopped." }
            return base
        }
        if case .storage = kind { return base }
        return "\(base) Transcript saving also failed: \(saveFailure)"
    }
}

public enum ListenSessionError: Error, Equatable, Sendable, LocalizedError {
    case alreadyActive
    case cannotDeleteActiveSession

    public var errorDescription: String? {
        switch self {
        case .alreadyActive: "A transcription operation is already active."
        case .cannotDeleteActiveSession: "Stop recording before deleting this session."
        }
    }
}

@MainActor
final class ListenSession {
    public private(set) var snapshot: ListenSnapshot

    public var isBusy: Bool { isFailing || phase.isActive }
    private var activeSessionID: UUID? { isBusy ? working?.id : nil }

    private let engine: any SpeechEngine
    private let store: any TranscriptStoring
    private let clock: any Clock<Duration>
    private let finalizeTimeout: Duration
    private let engineResponseTimeout: Duration
    private let now: @Sendable () -> Date
    private let makeID: @Sendable () -> UUID
    private let makeTitle: @Sendable (Date) -> String
    private let recognition: @MainActor () -> TranscriptRecognitionMode

    private var generation = 0
    private var phase: TranscriptionStatus = .idle
    private var working: TranscriptSession?
    private var visible: TranscriptSession?
    private var error: ListenError?
    private var progress: Double?
    private var sequence = 0
    private var isFailing = false
    private var isTransitioning = false
    private var preparation: Task<Void, Never>?
    private var consumer: Task<Void, Never>?
    private var lane: Task<Void, Never> = Task {}
    private var saveChain: Task<Void, any Error>?
    private var settleWaiters: [CheckedContinuation<Void, Never>] = []
    private var subscribers: [UUID: AsyncStream<ListenSnapshot>.Continuation] = [:]

    public init(
        engine: any SpeechEngine,
        store: any TranscriptStoring,
        clock: any Clock<Duration> = ContinuousClock(),
        finalizeTimeout: Duration = .seconds(15),
        engineResponseTimeout: Duration = .seconds(10),
        now: @escaping @Sendable () -> Date = { Date() },
        makeID: @escaping @Sendable () -> UUID = { UUID() },
        makeTitle: @escaping @Sendable (Date) -> String = ListenSession.defaultTitle,
        recognition: @escaping @MainActor () -> TranscriptRecognitionMode = { .faster }
    ) {
        self.engine = engine
        self.store = store
        self.clock = clock
        self.finalizeTimeout = finalizeTimeout
        self.engineResponseTimeout = engineResponseTimeout
        self.now = now
        self.makeID = makeID
        self.makeTitle = makeTitle
        self.recognition = recognition
        snapshot = ListenSnapshot(sequence: 0, status: .idle, session: nil, error: nil, progress: nil, activeSessionID: nil)
    }

    public nonisolated static func defaultTitle(_ date: Date) -> String {
        "Listening · \(date.formatted(date: .abbreviated, time: .shortened))"
    }

    public func updates(
        bufferingPolicy: AsyncStream<ListenSnapshot>.Continuation.BufferingPolicy = .bufferingNewest(1)
    ) -> AsyncStream<ListenSnapshot> {
        let (stream, continuation) = AsyncStream.makeStream(of: ListenSnapshot.self, bufferingPolicy: bufferingPolicy)
        let id = UUID()
        subscribers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.subscribers[id] = nil }
        }
        continuation.yield(snapshot)
        return stream
    }

    private func publish() {
        sequence += 1
        snapshot = ListenSnapshot(sequence: sequence, status: phase, session: visible, error: error, progress: progress,
                                  activeSessionID: activeSessionID)
        for continuation in subscribers.values { continuation.yield(snapshot) }
        if !isBusy {
            let waiting = settleWaiters
            settleWaiters = []
            for waiter in waiting { waiter.resume() }
        }
    }

    private func settled() async {
        guard isBusy else { return }
        await withCheckedContinuation { settleWaiters.append($0) }
    }

    public func prepare(locale: TranscriptLocale) async throws {
        guard !isBusy else { throw ListenSessionError.alreadyActive }
        let gen = begin()
        await runPreparation(gen) { [self] in await performPrepare(locale, gen) }
    }

    /// Prepares, then starts a new session and records. Returns when recording has begun, or when it
    /// failed (`status == .failed`) or was cancelled (`.idle`). Throws only `alreadyActive`.
    /// The recognition mode is read here, so the recording keeps the mode chosen before Start.
    public func start(locale: TranscriptLocale) async throws {
        guard !isBusy else { throw ListenSessionError.alreadyActive }
        let mode = recognition()
        let gen = begin()
        await runPreparation(gen) { [self] in await performStart(locale, mode, gen) }
    }

    public func pause() async {
        await transition(from: .recording, to: .paused) { try await $0.engine.pause() }
    }

    public func resume() async {
        await transition(from: .paused, to: .recording) { try await $0.engine.resume() }
    }

    /// Finalizes, saves and completes the session, and returns when it is `completed` or `failed`,
    /// also when something else started the ending (an interruption, the timeout). Does nothing
    /// when nothing is recording. During preparation it cancels the preparation and returns when
    /// the session is `idle`.
    public func stop() async {
        if phase == .preparing {
            let gen = generation
            let running = preparation
            await cancelPreparation(gen)
            await running?.value
        }
        requestStop()
        await settled()
    }

    public func deleteSession(_ id: UUID) async throws {
        if activeSessionID == id { throw ListenSessionError.cannotDeleteActiveSession }
        try await store.delete(id)
        if !isBusy, working?.id == id {
            working = nil
            visible = nil
            error = nil
            phase = .idle
            publish()
        }
    }

    public func savedSessions() async throws -> [TranscriptSession] {
        let all = try await store.list()
        guard let active = activeSessionID else { return all }
        return all.filter { $0.id != active }
    }

    public func savedSession(_ id: UUID) async throws -> TranscriptSession? {
        try await store.read(id)
    }

    private func begin() -> Int {
        generation += 1
        phase = .preparing
        working = nil
        visible = nil
        error = nil
        progress = nil
        isTransitioning = false
        consumer?.cancel()
        consumer = nil
        saveChain = nil
        publish()
        return generation
    }

    private func current(_ gen: Int, _ expected: TranscriptionStatus) -> Bool {
        generation == gen && phase == expected
    }

    private func runPreparation(_ gen: Int, _ body: @escaping @MainActor () async -> Void) async {
        let task = Task { await body() }
        preparation = task
        await withTaskCancellationHandler { await task.value } onCancel: {
            task.cancel()
            Task { @MainActor in await self.cancelPreparation(gen) }
        }
    }

    private func cancelPreparation(_ gen: Int) async {
        guard current(gen, .preparing) else { return }
        preparation?.cancel()
        await engine.cancel()
    }

    private func performPrepare(_ locale: TranscriptLocale, _ gen: Int) async {
        defer { if generation == gen { preparation = nil } }
        do {
            try Task.checkCancellation()
            guard await waitForEngineCalls(gen) else { return }
            try await prepareEngine(locale, gen)
            try Task.checkCancellation()
            guard current(gen, .preparing) else { return }
            phase = .idle
            progress = nil
            publish()
        } catch {
            await preparationEnded(by: error, gen)
        }
    }

    private func performStart(_ locale: TranscriptLocale, _ mode: TranscriptRecognitionMode, _ gen: Int) async {
        defer { if generation == gen { preparation = nil } }
        let outer = preparation
        do {
            try Task.checkCancellation()
            guard await waitForEngineCalls(gen) else { return }
            try await prepareEngine(locale, gen)
            try Task.checkCancellation()
        } catch {
            await preparationEnded(by: error, gen)
            return
        }
        // A new task does not inherit the cancellation that `stop` or the caller may send from here on.
        await Task { await self.startRecording(locale, mode, gen, outer) }.value
    }

    private func startRecording(_ locale: TranscriptLocale, _ mode: TranscriptRecognitionMode, _ gen: Int,
                                _ outer: Task<Void, Never>?) async {
        guard current(gen, .preparing) else { return }
        let startedAt = now()
        let session = TranscriptSession(id: makeID(), title: makeTitle(startedAt), locale: locale, startedAt: startedAt)
        working = session
        publish()
        do {
            try await persist(session)
        } catch {
            if outer?.isCancelled == true { await abandonStart(session.id, gen) } else {
                await fail(.sessionFileUnavailable(describe(error)), gen, discardingSession: true)
            }
            return
        }
        if outer?.isCancelled == true { await abandonStart(session.id, gen); return }
        let events: AsyncStream<SpeechEvent>
        do {
            events = try await engine.start(locale: locale, recognition: mode)
        } catch {
            if outer?.isCancelled == true { await abandonStart(session.id, gen) } else {
                await fail(.engine(engineError(error)), gen, discardingSession: true)
            }
            return
        }
        if outer?.isCancelled == true { await abandonStart(session.id, gen); return }
        guard current(gen, .preparing) else { return }
        phase = .recording
        progress = nil
        visible = working
        publish()
        consumer = Task { [self] in
            for await event in events { await handle(event, gen) }
            await streamEnded(gen)
        }
    }

    private func abandonStart(_ id: UUID, _ gen: Int) async {
        await engine.cancel()
        try? await store.delete(id)
        guard current(gen, .preparing) else { return }
        working = nil
        visible = nil
        progress = nil
        phase = .idle
        publish()
    }

    private func waitForEngineCalls(_ gen: Int) async -> Bool {
        let tail = lane
        let race = Race<DrainOutcome>()
        _ = Task { await tail.value; race.decide(.drained) }
        let timer = Task { [clock, engineResponseTimeout] in
            do { try await clock.sleep(for: engineResponseTimeout) } catch { return }
            race.decide(.timedOut)
        }
        let outcome = await withTaskCancellationHandler { await race.wait() } onCancel: {
            Task { @MainActor in race.decide(.cancelled) }
        }
        timer.cancel()
        switch outcome {
        case .drained:
            if Task.isCancelled {
                await preparationEnded(by: CancellationError(), gen)
                return false
            }
            return true
        case .timedOut:
            await fail(.engine(.audioUnavailable("The previous recording is still releasing the microphone. Try again in a moment.")), gen)
        case .cancelled:
            await preparationEnded(by: CancellationError(), gen)
        }
        return false
    }

    private func prepareEngine(_ locale: TranscriptLocale, _ gen: Int) async throws {
        let (values, reporter) = AsyncStream.makeStream(of: Double.self, bufferingPolicy: .bufferingNewest(1))
        let forwarding = Task { for await value in values { setProgress(value, gen) } }
        do {
            try await engine.prepare(locale: locale) { reporter.yield($0) }
        } catch {
            reporter.finish()
            await forwarding.value
            throw error
        }
        reporter.finish()
        await forwarding.value
    }

    private func setProgress(_ value: Double, _ gen: Int) {
        guard current(gen, .preparing), value.isFinite else { return }
        progress = min(max(value, 0), 1)
        publish()
    }

    private func preparationEnded(by error: any Error, _ gen: Int) async {
        guard generation == gen else { return }
        if error is CancellationError || Task.isCancelled {
            await engine.cancel()
            guard current(gen, .preparing) else { return }
            phase = .idle
            progress = nil
            publish()
        } else {
            await fail(.engine(engineError(error)), gen)
        }
    }

    private func transition(
        from: TranscriptionStatus, to: TranscriptionStatus,
        _ operation: @escaping @MainActor (ListenSession) async throws -> Void
    ) async {
        guard phase == from, !isTransitioning else { return }
        isTransitioning = true
        let gen = generation
        await enqueue { [self] finished in
            guard current(gen, from) else { return }
            error = nil
            let race = Race<CommandOutcome>()
            let call = Task {
                do { try await operation(self); race.decide(.answered) } catch { race.decide(.refused(engineError(error))) }
            }
            let timer = Task { [clock, engineResponseTimeout] in
                do { try await clock.sleep(for: engineResponseTimeout) } catch { return }
                race.decide(.timedOut)
            }
            let outcome = await race.wait()
            timer.cancel()
            switch outcome {
            case .answered:
                if current(gen, from) { phase = to; publish() }
            case .refused(let reason):
                if current(gen, from) {
                    error = ListenError(kind: .engine(reason), saveFailure: nil)
                    publish()
                }
            case .timedOut:
                await fail(.engine(.notResponding), gen)
            }
            if generation == gen { isTransitioning = false }
            finished()
            await call.value
            if case .timedOut = outcome { await engine.cancel() }
        }
    }

    private func enqueue(_ body: @escaping @MainActor (_ finished: @MainActor () -> Void) async -> Void) async {
        let previous = lane
        let done = Race<Void>()
        lane = Task {
            await previous.value
            await body { done.decide(()) }
            done.decide(())
        }
        await done.wait()
    }

    private func handle(_ event: SpeechEvent, _ gen: Int) async {
        guard generation == gen else { return }
        switch event {
        case .result(let result): await accept(result, gen)
        case .interruptionBegan, .mediaServicesReset: audioChanged(gen)
        case .routeChanged(let reason): if reason.endsSession { audioChanged(gen) }
        case .interruptionEnded: break
        case .failed(let error): await fail(.engine(error), gen)
        }
    }

    private var acceptsResults: Bool {
        !isFailing && (phase == .recording || phase == .paused || phase == .interrupted || phase == .stopping)
    }

    private func accept(_ result: SpeechResult, _ gen: Int) async {
        guard generation == gen, acceptsResults, let current = working, let merged = current.applying(result) else { return }
        working = merged
        if result.isFinal {
            do {
                try await persist(merged)
            } catch {
                await fail(.storage(describe(error)), gen)
                return
            }
            guard generation == gen, acceptsResults, working?.id == merged.id else { return }
        }
        visible = working
        publish()
    }

    private func audioChanged(_ gen: Int) {
        guard generation == gen, phase == .recording || phase == .paused else { return }
        working = working?.markingInterrupted()
        visible = visible?.markingInterrupted()
        error = ListenError(kind: .interrupted, saveFailure: nil)
        phase = .interrupted
        publish()
        requestStop()
    }

    private func streamEnded(_ gen: Int) async {
        guard generation == gen, phase == .recording || phase == .paused || phase == .interrupted else { return }
        await fail(.engine(.endedUnexpectedly), gen)
    }

    private func requestStop() {
        guard phase == .recording || phase == .paused || phase == .interrupted else { return }
        let gen = generation
        phase = .stopping
        publish()
        let timer = Task { [clock, finalizeTimeout] in
            do { try await clock.sleep(for: finalizeTimeout) } catch { return }
            await self.finalizeTimedOut(gen)
        }
        Task {
            await self.enqueue { _ in await self.finalize(gen) }
            timer.cancel()
        }
    }

    private func finalizeTimedOut(_ gen: Int) async {
        guard current(gen, .stopping) else { return }
        await fail(.finalizeTimedOut, gen)
    }

    private func finalize(_ gen: Int) async {
        guard current(gen, .stopping) else { return }
        let draining = consumer
        do {
            try await engine.stop()
        } catch {
            guard current(gen, .stopping) else { return }
            await fail(.engine(engineError(error)), gen)
            return
        }
        await draining?.value
        guard current(gen, .stopping), let session = working else { return }
        if session.finalSegments.isEmpty {
            try? await discard(session.id)
            guard current(gen, .stopping) else { return }
            working = nil
            visible = nil
            progress = nil
            error = ListenError(kind: .nothingTranscribed, saveFailure: nil)
            phase = .idle
            publish()
            return
        }
        let closed = session.keepingOnlyFinalSegments().ending(at: now())
        do {
            try await persist(closed)
        } catch {
            guard current(gen, .stopping) else { return }
            await fail(.storage(describe(error)), gen)
            return
        }
        guard current(gen, .stopping) else { return }
        working = closed
        visible = closed
        progress = nil
        phase = .completed
        publish()
    }

    private func fail(_ kind: ListenError.Kind, _ gen: Int, discardingSession: Bool = false) async {
        guard generation == gen, !isFailing, phase.isActive else { return }
        isFailing = true
        phase = .failed
        progress = nil
        await engine.cancel()
        var saveFailure: String?
        if discardingSession {
            if let id = working?.id { try? await store.delete(id) }
            working = nil
        } else if let session = working, session.finalSegments.isEmpty {
            try? await discard(session.id)
            working = nil
        } else if let session = working {
            let closed = session.keepingOnlyFinalSegments().ending(at: now(), interrupted: true)
            working = closed
            do { try await persist(closed) } catch { saveFailure = describe(error) }
        }
        error = ListenError(kind: kind, saveFailure: saveFailure)
        visible = working
        isFailing = false
        publish()
    }

    private func persist(_ session: TranscriptSession) async throws {
        try await afterPendingSaves { [store] in try await store.save(session) }
    }

    /// Waits for earlier saves, so a save still in flight cannot bring the file back.
    private func discard(_ id: UUID) async throws {
        try await afterPendingSaves { [store] in try await store.delete(id) }
    }

    private func afterPendingSaves(_ operation: @escaping @Sendable () async throws -> Void) async throws {
        let previous = saveChain
        let task = Task {
            _ = await previous?.result
            try await operation()
        }
        saveChain = task
        try await task.value
    }

    private func engineError(_ error: any Error) -> SpeechEngineError {
        if error is CancellationError { return .failed("The audio engine call was cancelled before it finished.") }
        return (error as? SpeechEngineError) ?? .failed(error.localizedDescription)
    }

    private func describe(_ error: any Error) -> String {
        error.localizedDescription
    }
}

private enum DrainOutcome: Sendable { case drained, timedOut, cancelled }
private enum CommandOutcome: Sendable {
    case answered
    case refused(SpeechEngineError)
    case timedOut
}

@MainActor
private final class Race<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, Never>?
    private var decision: Value?

    func decide(_ value: Value) {
        guard decision == nil else { return }
        decision = value
        continuation?.resume(returning: value)
        continuation = nil
    }

    func wait() async -> Value {
        await withCheckedContinuation { continuation in
            if let decision { continuation.resume(returning: decision) } else { self.continuation = continuation }
        }
    }
}
