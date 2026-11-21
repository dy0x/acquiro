import Foundation
import Testing
@testable import ListenKit

final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.withLock { value } }
    func set() { lock.withLock { value = true } }
}

/// The guarantees that hold when things overlap: a stop that returns only when the session has
/// settled, engine commands that never run together, a cancel that really cancels, saves that land
/// in order, and an old session that cannot reach into the new one.
@MainActor
@Suite struct ListenSessionOrderingTests {
    private func yield(_ times: Int = 40) async { for _ in 0..<times { await Task.yield() } }

    // MARK: stop() settles

    @Test(.timeLimit(.minutes(1)))
    func whenAStopTimesOutStopReturnsOnlyAfterTheSessionIsFailedAndSaved() async throws {
        // The real store, because its actor hop is what let `stop` return while the failure was
        // still saving. Ten rounds, as the window was a race.
        for _ in 0..<10 {
            let folder = TemporaryFolder()
            defer { folder.remove() }
            let handle = try await TranscriptStoreHandle.open(directory: folder.child("Listen"))
            let rig = Rig(engine: { $0.stopGate = Gate() }, backing: handle)
            try await rig.startRecording()
            rig.emit("你好。", 0, 900, final: true)
            await rig.wait { $0.session?.finalSegments.count == 1 }
            let stopping = Task { await rig.session.stop() }
            await rig.waitFor(.stopping)
            await rig.waitUntil("the timer is running") { rig.clock.sleeperCount == 1 }
            rig.clock.advance(by: .seconds(15))
            await stopping.value

            #expect(rig.session.snapshot.status == .failed && !rig.session.isBusy)
            #expect(rig.session.snapshot.error?.kind == .finalizeTimedOut)
            let onDisk = try #require(try await handle.read(Rig.sessionID))
            #expect(onDisk.interrupted && onDisk.endedAt == Rig.endedAt && onDisk.plainText == "你好。")
            try await rig.session.start(locale: .defaultMandarin) // not alreadyActive
            #expect(rig.session.snapshot.status == .recording)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func aStopCalledWhileAnInterruptionsStopIsRunningWaitsForIt() async throws {
        let hold = Gate()
        let rig = Rig(engine: { $0.stopGate = hold })
        try await rig.startRecording()
        rig.emit("你好。", 0, 900, final: true)
        rig.engine.emit(.interruptionBegan)
        await rig.waitFor(.stopping)
        let returned = Flag()
        let second = Task { await rig.session.stop(); returned.set() }
        await yield()
        #expect(!returned.isSet && rig.session.snapshot.status == .stopping)
        hold.open()
        await second.value
        #expect(rig.session.snapshot.status == .completed && rig.session.snapshot.session?.interrupted == true)
        #expect(rig.engine.count("stop") == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func aStopCalledWhileTheTimeoutIsFailingTheSessionWaitsForTheFailure() async throws {
        let rig = Rig(engine: { $0.stopGate = Gate() })
        try await rig.startRecording()
        let first = Task { await rig.session.stop() }
        await rig.waitFor(.stopping)
        await rig.waitUntil { rig.clock.sleeperCount == 1 }
        rig.store.parkSaves = true
        rig.clock.advance(by: .seconds(15))
        await rig.waitUntil("the failure is saving") { rig.store.parkedCount == 1 }
        let returned = Flag()
        let second = Task { await rig.session.stop(); returned.set() }
        await yield()
        #expect(!returned.isSet)
        rig.store.releaseNewestParked()
        await second.value
        await first.value
        #expect(rig.session.snapshot.status == .failed && !rig.session.isBusy)
    }

    // MARK: Engine commands never overlap

    @Test(.timeLimit(.minutes(1)))
    func aStopDuringAPauseWaitsForThePauseAndTheSessionEndsCompleted() async throws {
        let hold = Gate()
        let rig = Rig(engine: { $0.pauseGate = hold })
        try await rig.startRecording()
        let pausing = Task { await rig.session.pause() }
        await rig.waitUntil { hold.waiterCount == 1 }
        let stopping = Task { await rig.session.stop() }
        await rig.waitFor(.stopping)
        await yield()
        #expect(rig.engine.count("stop") == 0) // not while the pause is open
        hold.open()
        await pausing.value
        await stopping.value
        #expect(rig.engine.calls == ["prepare", "start", "pause", "stop"] && !rig.engine.overlapped)
        #expect(rig.session.snapshot.status == .completed) // the pause did not make it "paused" again
    }

    @Test(.timeLimit(.minutes(1)))
    func anInterruptionDuringAResumeWaitsForTheResumeSoTheMicrophoneEndsOff() async throws {
        let hold = Gate()
        let rig = Rig(engine: { $0.resumeGate = hold })
        try await rig.startRecording()
        await rig.session.pause()
        let resuming = Task { await rig.session.resume() }
        await rig.waitUntil { hold.waiterCount == 1 }
        rig.engine.emit(.interruptionBegan)
        await rig.waitFor(.stopping)
        await yield()
        #expect(rig.engine.count("stop") == 0)
        hold.open()
        await resuming.value
        await rig.waitFor(.completed)
        #expect(rig.engine.calls.suffix(2) == ["resume", "stop"] && !rig.engine.overlapped)
        #expect(rig.session.snapshot.session?.interrupted == true)
    }

    @Test(.timeLimit(.minutes(1)))
    func aPauseTheEngineNeverAnswersFailsTheSessionAndPauseReturns() async throws {
        let stuck = Gate(honoursCancellation: false, abortedByCancel: false)
        let rig = Rig(engine: { $0.pauseGate = stuck })
        try await rig.startRecording()
        rig.emit("你好。", 0, 900, final: true)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        let pausing = Task { await rig.session.pause() }
        await rig.waitUntil("the pause is open") { stuck.waiterCount == 1 }
        await rig.waitUntil("its limit is running") { rig.clock.sleeperCount == 1 }
        rig.clock.advance(by: .seconds(10))
        await pausing.value // returns although the engine call has not
        let snapshot = rig.session.snapshot
        #expect(snapshot.status == .failed && snapshot.error?.kind == .engine(.notResponding))
        #expect(snapshot.session?.plainText == "你好。" && snapshot.session?.interrupted == true)
        #expect(rig.store.stored(Rig.sessionID)?.endedAt == Rig.endedAt)
        stuck.open()
    }

    @Test(.timeLimit(.minutes(1)))
    func aResumeTheEngineNeverAnswersFailsTheSessionToo() async throws {
        let stuck = Gate(honoursCancellation: false, abortedByCancel: true)
        let rig = Rig(engine: { $0.resumeGate = stuck })
        try await rig.startRecording()
        await rig.session.pause()
        let resuming = Task { await rig.session.resume() }
        await rig.waitUntil { stuck.waiterCount == 1 && rig.clock.sleeperCount == 1 }
        rig.clock.advance(by: .seconds(10))
        await resuming.value
        #expect(rig.session.snapshot.status == .failed && rig.session.snapshot.error?.kind == .engine(.notResponding))
    }

    @Test(.timeLimit(.minutes(1)))
    func aStopBehindAPauseTheEngineNeverAnswersEndsFailedToo() async throws {
        let rig = Rig(engine: { $0.pauseGate = Gate(honoursCancellation: false) })
        try await rig.startRecording()
        let pausing = Task { await rig.session.pause() }
        await rig.waitUntil { rig.engine.calls.contains("pause") }
        let stopping = Task { await rig.session.stop() }
        await rig.waitFor(.stopping)
        await rig.waitUntil { rig.clock.sleeperCount == 2 } // the pause's limit and the stop's
        rig.clock.advance(by: .seconds(15))
        await stopping.value
        await pausing.value
        #expect(rig.session.snapshot.status == .failed && !rig.session.isBusy)
    }

    @Test func anEngineThatCancelsAPauseWithoutBeingAskedIsReportedNotIgnored() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.engine.pauseError = CancellationError()
        await rig.session.pause()
        #expect(rig.session.snapshot.status == .recording)
        #expect(rig.session.snapshot.error?.message == "The audio engine call was cancelled before it finished.")
    }

