import Foundation

/// What the Listen screens read: the session's state and the transcript so far, as of the last
/// time anything was published. Every field is a value, so a snapshot can be kept.
public struct ListenSnapshot: Equatable, Sendable {
    /// Counts publishes from zero, so a view can tell a newer snapshot from an older one.
    public let sequence: Int
    public let status: TranscriptionStatus
    /// The session being recorded, or the one just finished or stopped. Final segments here have
    /// been written to disk; provisional ones have not and never will be.
    public let session: TranscriptSession?
    /// Why the last attempt failed or ended early. It stays set while the session is shown, as in
    /// Flutter, and clears when a new one starts.
    public let error: ListenError?
    /// The speech model download, 0...1, while there is one.
    public let progress: Double?
}

/// A reason Listen stopped or could not start, and the words for it.
public struct ListenError: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case engine(SpeechEngineError)
        /// An interruption, route change or media reset ended the recording. The session is
        /// finished and marked interrupted; the user starts a new one.
        case interrupted
        /// The engine did not finish within the time stop gives it (15 seconds).
        case finalizeTimedOut
        /// A transcript could not be written. The detail is the system's message.
        case storage(String)
        /// The new session's file could not be created, so recording never began. Nothing was
        /// recorded and nothing is kept.
        case sessionFileUnavailable(String)
    }

    public let kind: Kind
    /// Set when the save that closes the session (after a failure, or at stop) failed too, so the
    /// transcript on disk may be missing text that the snapshot still shows. When it is nil the
    /// closing save worked: whatever the session held when it ended is on disk.
    public let saveFailure: String?

    public var message: String {
        let base: String
        switch kind {
        case .engine(let error): base = error.errorDescription ?? "Transcription failed."
        case .interrupted: base = "Audio was interrupted. Start a new session to resume listening."
        case .finalizeTimedOut: base = "Transcription finalization timed out. Previously finalized text has been saved."
        case .storage(let detail): base = "Transcript saving failed: \(detail)"
        case .sessionFileUnavailable(let detail): base = "Could not start a new transcript: \(detail)"
        }
        guard let saveFailure else {
            // A write failed and stopped the recording, but the retry that closes the session
            // worked: say so rather than claim the text is lost.
            if case .storage = kind { return "\(base) The transcript was saved when the recording stopped." }
            return base
        }
        if case .storage = kind { return base }
        return "\(base) Transcript saving also failed: \(saveFailure)"
    }
}

/// A call that cannot be done now. Failures of the recording itself are not thrown; they are the
/// session's `failed` status and its `error`, as in Flutter.
public enum ListenSessionError: Error, Equatable, Sendable, LocalizedError {
    /// A session is preparing, recording, paused or being saved. There is one at a time.
    case alreadyActive
    /// The session being recorded cannot be deleted. Stop it first.
    case cannotDeleteActiveSession

    public var errorDescription: String? {
        switch self {
        case .alreadyActive: "A transcription operation is already active."
        case .cannotDeleteActiveSession: "Stop recording before deleting this session."
        }
    }
}

