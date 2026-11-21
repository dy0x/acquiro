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
    }

    public let kind: Kind
    /// Set when the transcript could not be saved after another failure, so both are told.
    public let saveFailure: String?

    public var message: String {
        let base: String
        switch kind {
        case .engine(let error): base = error.errorDescription ?? "Transcription failed."
        case .interrupted: base = "Audio was interrupted. Start a new session to resume listening."
        case .finalizeTimedOut: base = "Transcription finalization timed out. Previously finalized text has been saved."
        case .storage(let detail): base = "Transcript saving failed: \(detail)"
        }
        guard let saveFailure else { return base }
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
/// can be followed by another call, so each one re-checks the phase before it acts.
///
/// ## States
///
/// `idle` → `preparing` → `recording` ⇄ `paused` → `stopping` → `completed`; `interrupted` is the
/// moment between an audio interruption and its stop; `failed` can follow any active state. The
/// labels and `isActive` are `TranscriptionStatus`'s, as in Flutter. From `idle`, `completed` and
/// `failed` a new `start` is allowed.
///
/// ## Rules, from the Flutter plugin
///
/// - **One at a time.** `start` and `prepare` throw `alreadyActive` while a session is active. The
///   phase changes before the first `await`, so two calls in the same turn cannot both pass.
/// - **Save before publishing.** A final result is merged, written to disk, and only then published.
///   Provisional results are published at once, because they are never saved. The session file is
///   written when a session starts (so a crash leaves it to be marked interrupted) and again at
///   every final result, at stop and on failure. If a write fails, the session fails: the text it
///   holds stays visible with the error, never silently unsaved.
/// - **Failure keeps text.** On failure the engine is cancelled, provisional text is dropped, the
///   session is ended and marked interrupted, and saved. If that save fails too, the error says so.
/// - **Interruptions end the session.** An interruption, a media reset or a route change of the four
///   kinds in `SpeechRouteChangeReason` while recording or paused marks the session interrupted and
///   stops it, through the normal finalizing stop. The microphone is never restarted. Results the
///   engine still holds are kept. The same events while stopping, or after, change nothing.
/// - **Stop is finalizing, with a limit.** `stop` asks the engine to finish, waits for every result
///   to be merged, saves, then completes. If that takes longer than `finalizeTimeout` on `clock`,
///   the session fails with `finalizeTimedOut`; final text already saved is kept.
/// - **Cancelling a caller never ends a recording.** Cancelling the task that called `start` during
///   `prepare` returns to `idle` with nothing saved. After that point only `stop` ends it. `stop`
///   during `preparing` cancels the preparation.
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
    private let now: @Sendable () -> Date
    private let makeID: @Sendable () -> UUID
    private let makeTitle: @Sendable (Date) -> String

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
    private var subscribers: [UUID: AsyncStream<ListenSnapshot>.Continuation] = [:]

    /// - Parameters:
    ///   - finalizeTimeout: How long `stop` may take before the session fails. Flutter: 15 seconds.
    ///   - clock: Times the finalize limit. Tests pass a manual clock.
    ///   - now: The time a session starts and ends.
    ///   - makeID: A new session's id. Tests fix it.
    ///   - makeTitle: A new session's title from its start time. Flutter: `Listening · <date, time>`.
    public init(
        engine: any SpeechEngine,
        store: any TranscriptStoring,
        clock: any Clock<Duration> = ContinuousClock(),
        finalizeTimeout: Duration = .seconds(15),
        now: @escaping @Sendable () -> Date = { Date() },
        makeID: @escaping @Sendable () -> UUID = { UUID() },
        makeTitle: @escaping @Sendable (Date) -> String = ListenSession.defaultTitle
    ) {
        self.engine = engine
        self.store = store
        self.clock = clock
        self.finalizeTimeout = finalizeTimeout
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
    }

    // MARK: Commands

    /// Makes the engine ready for `locale` (permission, model, download) without recording, then
    /// returns to `idle`. A failure is `failed` with an `error`.
    public func prepare(locale: TranscriptLocale) async throws {
        guard !isBusy else { throw ListenSessionError.alreadyActive }
        begin()
        await runPreparation { [self] in await performPrepare(locale) }
    }

    /// Prepares, then starts a new session and records. Returns when recording has begun, or when it
    /// failed (`status == .failed`) or was cancelled (`.idle`). Throws only `alreadyActive`.
    public func start(locale: TranscriptLocale) async throws {
        guard !isBusy else { throw ListenSessionError.alreadyActive }
        begin()
        await runPreparation { [self] in await performStart(locale) }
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

    /// Finalizes, saves and completes the session. Returns when it is `completed` or `failed`.
    /// Does nothing when nothing is recording. During preparation it cancels the preparation.
    public func stop() async {
        if phase == .preparing, let preparation {
            preparation.cancel()
            await preparation.value
        }
        guard phase == .recording || phase == .paused || phase == .interrupted else { return }
        phase = .stopping
        publish()
        let timer = Task { [clock, finalizeTimeout] in
            do { try await clock.sleep(for: finalizeTimeout) } catch { return }
            await self.finalizeTimedOut()
        }
        defer { timer.cancel() }
        // Unstructured on purpose: the caller being cancelled (a view going away) must not fail a
        // session that is part-way through saving.
        await Task { await self.finalize() }.value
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

    private func begin() {
        phase = .preparing
        working = nil
        visible = nil
        error = nil
        progress = nil
        publish()
    }

    /// Runs the preparing part in its own task so `stop` and the caller's cancellation can both
    /// cancel it, without either being able to cancel what comes after.
    private func runPreparation(_ body: @escaping @MainActor () async -> Void) async {
        let task = Task { await body() }
        preparation = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    private func performPrepare(_ locale: TranscriptLocale) async {
        defer { preparation = nil }
        do {
            try await prepareEngine(locale)
            try Task.checkCancellation()
            phase = .idle
            progress = nil
            publish()
        } catch {
            await preparationEnded(by: error)
        }
    }

    private func performStart(_ locale: TranscriptLocale) async {
        defer { preparation = nil }
        do {
            try await prepareEngine(locale)
            try Task.checkCancellation()
        } catch {
            await preparationEnded(by: error)
            return
        }
        // From here nothing cancels the start: the session exists, so only `stop` ends it. A new
        // task does not inherit the cancellation that `stop` or the caller may have just sent.
        await Task { await self.startRecording(locale) }.value
    }

    private func startRecording(_ locale: TranscriptLocale) async {
        let startedAt = now()
        let session = TranscriptSession(id: makeID(), title: makeTitle(startedAt), locale: locale, startedAt: startedAt)
        working = session
        do {
            try await store.save(session)
        } catch {
            await fail(.storage(describe(error)))
            return
        }
        let events: AsyncStream<SpeechEvent>
        do {
            events = try await engine.start(locale: locale)
        } catch {
            await fail(.engine(engineError(error)))
            return
        }
        phase = .recording
        progress = nil
        visible = working
        publish()
        consumer = Task { [self] in
            for await event in events { await handle(event) }
            await streamEnded()
        }
    }

    private func prepareEngine(_ locale: TranscriptLocale) async throws {
        // Progress comes from any thread and must arrive in order, so it goes through a stream.
        let (values, reporter) = AsyncStream.makeStream(of: Double.self, bufferingPolicy: .bufferingNewest(1))
        let forwarding = Task { for await value in values { setProgress(value) } }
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

    private func setProgress(_ value: Double) {
        guard phase == .preparing, value.isFinite else { return }
        progress = min(max(value, 0), 1)
        publish()
    }

    /// Preparation failed or was cancelled, before any session existed.
    private func preparationEnded(by error: any Error) async {
        if error is CancellationError || Task.isCancelled {
            await engine.cancel()
            guard phase == .preparing else { return }
            phase = .idle
            progress = nil
            publish()
        } else {
            await fail(.engine(engineError(error)))
        }
    }

    // MARK: Pausing and resuming

    private func transition(
        from: TranscriptionStatus, to: TranscriptionStatus,
        _ operation: (ListenSession) async throws -> Void
    ) async {
        guard phase == from, !isTransitioning else { return }
        isTransitioning = true
        defer { isTransitioning = false }
        error = nil
        do {
            try await operation(self)
        } catch is CancellationError {
            return
        } catch {
            guard phase == from else { return }
            self.error = ListenError(kind: .engine(engineError(error)), saveFailure: nil)
            publish()
            return
        }
        // An interruption or a failure may have taken over while the engine was answering.
        guard phase == from else { return }
        phase = to
        publish()
    }

    // MARK: Events

    private func handle(_ event: SpeechEvent) async {
        switch event {
        case .result(let result): await accept(result)
        case .interruptionBegan, .mediaServicesReset: audioChanged()
        case .routeChanged(let reason): if reason.endsSession { audioChanged() }
        case .interruptionEnded: break
        case .failed(let error): await fail(.engine(error))
        }
    }

    private var acceptsResults: Bool {
        !isFailing && (phase == .recording || phase == .paused || phase == .interrupted || phase == .stopping)
    }

    private func accept(_ result: SpeechResult) async {
        guard acceptsResults, let current = working, let merged = current.applying(result) else { return }
        working = merged
        if result.isFinal {
            do {
                try await store.save(merged)
            } catch {
                await fail(.storage(describe(error)))
                return
            }
            // Something may have ended the session while the write was running.
            guard acceptsResults, working?.id == merged.id else { return }
        }
        visible = working
        publish()
    }

    /// An interruption, a route change or a media reset. The session is marked interrupted and
    /// stopped; the stop runs on its own task because this runs on the event consumer, which `stop`
    /// waits for.
    private func audioChanged() {
        guard phase == .recording || phase == .paused else { return }
        working = working?.markingInterrupted()
        visible = visible?.markingInterrupted()
        error = ListenError(kind: .interrupted, saveFailure: nil)
        phase = .interrupted
        publish()
        Task { await self.stop() }
    }

    private func streamEnded() async {
        guard phase == .recording || phase == .paused || phase == .interrupted else { return }
        await fail(.engine(.endedUnexpectedly))
    }

    // MARK: Ending

    private func finalizeTimedOut() async {
        guard phase == .stopping else { return }
        await fail(.finalizeTimedOut)
    }

    private func finalize() async {
        do {
            try await engine.stop()
        } catch {
            guard phase == .stopping else { return }
            await fail(.engine(engineError(error)))
            return
        }
        // The engine finishes its stream after its last result; wait until all of it is merged.
        await consumer?.value
        guard phase == .stopping, let current = working else { return }
        let closed = current.keepingOnlyFinalSegments().ending(at: now())
        do {
            try await store.save(closed)
        } catch {
            guard phase == .stopping else { return }
            await fail(.storage(describe(error)))
            return
        }
        guard phase == .stopping else { return }
        working = closed
        visible = closed
        progress = nil
        phase = .completed
        publish()
    }

    /// Ends the session as failed. Anything that went wrong ends up here, once: a second failure
    /// while the first is being handled is dropped, so the first cause is the one reported.
    private func fail(_ kind: ListenError.Kind) async {
        guard !isFailing, phase.isActive else { return }
        isFailing = true
        defer { isFailing = false }
        phase = .failed
        progress = nil
        // Cancelling lets a pending `stop` on the engine return, and finishes the event stream.
        await engine.cancel()
        var saveFailure: String?
        if let current = working {
            let closed = current.keepingOnlyFinalSegments().ending(at: now(), interrupted: true)
            working = closed
            do { try await store.save(closed) } catch { saveFailure = describe(error) }
        }
        if case .storage = kind { saveFailure = nil }
        error = ListenError(kind: kind, saveFailure: saveFailure)
        visible = working
        publish()
    }

    private func engineError(_ error: any Error) -> SpeechEngineError {
        (error as? SpeechEngineError) ?? .failed(error.localizedDescription)
    }

    private func describe(_ error: any Error) -> String {
        error.localizedDescription
    }
}