    // MARK: A new session waits for the old session's engine calls

    @Test(.timeLimit(.minutes(1)))
    func aStopThatReturnsAfterTheTimeoutDoesNotOverlapTheNextSession() async throws {
        let stuck = Gate(honoursCancellation: false, abortedByCancel: false) // returns only after cancel(), later
        let rig = Rig(engine: { $0.stopGate = stuck })
        try await rig.startRecording()
        let stopping = Task { await rig.session.stop() }
        await rig.waitFor(.stopping)
        await rig.waitUntil { rig.clock.sleeperCount == 1 }
        rig.clock.advance(by: .seconds(15))
        await stopping.value
        #expect(rig.session.snapshot.status == .failed)

        let again = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil("the new start is waiting for the old stop") { rig.clock.sleeperCount == 1 }
        await yield()
        #expect(rig.engine.count("prepare") == 1) // not prepared while the old stop is unwinding
        #expect(rig.session.snapshot.status == .preparing)
        stuck.open() // the old stop returns, after cancel
        try await again.value
        #expect(rig.session.snapshot.status == .recording)
        await rig.session.pause()
        #expect(rig.engine.calls == ["prepare", "start", "stop", "cancel", "prepare", "start", "pause"])
        #expect(!rig.engine.overlapped)
    }

    @Test(.timeLimit(.minutes(1)))
    func aFailureDuringAPauseThatReturnsLateDoesNotOverlapTheNextSession() async throws {
        let stuck = Gate(honoursCancellation: false, abortedByCancel: false)
        let rig = Rig(engine: { $0.pauseGate = stuck })
        try await rig.startRecording()
        let pausing = Task { await rig.session.pause() }
        await rig.waitUntil { stuck.waiterCount == 1 }
        rig.engine.emit(.failed(.audioGap))
        await rig.waitFor(.failed)
        let again = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { rig.clock.sleeperCount >= 1 }
        await yield()
        #expect(rig.engine.count("prepare") == 1)
        stuck.open()
        await pausing.value
        try await again.value
        #expect(rig.session.snapshot.status == .recording)
        await rig.session.pause() // the new session's own pause works, and nothing of the old one is left
        #expect(rig.session.snapshot.status == .paused && !rig.engine.overlapped)
    }