/// Listen's recording state machine: the Flutter `LiveTranscriptionService` and
/// `TranscriptionController` without Apple's frameworks. It drives a `SpeechEngine`, merges the
/// engine's results into a `TranscriptSession`, saves through a `TranscriptStoring`, and publishes
/// `ListenSnapshot`s for the UI.
///
/// ## Why `@MainActor`
///
/// The session is what the Listen tab, the recording bar and the lookup sheet read, so its state
/// belongs on the main actor, where an `@Observable` wrapper (slice 52) can read it without a hop.
/// The two things that must not run there do not: the engine owns its audio threads and delivers
/// results through a stream, and the store is only reached through `TranscriptStoring`, whose
/// calls run elsewhere (`TranscriptStoreHandle`). An `actor` would put the hop on every read for
/// no gain, as nothing in here is slow. The cost of the main actor is re-entrancy: every `await`
/// can be followed by another call, so each one re-checks the session and phase it began in.
///
/// ## States
///
/// `idle` → `preparing` → `recording` ⇄ `paused` → `stopping` → `completed`; `interrupted` is the
/// moment between an audio interruption and its stop; `failed` can follow any active state. The
/// labels and `isActive` are `TranscriptionStatus`'s, as in Flutter. From `idle`, `completed` and
/// `failed` a new `start` is allowed.
///
/// ## How it stays ordered
///
/// Four mechanisms carry the guarantees below; each exists because the main actor lets other work
/// run at every `await`.
///
/// - **A generation** counts sessions. Every background piece of work (the event consumer, the
///   finalizing stop, the stop timer, a pause or resume) remembers the generation it began in and
///   does nothing after an `await` if a newer one has begun. A late result, a late `pause` return
///   or a late finish from a session that failed cannot touch the one that replaced it.
/// - **One lane for engine commands, across sessions.** `pause`, `resume` and the finalizing `stop`
///   run one at a time, in the order asked. A stop requested during a pause or resume waits for
///   it, so a `resume` that finishes late cannot leave the microphone on behind a completed
///   session. `fail` (which only `cancel`s the engine) is never behind the lane. The lane outlives
///   a session: a new session's `prepare` waits for it to drain, so the tail of the old session's
///   `stop` or `pause` cannot run after the new `start` and silence its microphone. The wait is
///   bounded by `engineResponseTimeout`; if the engine still has not returned, the new session
///   fails (nothing recorded) and the next `start` waits again.
/// - **One save chain per session.** Saves of a session run strictly in the order they were asked, whatever
///   the priority of the task that asks. The closing save of a failure or a stop therefore always
///   lands after a final result's save that is still running, and the file never ends up
///   unfinished while the screen says it is finished.
/// - **`stop` and failure settle before they return.** Anything that ends a session (a stop, an
///   interruption, the finalize timeout, a failure) ends with the session `completed`, `failed` or
///   `idle`, and `stop()` waits for that, whoever started the ending. After `await stop()` the
///   status is never `stopping`, and a new `start` is allowed.
///
/// ## Rules, from the Flutter plugin
///
/// - **One at a time.** `start` and `prepare` throw `alreadyActive` while a session is active. The
///   phase changes before the first `await`, so two calls in the same turn cannot both pass.
/// - **Save before publishing.** A final result is merged, written to disk, and only then published.
///   Provisional results are published at once, because they are never saved. The session file is
///   written when a session starts (so a crash leaves it to be marked interrupted) and again at
///   every final result, at stop and on failure. If a write fails, the session fails: the text it
///   holds stays visible with the error. That text may not be on disk; `ListenError.saveFailure`
///   says whether the closing save managed it.
/// - **Failure keeps text.** On failure the engine is cancelled, provisional text is dropped, the
///   session is ended and marked interrupted, and saved. If that save fails too, the error says so.
/// - **Interruptions end the session.** An interruption, a media reset or a route change of the four
///   kinds in `SpeechRouteChangeReason` while recording or paused marks the session interrupted and
///   stops it, through the normal finalizing stop. The microphone is never restarted. Results the
///   engine still holds are kept. The same events while stopping, or after, change nothing.
/// - **Stop is finalizing, with a limit.** `stop` asks the engine to finish, waits for every result
///   to be merged, saves, then completes. If that takes longer than `finalizeTimeout` on `clock`
///   (counted from the request, so a stop stuck behind a pause is covered too), the session fails
///   with `finalizeTimedOut`; final text already saved is kept.
/// - **Cancelling a caller never ends a recording.** Cancelling the task that called `start` while
///   it is preparing, saving the new session's file or starting the engine, or calling `stop`
///   then, returns to `idle`: the engine is cancelled, and the empty session file is deleted. After
///   recording has begun only `stop` ends it.
@MainActor
public final class ListenSession {
    /// The last published state. Read this, or iterate `updates()`.
    public private(set) var snapshot: ListenSnapshot

    /// A session is preparing, recording, paused, stopping or being torn down after a failure. The
    /// recording bar shows and the session cannot be deleted.
    public var isBusy: Bool { isFailing || phase.isActive }