    @Test(.timeLimit(.minutes(1)))
    func aStartThatWaitsTooLongForTheOldEngineCallsFailsAndALaterOneSucceeds() async throws {
        let stuck = Gate(honoursCancellation: false, abortedByCancel: false)
        let rig = Rig(engine: { $0.stopGate = stuck })
        try await rig.startRecording()
        let stopping = Task { await rig.session.stop() }
        await rig.waitUntil { rig.clock.sleeperCount == 1 }
        rig.clock.advance(by: .seconds(15))
        await stopping.value

        let again = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { rig.clock.sleeperCount == 1 }
        rig.clock.advance(by: .seconds(10))
        try await again.value
        #expect(rig.session.snapshot.status == .failed)
        #expect(rig.session.snapshot.error?.message.contains("still releasing the microphone") == true)
        #expect(rig.engine.count("prepare") == 1 && rig.session.snapshot.session == nil)

        // The engine has still not returned, so the next try waits again rather than overlapping.
        let third = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { rig.clock.sleeperCount == 1 }
        #expect(rig.engine.count("prepare") == 1)
        stuck.open()
        try await third.value
        #expect(rig.session.snapshot.status == .recording && !rig.engine.overlapped)
    }

    @Test(.timeLimit(.minutes(1)))
    func stopWhileAStartIsWaitingForTheOldEngineCallsEndsItIdle() async throws {
        let stuck = Gate(honoursCancellation: false, abortedByCancel: false)
        let rig = Rig(engine: { $0.stopGate = stuck })
        try await rig.startRecording()
        let stopping = Task { await rig.session.stop() }
        await rig.waitUntil { rig.clock.sleeperCount == 1 }
        rig.clock.advance(by: .seconds(15))
        await stopping.value
        let again = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { rig.clock.sleeperCount == 1 }
        await rig.session.stop() // the user gives up
        try await again.value
        #expect(rig.session.snapshot.status == .idle && rig.engine.count("prepare") == 1)
        stuck.open()
    }

    // MARK: Events that were already queued when capture began

    @Test func aRouteChangeTheEngineQueuedBeforeStartReturnedEndsTheSessionSoEnginesMustNotSendOne() async throws {
        // Pins the contract on `SpeechEngine`: the session cannot tell early from late, so an
        // interruption in the stream ends the session. Slice 51 reports them only once capture runs.
        let rig = Rig(engine: { $0.eventsOnStart = [.routeChanged(.newDeviceAvailable)] })
        try await rig.session.start(locale: .defaultMandarin)
        await rig.waitFor(.completed)
        #expect(rig.session.snapshot.session?.interrupted == true)
    }

    // MARK: Cancelling while preparing

    @Test(.timeLimit(.minutes(1)))
    func cancellingTheCallerReachesAnEngineThatIgnoresTaskCancellation() async throws {
        let gate = Gate(honoursCancellation: false)
        let rig = Rig(engine: { $0.prepareGate = gate })
        let start = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { gate.waiterCount == 1 }
        start.cancel()
        try await start.value // only engine.cancel() can free the prepare
        #expect(rig.session.snapshot.status == .idle && rig.engine.count("start") == 0 && rig.store.saved.isEmpty)
        #expect(rig.engine.calls.contains("cancel"))
    }

    @Test(.timeLimit(.minutes(1)))
    func stopReachesAnEngineThatIgnoresTaskCancellation() async throws {
        let gate = Gate(honoursCancellation: false)
        let rig = Rig(engine: { $0.prepareGate = gate })
        let start = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { gate.waiterCount == 1 }
        await rig.session.stop()
        try await start.value
        #expect(rig.session.snapshot.status == .idle && rig.engine.calls.contains("cancel") && !rig.session.isBusy)
    }

    @Test(.timeLimit(.minutes(1)))
    func stopWhileTheFirstSaveIsRunningGoesIdleWithoutStartingTheMicrophone() async throws {
        let gate = Gate()
        let rig = Rig(store: { $0.saveGate = gate })
        let start = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil("the first save is waiting") { gate.waiterCount == 1 }
        let stopping = Task { await rig.session.stop() }
        await rig.waitUntil("the stop reached the engine") { rig.engine.calls.contains("cancel") }
        gate.open()
        await stopping.value
        try await start.value
        #expect(rig.session.snapshot.status == .idle && rig.session.snapshot.session == nil)
        #expect(rig.engine.count("start") == 0 && rig.engine.count("stop") == 0)
        #expect(rig.store.saved.isEmpty) // the empty session file is gone
        #expect(rig.session.snapshot.error == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancellingTheCallerWhileTheFirstSaveIsRunningDoesNotLetRecordingBegin() async throws {
        let gate = Gate()
        let rig = Rig(store: { $0.saveGate = gate })
        let start = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { gate.waiterCount == 1 }
        start.cancel()
        await rig.waitUntil { rig.engine.calls.contains("cancel") }
        gate.open()
        try await start.value
        #expect(rig.session.snapshot.status == .idle && rig.engine.count("start") == 0 && rig.store.saved.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func stopWhileTheEngineIsStartingCancelsItAndDeletesTheEmptySession() async throws {
        let gate = Gate(honoursCancellation: false, abortedByCancel: false) // an engine.start that does finish
        let rig = Rig(engine: { $0.startGate = gate })
        let start = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil("the engine is starting") { gate.waiterCount == 1 }
        #expect(rig.store.stored(Rig.sessionID) != nil)
        let stopping = Task { await rig.session.stop() }
        await rig.waitUntil { rig.engine.calls.contains("cancel") }
        gate.open() // start returns after the stop was asked for
        await stopping.value
        try await start.value
        #expect(rig.session.snapshot.status == .idle && rig.session.snapshot.session == nil)
        #expect(rig.engine.count("cancel") >= 2 && rig.engine.count("stop") == 0) // cancelled again once it had started
        #expect(rig.store.saved.isEmpty)
        try await rig.startRecording() // usable again
    }

    // MARK: Saves land in order