    private let engine: any SpeechEngine
    private let store: any TranscriptStoring
    private let clock: any Clock<Duration>
    private let finalizeTimeout: Duration
    private let engineResponseTimeout: Duration
    private let now: @Sendable () -> Date
    private let makeID: @Sendable () -> UUID
    private let makeTitle: @Sendable (Date) -> String

    /// Counts sessions; see "How it stays ordered".
    private var generation = 0
    /// What the machine is doing now. `snapshot` lags it by design: it moves when the work behind a
    /// change (a save, mostly) is done.
    private var phase: TranscriptionStatus = .idle
    /// The session in memory, with every merged result, including a final one still being written.
    private var working: TranscriptSession?
    /// The session as the UI may see it. Final text gets here only after it is saved.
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

    /// - Parameters:
    ///   - finalizeTimeout: How long `stop` may take before the session fails. Flutter: 15 seconds.
    ///   - engineResponseTimeout: How long the engine may take to answer a `pause` or `resume`, and
    ///     how long a new session waits for the previous session's engine calls to return, before
    ///     the session fails. Neither has a limit in Flutter.
    ///   - clock: Times the finalize limit. Tests pass a manual clock.
    ///   - now: The time a session starts and ends.
    ///   - makeID: A new session's id. Tests fix it.
    ///   - makeTitle: A new session's title from its start time. Flutter: `Listening · <date, time>`.
    public init(
        engine: any SpeechEngine,
        store: any TranscriptStoring,
        clock: any Clock<Duration> = ContinuousClock(),
        finalizeTimeout: Duration = .seconds(15),
        engineResponseTimeout: Duration = .seconds(10),
        now: @escaping @Sendable () -> Date = { Date() },
        makeID: @escaping @Sendable () -> UUID = { UUID() },
        makeTitle: @escaping @Sendable (Date) -> String = ListenSession.defaultTitle
    ) {
        self.engine = engine
        self.store = store
        self.clock = clock
        self.finalizeTimeout = finalizeTimeout
        self.engineResponseTimeout = engineResponseTimeout
        self.now = now
        self.makeID = makeID
        self.makeTitle = makeTitle
        snapshot = ListenSnapshot(sequence: 0, status: .idle, session: nil, error: nil, progress: nil)
    }

    public nonisolated static func defaultTitle(_ date: Date) -> String {
        "Listening · \(date.formatted(date: .abbreviated, time: .shortened))"
    }

    // MARK: Observing