    @Test(.timeLimit(.minutes(1)))
    func theClosingSaveCannotBeOvertakenByAFinalResultsSave() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.store.parkSaves = true
        rig.emit("你好。", 0, 900, final: true)
        await rig.waitUntil("the final result's save is waiting") { rig.store.parkedCount == 1 }
        let stopping = Task { await rig.session.stop() }
        await rig.waitFor(.stopping)
        await rig.waitUntil { rig.clock.sleeperCount == 1 }
        rig.clock.advance(by: .seconds(15)) // the failure's closing save is now asked for
        await rig.waitUntil("the engine was cancelled") { rig.engine.calls.contains("cancel") }
        await yield()
        // Finish the newest save first, which is the order a scheduler is free to pick.
        while rig.session.isBusy {
            rig.store.releaseNewestParked()
            try await Task.sleep(for: .milliseconds(1))
        }
        while rig.store.releaseNewestParked() {}
        await stopping.value
        await rig.waitUntil("all three saves ran") { rig.store.saves.count == 3 }
        let onDisk = try #require(rig.store.stored(Rig.sessionID))
        #expect(onDisk.endedAt == Rig.endedAt && onDisk.interrupted && onDisk.plainText == "你好。")
        #expect(rig.store.saves.map(\.endedAt) == [nil, nil, Rig.endedAt]) // start, final result, close
    }

    // MARK: An old session stays out of the new one

    @Test(.timeLimit(.minutes(1)))
    func aLateResultFromAFailedSessionNeverReachesTheNextOne() async throws {
        let rig = Rig(engine: { $0.cancelFinishesStream = false }) // slow to honour cancel
        try await rig.startRecording()
        rig.engine.emit(.failed(.audioGap))
        await rig.waitFor(.failed)
        try await rig.startRecording()
        #expect(rig.engine.streamCount == 2)
        rig.engine.emit(.result(SpeechResult(text: "旧的", startMs: 0, endMs: 900, isFinal: true)!), stream: 0)
        rig.engine.emit(.interruptionBegan, stream: 0)
        rig.engine.emit(.result(SpeechResult(text: "新的", startMs: 1000, endMs: 1900, isFinal: true)!), stream: 1)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        #expect(rig.texts == ["新的"])
        #expect(rig.session.snapshot.status == .recording && rig.session.snapshot.session?.interrupted == false)
    }

    @Test(.timeLimit(.minutes(1)))
    func aPauseThatReturnsAfterTheSessionFailedDoesNotPauseTheNextOne() async throws {
        let stuck = Gate(honoursCancellation: false, abortedByCancel: false)
        let rig = Rig(engine: { $0.pauseGate = stuck })
        try await rig.startRecording()
        let pausing = Task { await rig.session.pause() }
        await rig.waitUntil { stuck.waiterCount == 1 }
        rig.engine.emit(.failed(.audioGap))
        await rig.waitFor(.failed)
        let again = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { rig.clock.sleeperCount >= 1 }
        stuck.open() // the old pause finally returns; only then does the new session begin
        await pausing.value
        try await again.value
        #expect(rig.session.snapshot.status == .recording) // not "paused" by the old call
        await rig.session.pause() // and the new session can pause: nothing is stuck from the old one
        #expect(rig.session.snapshot.status == .paused)
        #expect(!rig.engine.overlapped)
    }

    // MARK: Storage failure, told accurately

    @Test func aWriteThatFailedOnceButWasSavedAtTheEndSaysSo() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("第一句。", 0, 900, final: true)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        rig.store.failNextSaves(1)
        rig.emit("第二句。", 1000, 1900, final: true)
        await rig.waitFor(.failed)
        let error = try #require(rig.session.snapshot.error)
        #expect(error.kind == .storage("The disk is full.") && error.saveFailure == nil)
        #expect(error.message == "Transcript saving failed: The disk is full. The transcript was saved when the recording stopped.")
        #expect(rig.store.stored(Rig.sessionID)?.plainText == "第一句。\n第二句。")
    }

    @Test func aWriteThatKeepsFailingIsReportedAsNotSaved() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.store.failSaves = true
        rig.emit("第一句。", 0, 900, final: true)
        await rig.waitFor(.failed)
        let error = try #require(rig.session.snapshot.error)
        #expect(error.saveFailure == "The disk is full." && error.message == "Transcript saving failed: The disk is full.")
        #expect(rig.store.stored(Rig.sessionID)?.segments.isEmpty == true)
    }
}