    /// Snapshots as they are published, starting with the current one. The default keeps only the
    /// newest, which is all a view needs, because each snapshot is the whole state.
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
        snapshot = ListenSnapshot(sequence: sequence, status: phase, session: visible, error: error, progress: progress)
        for continuation in subscribers.values { continuation.yield(snapshot) }
        if !isBusy {
            let waiting = settleWaiters
            settleWaiters = []
            for waiter in waiting { waiter.resume() }
        }
    }

    /// Returns when no session is active or being torn down.
    private func settled() async {
        guard isBusy else { return }
        await withCheckedContinuation { settleWaiters.append($0) }
    }

    // MARK: Commands

    /// Makes the engine ready for `locale` (permission, model, download) without recording, then
    /// returns to `idle`. A failure is `failed` with an `error`.
    public func prepare(locale: TranscriptLocale) async throws {
        guard !isBusy else { throw ListenSessionError.alreadyActive }
        let gen = begin()
        await runPreparation(gen) { [self] in await performPrepare(locale, gen) }
    }

    /// Prepares, then starts a new session and records. Returns when recording has begun, or when it
    /// failed (`status == .failed`) or was cancelled (`.idle`). Throws only `alreadyActive`.
    public func start(locale: TranscriptLocale) async throws {
        guard !isBusy else { throw ListenSessionError.alreadyActive }
        let gen = begin()
        await runPreparation(gen) { [self] in await performStart(locale, gen) }
    }

    /// Microphone off, session kept. Does nothing unless recording. If iOS refuses, the session
    /// keeps recording and the error is published.
    public func pause() async {
        await transition(from: .recording, to: .paused) { try await $0.engine.pause() }
    }

    /// Microphone on again. Does nothing unless paused. If iOS refuses, the session stays paused.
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

    /// Deletes a saved session. The one being recorded cannot be deleted. A finished session that
    /// is still on screen leaves it.
    public func deleteSession(_ id: UUID) async throws {
        if isBusy, working?.id == id { throw ListenSessionError.cannotDeleteActiveSession }
        try await store.delete(id)
        if !isBusy, working?.id == id {
            working = nil
            visible = nil
            error = nil
            phase = .idle
            publish()
        }
    }

    /// Saved sessions, newest first, without the one being recorded.
    public func savedSessions() async throws -> [TranscriptSession] {
        let all = try await store.list()
        guard isBusy, let active = working?.id else { return all }
        return all.filter { $0.id != active }
    }

    public func savedSession(_ id: UUID) async throws -> TranscriptSession? {
        try await store.read(id)
    }

    // MARK: Starting

    /// A new session begins: nothing from an earlier one may carry over, and anything of it that is
    /// still running is cut off by the new generation.
    private func begin() -> Int {
        generation += 1
        phase = .preparing
        working = nil
        visible = nil
        error = nil
        progress = nil
        isTransitioning = false
        // The old consumer is idle (the old session ended) or ignoring everything by generation;
        // cancelling frees it even if the old engine never finishes its stream.
        consumer?.cancel()
        consumer = nil
        // The lane is not reset: a new session's `prepare` waits for it. See `waitForEngineCalls`.
        saveChain = nil
        publish()
        return generation
    }

    private func current(_ gen: Int, _ expected: TranscriptionStatus) -> Bool {
        generation == gen && phase == expected
    }

    /// Runs the preparing part in its own task so `stop` and the caller's cancellation can both
    /// cancel it, without either being able to cancel what comes after.
    private func runPreparation(_ gen: Int, _ body: @escaping @MainActor () async -> Void) async {
        let task = Task { await body() }
        preparation = task
        await withTaskCancellationHandler { await task.value } onCancel: {
            task.cancel()
            Task { @MainActor in await self.cancelPreparation(gen) }
        }
    }

    /// A stop or the caller's cancellation reached a start that is still preparing. The task is
    /// flagged, and the engine is told: a `prepare` waiting on a permission prompt or a download
    /// need not look at task cancellation, but it must end on `cancel()`.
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

    private func performStart(_ locale: TranscriptLocale, _ gen: Int) async {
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
        // A new task does not inherit the cancellation that `stop` or the caller may send from
        // here on; `startRecording` looks for it itself, at the points where it can still undo.
        await Task { await self.startRecording(locale, gen, outer) }.value
    }

    /// Creates the session, saves it, starts the engine. A stop or a cancellation that arrives
    /// during any of it, up to the moment recording begins, is honoured: the engine is cancelled
    /// and the session file this created is deleted. After that point it is a recording and only
    /// `stop` ends it.
    private func startRecording(_ locale: TranscriptLocale, _ gen: Int, _ outer: Task<Void, Never>?) async {
        guard current(gen, .preparing) else { return }
        let startedAt = now()
        let session = TranscriptSession(id: makeID(), title: makeTitle(startedAt), locale: locale, startedAt: startedAt)
        working = session
        do {
            try await persist(session)
        } catch {
            // Nothing was recorded either way. A stop or cancellation that was asked for wins over
            // the failure: the start is simply undone.
            if outer?.isCancelled == true { await abandonStart(session.id, gen) } else {
                await fail(.sessionFileUnavailable(describe(error)), gen, discardingSession: true)
            }
            return
        }
        if outer?.isCancelled == true { await abandonStart(session.id, gen); return }
        let events: AsyncStream<SpeechEvent>
        do {
            events = try await engine.start(locale: locale)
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

    /// Cancelled after the session file was written: nothing was recorded, so nothing is kept.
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

    /// Waits until every `pause`, `resume` and `stop` of an earlier session has returned from the
    /// engine, so none of them can run after this session's `prepare` and `start`. Their return is
    /// what `cancel()` is for, so the wait is short; if the engine still has not answered after
    /// `engineResponseTimeout`, this start fails (nothing was recorded) and a later start waits
    /// again. False if the start ended here.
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
            // A cancel that lost the race to `.drained` must not start the engine.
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
        // Progress comes from any thread and must arrive in order, so it goes through a stream.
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

    /// Preparation failed or was cancelled, before any session existed. A cancelled preparation
    /// ends with `engine.cancel()` again: that is what releases a locale the engine reserved if
    /// `prepare` finished just as the cancellation arrived.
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

    // MARK: Pausing and resuming

    private func transition(
        from: TranscriptionStatus, to: TranscriptionStatus,
        _ operation: @escaping @MainActor (ListenSession) async throws -> Void
    ) async {
        guard phase == from, !isTransitioning else { return }
        isTransitioning = true
        let gen = generation
        await enqueue { [self] finished in
            // Whatever ran before this in the lane may have ended or changed the session.
            guard current(gen, from) else { return }
            error = nil
            // The engine call is raced against a limit. If the engine never answers, the session
            // fails (saving its text) and the caller returns, but the lane stays held until the
            // call does return, so nothing of a later session can start behind it.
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
                // An interruption, a stop or a failure may have taken over while the engine answered.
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
            // A call that answered late may have re-engaged capture after `fail` cancelled the
            // engine. The lane is still held, so cancelling again cannot hit a later session.
            if case .timedOut = outcome { await engine.cancel() }
        }
    }

    /// Runs `body` after everything already in the lane has finished. The caller resumes when
    /// `body` calls `finished`, or when it returns; the lane is held until it returns.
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

    // MARK: Events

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
            // Something may have ended the session while the write was running.
            guard generation == gen, acceptsResults, working?.id == merged.id else { return }
        }
        visible = working
        publish()
    }

    /// An interruption, a route change or a media reset. The session is marked interrupted and
    /// stopped. Nothing here waits: this runs on the event consumer, which the stop waits for.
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

    // MARK: Ending

    /// Starts the ending of a recording, once. The work runs in the lane, so it waits for a pause
    /// or resume that is still in flight, on its own tasks, so the caller going away does not
    /// matter. The timeout counts from here.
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
        // The engine finishes its stream after its last result; wait until all of it is merged.
        await draining?.value
        guard current(gen, .stopping), let session = working else { return }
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

    /// Ends the session as failed. Anything that went wrong ends up here, once: a second failure
    /// while the first is being handled is dropped, so the first cause is the one reported. It
    /// does not wait for the lane, so a stop or pause the engine never answers cannot hold it.
    private func fail(_ kind: ListenError.Kind, _ gen: Int, discardingSession: Bool = false) async {
        guard generation == gen, !isFailing, phase.isActive else { return }
        isFailing = true
        phase = .failed
        progress = nil
        // Cancelling lets a pending `stop` on the engine return, and finishes the event stream.
        await engine.cancel()
        var saveFailure: String?
        if discardingSession {
            // Recording never began: no transcript, and no empty file for the list to show.
            if let id = working?.id { try? await store.delete(id) }
            working = nil
        } else if let session = working {
            let closed = session.keepingOnlyFinalSegments().ending(at: now(), interrupted: true)
            working = closed
            // The same chain as every other save, so this one is the last word on the file.
            do { try await persist(closed) } catch { saveFailure = describe(error) }
        }
        error = ListenError(kind: kind, saveFailure: saveFailure)
        visible = working
        isFailing = false
        publish()
    }

    /// Saves in the order asked: each save waits for the one before it, so the order does not
    /// depend on the priority of the task asking. A save that failed does not hold up the next.
    private func persist(_ session: TranscriptSession) async throws {
        let previous = saveChain
        let task = Task { [store] in
            _ = await previous?.result
            try await store.save(session)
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

/// The first of several things to happen, decided once. Everything that touches it runs on the main
/// actor, so no lock is needed; a decision made before anyone waits is kept.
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
