import Foundation
import Testing
@testable import ListenKit

@MainActor
@Suite struct ListenSessionTests {
    @Test func startPreparesSavesAnUnfinishedSessionThenStartsTheEngine() async throws {
        let rig = Rig()
        try await rig.startRecording()
        #expect(rig.engine.calls == ["prepare", "start"])
        let snapshot = rig.session.snapshot
        #expect(snapshot.session?.id == Rig.sessionID && snapshot.session?.title == "Lecture")
        #expect(snapshot.session?.startedAt == Rig.startedAt && snapshot.session?.endedAt == nil)
        #expect(snapshot.error == nil && snapshot.progress == nil)
        let onDisk = try #require(rig.store.stored(Rig.sessionID))
        #expect(onDisk.endedAt == nil && onDisk.segments.isEmpty)
        #expect(rig.session.isBusy)
    }

    @Test(arguments: [(0.25, 0.25), (3.0, 1.0), (-2.0, 0.0)])
    func downloadProgressIsPublishedWhilePreparingAndClamped(reported: Double, shown: Double) async throws {
        let gate = Gate()
        let rig = Rig(engine: { $0.prepareProgress = [reported]; $0.prepareGate = gate })
        let start = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { gate.waiterCount == 1 }
        await rig.wait("for progress \(shown)") { $0.status == .preparing && $0.progress == shown }
        gate.open()
        try await start.value
        #expect(rig.session.snapshot.status == .recording && rig.session.snapshot.progress == nil)
    }

    @Test func aProgressValueThatIsNotANumberIsIgnored() async throws {
        let gate = Gate()
        let rig = Rig(engine: { $0.prepareProgress = [.nan]; $0.prepareGate = gate })
        let start = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { gate.waiterCount == 1 }
        for _ in 0..<20 { await Task.yield() }
        #expect(rig.session.snapshot.progress == nil)
        gate.open()
        try await start.value
    }

    @Test(arguments: [
        SpeechEngineError.permissionDenied, .deviceUnsupported, .localeUnsupported(.defaultMandarin), .modelNeedsDownload,
    ]) func aReadinessFailureIsFailedWithItsKindAndLeavesNoSession(failure: SpeechEngineError) async throws {
        let rig = Rig(engine: { $0.prepareError = failure })
        try await rig.session.start(locale: .defaultMandarin)
        let snapshot = rig.session.snapshot
        #expect(snapshot.status == .failed && snapshot.error?.kind == .engine(failure))
        #expect(snapshot.error?.message == failure.errorDescription)
        #expect(snapshot.session == nil && rig.store.saved.isEmpty)
        #expect(rig.engine.count("start") == 0)
        #expect(!rig.session.isBusy)
    }

    @Test func permissionDeniedExplainsWhereToFixItAndAFreshStartCanTryAgain() async throws {
        let rig = Rig(engine: { $0.prepareError = SpeechEngineError.permissionDenied })
        try await rig.session.start(locale: .defaultMandarin)
        #expect(rig.session.snapshot.error?.message.contains("iOS Settings") == true)
        rig.engine.prepareError = nil
        try await rig.startRecording()
        #expect(rig.session.snapshot.error == nil && rig.engine.count("prepare") == 2)
    }

    @Test func anEngineThatFailsToStartLeavesNoSessionAndNoEmptyFile() async throws {
        let rig = Rig(engine: { $0.startError = SpeechEngineError.audioUnavailable("No microphone.") })
        try await rig.session.start(locale: .defaultMandarin)
        let snapshot = rig.session.snapshot
        #expect(snapshot.status == .failed && snapshot.error?.message == "No microphone.")
        #expect(snapshot.session == nil && rig.store.saved.isEmpty)
        #expect(rig.engine.calls.contains("cancel"))
        #expect(try await rig.session.savedSessions().isEmpty)
    }

    @Test func aThrownErrorThatIsNotAnEngineErrorIsKeptAsItsMessage() async throws {
        struct Odd: LocalizedError { var errorDescription: String? { "Something odd." } }
        let rig = Rig(engine: { $0.prepareError = Odd() })
        try await rig.session.start(locale: .defaultMandarin)
        #expect(rig.session.snapshot.error?.kind == .engine(.failed("Something odd.")))
    }

    @Test func prepareAloneReturnsToIdleOrFails() async throws {
        let rig = Rig()
        try await rig.session.prepare(locale: .defaultMandarin)
        #expect(rig.session.snapshot.status == .idle && rig.engine.calls == ["prepare"] && rig.store.saved.isEmpty)
        rig.engine.prepareError = SpeechEngineError.modelNeedsDownload
        try await rig.session.prepare(locale: .defaultMandarin)
        #expect(rig.session.snapshot.status == .failed && rig.session.snapshot.error?.kind == .engine(.modelNeedsDownload))
    }

    @Test func aSecondStartWhileRecordingIsRefusedAndTheEngineStartsOnce() async throws {
        let rig = Rig()
        try await rig.startRecording()
        await #expect(throws: ListenSessionError.alreadyActive) { try await rig.session.start(locale: .defaultMandarin) }
        await #expect(throws: ListenSessionError.alreadyActive) { try await rig.session.prepare(locale: .defaultMandarin) }
        #expect(rig.engine.count("start") == 1 && rig.engine.count("prepare") == 1)
        #expect(rig.session.snapshot.status == .recording)
    }

    @Test func twoStartsInTheSameTurnLetOnlyOneThrough() async throws {
        let rig = Rig()
        async let first: Void = rig.session.start(locale: .defaultMandarin)
        async let second: Void = rig.session.start(locale: .defaultMandarin)
        var refused = 0
        do { try await first } catch ListenSessionError.alreadyActive { refused += 1 }
        do { try await second } catch ListenSessionError.alreadyActive { refused += 1 }
        #expect(refused == 1)
        #expect(rig.engine.count("start") == 1 && rig.engine.count("prepare") == 1)
        #expect(rig.session.snapshot.status == .recording)
    }

    @Test func aSecondStartWhilePreparingOrStoppingIsRefused() async throws {
        let gate = Gate()
        let rig = Rig(engine: { $0.prepareGate = gate })
        let first = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { gate.waiterCount == 1 }
        await #expect(throws: ListenSessionError.alreadyActive) { try await rig.session.start(locale: .defaultMandarin) }
        gate.open()
        try await first.value
        await rig.speak()

        let hold = Gate()
        rig.engine.stopGate = hold
        let stopping = Task { await rig.session.stop() }
        await rig.waitFor(.stopping)
        await #expect(throws: ListenSessionError.alreadyActive) { try await rig.session.start(locale: .defaultMandarin) }
        hold.open()
        await stopping.value
        #expect(rig.session.snapshot.status == .completed)
    }

    @Test func aFinishedOrFailedSessionAllowsANewOne() async throws {
        let rig = Rig()
        try await rig.startRecordingWithSpeech()
        await rig.session.stop()
        #expect(rig.session.snapshot.status == .completed && !rig.session.isBusy)
        try await rig.startRecording()
        #expect(rig.session.snapshot.session?.segments.isEmpty == true && rig.session.snapshot.error == nil)
    }

    @Test func pauseAndResumeMoveTheStatusAndOnlyFromTheRightState() async throws {
        let rig = Rig()
        await rig.session.pause()
        await rig.session.resume()
        #expect(rig.engine.calls.isEmpty && rig.session.snapshot.status == .idle)
        try await rig.startRecording()
        await rig.session.resume()
        await rig.session.pause()
        #expect(rig.session.snapshot.status == .paused)
        await rig.session.pause()
        await rig.session.resume()
        #expect(rig.session.snapshot.status == .recording)
        #expect(rig.engine.calls == ["prepare", "start", "pause", "resume"])
    }

    @Test func aRefusedPauseKeepsRecordingAndTellsTheUser() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.engine.pauseError = SpeechEngineError.audioUnavailable("The audio session could not be stopped.")
        await rig.session.pause()
        #expect(rig.session.snapshot.status == .recording)
        #expect(rig.session.snapshot.error?.message == "The audio session could not be stopped.")
        rig.engine.pauseError = nil
        await rig.session.pause()
        #expect(rig.session.snapshot.status == .paused && rig.session.snapshot.error == nil)
    }

    @Test func aRefusedResumeStaysPaused() async throws {
        let rig = Rig()
        try await rig.startRecording()
        await rig.session.pause()
        rig.engine.resumeError = SpeechEngineError.audioUnavailable("Another app has the microphone.")
        await rig.session.resume()
        #expect(rig.session.snapshot.status == .paused && rig.session.snapshot.error != nil)
    }

    @Test func resultsStillArriveWhilePaused() async throws {
        let rig = Rig()
        try await rig.startRecording()
        await rig.session.pause()
        rig.emit("你好", 0, 900, final: true)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        #expect(rig.session.snapshot.status == .paused)
    }

    @Test func aRevisionReplacesTheProvisionalTextAndNeverDuplicates() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("你", 0, 400, final: false)
        await rig.wait { $0.session?.segments.map(\.text) == ["你"] }
        rig.emit("你好", 0, 900, final: false)
        await rig.wait { $0.session?.segments.map(\.text) == ["你好"] }
        rig.emit("你好。", 0, 1200, final: true)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        #expect(rig.texts == ["你好。"])
        #expect(rig.session.snapshot.session?.segments.first?.id == "\(Rig.sessionID.uuidString):0")
        rig.emit("你好。", 0, 1200, final: true)
        rig.emit("你好！", 0, 1200, final: false)
        rig.emit("再见", 1300, 2000, final: true)
        await rig.wait { $0.session?.finalSegments.count == 2 }
        #expect(rig.texts == ["你好。", "再见"])
        #expect(rig.store.saves.count == 3)
    }

    @Test func aLaterResultReplacesEveryProvisionalSegmentItOverlaps() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("今天", 0, 1000, final: false)
        rig.emit("天气", 1000, 2000, final: false)
        rig.emit("我们", 2500, 3000, final: false)
        await rig.wait { $0.session?.segments.count == 3 }
        rig.emit("今天天气很好。", 0, 2200, final: true)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        #expect(rig.texts == ["今天天气很好。", "我们"])
        let segments = try #require(rig.session.snapshot.session?.segments)
        #expect(segments.map(\.isFinal) == [true, false])
    }

    @Test func anEmptyFinalResultClearsTheProvisionalTextItReplaces() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("嗯", 0, 500, final: false)
        await rig.wait { $0.session?.segments.count == 1 }
        rig.emit("   \n", 0, 500, final: true)
        await rig.wait { $0.session?.segments.isEmpty == true }
        #expect(rig.texts.isEmpty)
    }

    @Test func aFinalResultIsOnDiskBeforeAnyoneIsToldAboutIt() async throws {
        let gate = Gate()
        let rig = Rig()
        try await rig.startRecording()
        rig.store.saveGate = gate
        let published = rig.session.updates(bufferingPolicy: .unbounded)
        rig.emit("你好。", 0, 900, final: true)
        await rig.waitUntil("the write is pending") { gate.waiterCount == 1 }
        #expect(rig.session.snapshot.session?.segments.isEmpty == true)
        await rig.session.pause()
        #expect(rig.session.snapshot.session?.segments.isEmpty == true)
        #expect(rig.store.stored(Rig.sessionID)?.segments.isEmpty == true)
        gate.open()
        await rig.wait { $0.session?.finalSegments.count == 1 }
        #expect(rig.store.stored(Rig.sessionID)?.plainText == "你好。")
        rig.session.snapshot.session.map { #expect($0.plainText == "你好。") }
        var snapshots: [ListenSnapshot] = []
        for await snapshot in published {
            snapshots.append(snapshot)
            if snapshot.session?.finalSegments.count == 1 { break }
        }
        #expect(snapshots.dropLast().allSatisfy { $0.session?.finalSegments.isEmpty != false })
    }

    @Test func provisionalTextIsPublishedAtOnceAndNeverSaved() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("你好", 0, 900, final: false)
        await rig.wait { $0.session?.segments.count == 1 }
        #expect(rig.store.saves.count == 1)
        #expect(rig.store.stored(Rig.sessionID)?.segments.isEmpty == true)
        await rig.session.stop()
        #expect(rig.store.stored(Rig.sessionID) == nil, "provisional-only text counts as nothing transcribed")
        #expect(rig.session.snapshot.status == .idle && rig.session.snapshot.session == nil)
    }

    @Test func stoppingWithNothingTranscribedDiscardsTheSessionAndSaysSo() async throws {
        let rig = Rig()
        try await rig.startRecording()
        #expect(rig.store.stored(Rig.sessionID) != nil)
        await rig.session.stop()
        let snapshot = rig.session.snapshot
        #expect(snapshot.status == .idle && snapshot.session == nil && !rig.session.isBusy)
        #expect(snapshot.error?.kind == .nothingTranscribed)
        #expect(snapshot.error?.message == "Nothing was transcribed, so no transcript was saved.")
        #expect(rig.store.stored(Rig.sessionID) == nil)
        #expect(try await rig.session.savedSessions().isEmpty)
        try await rig.startRecording()
        #expect(rig.session.snapshot.error == nil)
    }

    @Test func anInterruptionWithNothingTranscribedDiscardsTheSession() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.engine.emit(.interruptionBegan)
        await rig.waitFor(.idle)
        #expect(rig.store.stored(Rig.sessionID) == nil && rig.session.snapshot.error?.kind == .nothingTranscribed)
    }

    @Test func aFailureWithNothingTranscribedDiscardsTheSessionButKeepsTheError() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.engine.emit(.failed(.audioGap))
        await rig.waitFor(.failed)
        let snapshot = rig.session.snapshot
        #expect(rig.store.stored(Rig.sessionID) == nil && snapshot.session == nil)
        #expect(snapshot.error?.kind == .engine(.audioGap) && snapshot.error?.saveFailure == nil)
    }

    @Test func stopFinalizesTheRestOfTheResultsSavesAndCompletes() async throws {
        let rig = Rig(engine: {
            $0.eventsOnStop = [.result(SpeechResult(text: "最后一句。", startMs: 2000, endMs: 3000, isFinal: true)!)]
        })
        try await rig.startRecording()
        rig.emit("第一句。", 0, 1500, final: true)
        rig.emit("还没说完", 1500, 1900, final: false)
        await rig.wait { $0.session?.segments.count == 2 }
        await rig.session.stop()
        let snapshot = rig.session.snapshot
        #expect(snapshot.status == .completed && snapshot.error == nil)
        #expect(snapshot.session?.plainText == "第一句。\n最后一句。")
        #expect(snapshot.session?.segments.allSatisfy(\.isFinal) == true)
        #expect(snapshot.session?.endedAt == Rig.endedAt && snapshot.session?.interrupted == false)
        #expect(rig.store.stored(Rig.sessionID) == snapshot.session)
        #expect(rig.engine.calls == ["prepare", "start", "stop"])
        #expect(!rig.session.isBusy)
    }

    @Test func stopWhilePausedFinalizesToo() async throws {
        let rig = Rig()
        try await rig.startRecordingWithSpeech()
        await rig.session.pause()
        await rig.session.stop()
        #expect(rig.session.snapshot.status == .completed && rig.engine.count("stop") == 1)
    }

    @Test func stopWhenNothingIsRecordingDoesNothing() async throws {
        let rig = Rig()
        await rig.session.stop()
        #expect(rig.session.snapshot.status == .idle && rig.engine.calls.isEmpty)
        try await rig.startRecordingWithSpeech()
        await rig.session.stop()
        await rig.session.stop()
        #expect(rig.session.snapshot.status == .completed && rig.engine.count("stop") == 1)
    }

    @Test func stopIsLimitedToFifteenSecondsAndKeepsWhatWasSaved() async throws {
        let hold = Gate()
        let rig = Rig(engine: { $0.stopGate = hold })
        try await rig.startRecording()
        rig.emit("已经保存。", 0, 1000, final: true)
        rig.emit("没保存", 1000, 1500, final: false)
        await rig.wait { $0.session?.segments.count == 2 }
        let stopping = Task { await rig.session.stop() }
        await rig.waitFor(.stopping)
        await rig.waitUntil("the timer is running") { rig.clock.sleeperCount == 1 }

        rig.clock.advance(by: .seconds(14))
        for _ in 0..<20 { await Task.yield() }
        #expect(rig.session.snapshot.status == .stopping)

        rig.clock.advance(by: .seconds(1))
        await stopping.value
        let snapshot = rig.session.snapshot
        #expect(snapshot.status == .failed && snapshot.error?.kind == .finalizeTimedOut)
        #expect(snapshot.error?.message == "Transcription finalization timed out. Previously finalized text has been saved.")
        #expect(snapshot.session?.plainText == "已经保存。" && snapshot.session?.segments.count == 1)
        let onDisk = try #require(rig.store.stored(Rig.sessionID))
        #expect(onDisk.plainText == "已经保存。" && onDisk.interrupted && onDisk.endedAt == Rig.endedAt)
        #expect(rig.engine.calls.contains("cancel"))
        #expect(!rig.session.isBusy)
    }

    @Test func aStopThatFinishesInTimeCancelsItsTimer() async throws {
        let rig = Rig()
        try await rig.startRecordingWithSpeech()
        await rig.session.stop()
        await rig.waitUntil("the timer is gone") { rig.clock.sleeperCount == 0 }
        rig.clock.advance(by: .seconds(60))
        #expect(rig.session.snapshot.status == .completed)
    }

    @Test func anEngineThatFailsToFinalizeFailsTheSessionAndKeepsFinalText() async throws {
        let rig = Rig(engine: { $0.stopError = SpeechEngineError.failed("The analyzer stopped.") })
        try await rig.startRecording()
        rig.emit("你好。", 0, 900, final: true)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        await rig.session.stop()
        let snapshot = rig.session.snapshot
        #expect(snapshot.status == .failed && snapshot.error?.message == "The analyzer stopped.")
        #expect(snapshot.session?.plainText == "你好。" && snapshot.session?.interrupted == true)
        #expect(rig.store.stored(Rig.sessionID)?.plainText == "你好。")
    }

    @Test func cancellingTheCallerOfStopDoesNotFailTheSession() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("你好。", 0, 900, final: true)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        let stopping = Task { await rig.session.stop() }
        stopping.cancel()
        await stopping.value
        #expect(rig.session.snapshot.status == .completed && rig.session.snapshot.error == nil)
        #expect(rig.store.stored(Rig.sessionID)?.endedAt == Rig.endedAt)
    }

    @Test func aFailureMidRecordingKeepsTheFinalTextAndMarksTheSessionInterrupted() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("第一句。", 0, 1500, final: true)
        rig.emit("说到一半", 1500, 2000, final: false)
        await rig.wait { $0.session?.segments.count == 2 }
        rig.engine.emit(.failed(.audioGap))
        await rig.waitFor(.failed)
        let snapshot = rig.session.snapshot
        #expect(snapshot.error?.kind == .engine(.audioGap))
        #expect(snapshot.session?.plainText == "第一句。" && snapshot.session?.segments.count == 1)
        #expect(snapshot.session?.interrupted == true && snapshot.session?.endedAt == Rig.endedAt)
        #expect(rig.store.stored(Rig.sessionID) == snapshot.session)
        #expect(rig.engine.calls.contains("cancel") && !rig.engine.calls.contains("stop"))
        #expect(!rig.session.isBusy)
    }

    @Test func aFailureWhilePausedOrStoppingIsHandledToo() async throws {
        let paused = Rig()
        try await paused.startRecording()
        await paused.session.pause()
        paused.engine.emit(.failed(.invalidTimestamp))
        await paused.waitFor(.failed)
        #expect(paused.session.snapshot.error?.kind == .engine(.invalidTimestamp))

        let hold = Gate()
        let stopping = Rig(engine: { $0.stopGate = hold })
        try await stopping.startRecording()
        let stop = Task { await stopping.session.stop() }
        await stopping.waitFor(.stopping)
        stopping.engine.emit(.failed(.audioGap))
        await stop.value
        #expect(stopping.session.snapshot.status == .failed && stopping.session.snapshot.error?.kind == .engine(.audioGap))
    }

    @Test func aFailureThatCannotBeSavedSaysSoAndOnlyTheFirstCauseIsReported() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("你好。", 0, 900, final: true)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        rig.store.failSaves = true
        rig.engine.emit(.failed(.audioGap))
        rig.engine.emit(.failed(.invalidTimestamp))
        await rig.waitFor(.failed)
        let error = try #require(rig.session.snapshot.error)
        #expect(error.kind == .engine(.audioGap) && error.saveFailure == "The disk is full.")
        #expect(error.message.hasSuffix("Transcript saving also failed: The disk is full."))
        #expect(rig.session.snapshot.session?.plainText == "你好。")
    }

    @Test func anEngineStreamThatEndsOnItsOwnIsAFailure() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("你好。", 0, 900, final: true)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        rig.engine.finishStream()
        await rig.waitFor(.failed)
        #expect(rig.session.snapshot.error?.kind == .engine(.endedUnexpectedly))
        #expect(rig.session.snapshot.session?.plainText == "你好。")
    }

    @Test func anInterruptionEndsTheSessionThroughAFinalizingStop() async throws {
        let rig = Rig(engine: {
            $0.eventsOnStop = [.result(SpeechResult(text: "还在处理。", startMs: 1000, endMs: 2000, isFinal: true)!)]
        })
        try await rig.startRecording()
        rig.emit("你好。", 0, 900, final: true)
        rig.emit("没说完", 900, 1000, final: false)
        await rig.wait { $0.session?.segments.count == 2 }
        rig.engine.emit(.interruptionBegan)
        await rig.waitFor(.completed)
        let snapshot = rig.session.snapshot
        #expect(snapshot.session?.plainText == "你好。\n还在处理。" && snapshot.session?.interrupted == true)
        #expect(snapshot.error?.kind == .interrupted)
        #expect(snapshot.error?.message == "Audio was interrupted. Start a new session to resume listening.")
        #expect(snapshot.session?.endedAt == Rig.endedAt)
        #expect(rig.store.stored(Rig.sessionID) == snapshot.session)
        #expect(rig.engine.calls == ["prepare", "start", "stop"])
    }

    @Test func theEndOfAnInterruptionNeverRestartsTheMicrophone() async throws {
        let hold = Gate()
        let rig = Rig(engine: { $0.stopGate = hold })
        try await rig.startRecordingWithSpeech()
        rig.engine.emit(.interruptionBegan)
        await rig.waitFor(.stopping)
        #expect(rig.session.snapshot.session?.interrupted == true)
        rig.engine.emit(.interruptionEnded(shouldResume: true))
        for _ in 0..<20 { await Task.yield() }
        hold.open()
        await rig.waitFor(.completed)
        #expect(rig.engine.count("resume") == 0 && rig.engine.count("start") == 1)
        #expect(rig.session.snapshot.status == .completed)
    }

    @Test func anInterruptionDuringAPauseEndsTheSessionToo() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("你好。", 0, 900, final: true)
        await rig.session.pause()
        rig.engine.emit(.interruptionBegan)
        await rig.waitFor(.completed)
        #expect(rig.session.snapshot.session?.interrupted == true && rig.session.snapshot.session?.plainText == "你好。")
        #expect(rig.engine.calls.suffix(2) == ["pause", "stop"])
    }

    @Test(arguments: [
        SpeechRouteChangeReason.oldDeviceUnavailable, .newDeviceAvailable, .noSuitableRouteForCategory, .routeConfigurationChange,
    ]) func theFourRouteChangesThatMatterEndTheSession(reason: SpeechRouteChangeReason) async throws {
        let rig = Rig()
        try await rig.startRecordingWithSpeech()
        rig.engine.emit(.routeChanged(reason))
        await rig.waitFor(.completed)
        #expect(rig.session.snapshot.session?.interrupted == true && rig.session.snapshot.error?.kind == .interrupted)
    }

    @Test func otherRouteChangesAreIgnored() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.engine.emit(.routeChanged(.other))
        rig.emit("你好。", 0, 900, final: true)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        #expect(rig.session.snapshot.status == .recording && rig.session.snapshot.session?.interrupted == false)
    }

    @Test func aMediaServicesResetEndsTheSession() async throws {
        let rig = Rig()
        try await rig.startRecordingWithSpeech()
        rig.engine.emit(.mediaServicesReset)
        await rig.waitFor(.completed)
        #expect(rig.session.snapshot.session?.interrupted == true)
    }

    @Test func anInterruptionWhileAlreadyStoppingChangesNothing() async throws {
        let rig = Rig(engine: { $0.eventsOnStop = [.interruptionBegan, .routeChanged(.oldDeviceUnavailable)] })
        try await rig.startRecordingWithSpeech()
        await rig.session.stop()
        #expect(rig.session.snapshot.status == .completed && rig.session.snapshot.session?.interrupted == false)
        #expect(rig.session.snapshot.error == nil)
    }

    @Test func aFinalResultThatCannotBeSavedFailsTheSessionButTheTextStaysVisible() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("第一句。", 0, 900, final: true)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        rig.store.failSaves = true
        rig.emit("第二句。", 1000, 1900, final: true)
        await rig.waitFor(.failed)
        let snapshot = rig.session.snapshot
        #expect(snapshot.error?.kind == .storage("The disk is full."))
        #expect(snapshot.error?.message == "Transcript saving failed: The disk is full.")
        #expect(snapshot.session?.plainText == "第一句。\n第二句。")
        #expect(snapshot.session?.interrupted == true)
        #expect(rig.store.stored(Rig.sessionID)?.plainText == "第一句。")
        #expect(rig.engine.calls.contains("cancel"))
    }

    @Test func aSessionThatCannotBeCreatedOnDiskNeverStartsTheMicrophoneAndLeavesNothing() async throws {
        let rig = Rig(store: { $0.failNextSaves(1) })
        try await rig.session.start(locale: .defaultMandarin)
        let snapshot = rig.session.snapshot
        #expect(snapshot.status == .failed && snapshot.error?.kind == .sessionFileUnavailable("The disk is full."))
        #expect(snapshot.error?.message == "Could not start a new transcript: The disk is full.")
        #expect(snapshot.session == nil && rig.store.saved.isEmpty && rig.engine.count("start") == 0)
        try await rig.startRecording()
    }

    @Test(.timeLimit(.minutes(1)))
    func stopWhileTheFirstSaveFailsIsStillAnUndoneStartNotAFailure() async throws {
        let gate = Gate()
        let rig = Rig(store: { $0.saveGate = gate; $0.failNextSaves(1) })
        let start = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { gate.waiterCount == 1 }
        let stopping = Task { await rig.session.stop() }
        await rig.waitUntil { rig.engine.calls.contains("cancel") }
        gate.open()
        await stopping.value
        try await start.value
        #expect(rig.session.snapshot.status == .idle && rig.session.snapshot.error == nil && rig.session.snapshot.session == nil)
        #expect(rig.store.saved.isEmpty && rig.engine.count("start") == 0)
    }

    @Test func aSaveThatFailsAtStopFailsTheSessionInsteadOfCompleting() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.emit("你好。", 0, 900, final: true)
        await rig.wait { $0.session?.finalSegments.count == 1 }
        rig.store.failSaves = true
        await rig.session.stop()
        #expect(rig.session.snapshot.status == .failed && rig.session.snapshot.error?.kind == .storage("The disk is full."))
        #expect(rig.session.snapshot.session?.plainText == "你好。")
    }

    @Test func theActiveSessionCannotBeDeletedButOthersCan() async throws {
        let rig = Rig()
        let other = makeSession("Old", startedAt: Rig.startedAt.addingTimeInterval(-86_400), endedAt: Rig.startedAt)
        rig.store.put(other)
        try await rig.startRecording()
        await #expect(throws: ListenSessionError.cannotDeleteActiveSession) { try await rig.session.deleteSession(Rig.sessionID) }
        #expect(rig.store.stored(Rig.sessionID) != nil && rig.session.snapshot.status == .recording)
        try await rig.session.deleteSession(other.id)
        #expect(rig.store.stored(other.id) == nil)
        await rig.session.pause()
        await #expect(throws: ListenSessionError.cannotDeleteActiveSession) { try await rig.session.deleteSession(Rig.sessionID) }
    }

    @Test func theActiveSessionCannotBeDeletedWhileStoppingEitherAndCanOnceFinished() async throws {
        let hold = Gate()
        let rig = Rig(engine: { $0.stopGate = hold })
        try await rig.startRecording()
        let stopping = Task { await rig.session.stop() }
        await rig.waitFor(.stopping)
        await #expect(throws: ListenSessionError.cannotDeleteActiveSession) { try await rig.session.deleteSession(Rig.sessionID) }
        hold.open()
        await stopping.value
        try await rig.session.deleteSession(Rig.sessionID)
        #expect(rig.store.stored(Rig.sessionID) == nil)
        #expect(rig.session.snapshot.session == nil && rig.session.snapshot.status == .idle)
    }

    @Test func aFailedSessionCanBeDeleted() async throws {
        let rig = Rig()
        try await rig.startRecording()
        rig.engine.emit(.failed(.audioGap))
        await rig.waitFor(.failed)
        try await rig.session.deleteSession(Rig.sessionID)
        #expect(rig.store.stored(Rig.sessionID) == nil && rig.session.snapshot.session == nil)
    }

    @Test func savedSessionsLeaveOutTheOneBeingRecorded() async throws {
        let rig = Rig()
        let old = makeSession("Old", startedAt: Rig.startedAt.addingTimeInterval(-86_400), endedAt: Rig.startedAt)
        rig.store.put(old)
        #expect(try await rig.session.savedSessions().map(\.id) == [old.id])
        try await rig.startRecordingWithSpeech()
        #expect(try await rig.session.savedSessions().map(\.id) == [old.id])
        await rig.session.stop()
        #expect(try await rig.session.savedSessions().count == 2)
        #expect(try await rig.session.savedSession(old.id) == old)
    }

    @Test func cancellingTheCallerWhilePreparingReturnsToIdleWithNothingSaved() async throws {
        let gate = Gate()
        let rig = Rig(engine: { $0.prepareGate = gate })
        let start = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { gate.waiterCount == 1 }
        start.cancel()
        try await start.value
        #expect(rig.session.snapshot.status == .idle && rig.session.snapshot.error == nil && rig.session.snapshot.progress == nil)
        #expect(rig.store.saved.isEmpty && rig.engine.count("start") == 0 && rig.engine.calls.contains("cancel"))
        #expect(!rig.session.isBusy)
        gate.open()
        try await rig.startRecording()
    }

    @Test func stopWhilePreparingCancelsThePreparation() async throws {
        let gate = Gate()
        let rig = Rig(engine: { $0.prepareGate = gate })
        let start = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitUntil { gate.waiterCount == 1 }
        await rig.session.stop()
        try await start.value
        #expect(rig.session.snapshot.status == .idle && rig.store.saved.isEmpty && rig.engine.count("stop") == 0)
    }

    @Test func cancellingTheCallerOfStartAfterRecordingBeganDoesNotStopIt() async throws {
        let rig = Rig()
        let start = Task { try await rig.session.start(locale: .defaultMandarin) }
        await rig.waitFor(.recording)
        start.cancel()
        try await start.value
        #expect(rig.session.snapshot.status == .recording)
        await rig.speak()
        await rig.session.stop()
        #expect(rig.session.snapshot.status == .completed)
    }

    @Test func updatesStartWithTheCurrentSnapshotAndNumberEveryPublish() async throws {
        let rig = Rig()
        let updates = rig.session.updates(bufferingPolicy: .unbounded)
        try await rig.startRecordingWithSpeech()
        await rig.session.stop()
        var seen: [ListenSnapshot] = []
        for await snapshot in updates { seen.append(snapshot); if snapshot.status == .completed { break } }
        #expect(seen.first?.status == .idle && seen.first?.sequence == 0)
        #expect(zip(seen, seen.dropFirst()).allSatisfy { $0.sequence < $1.sequence })
        #expect(seen.map(\.status).contains(.preparing) && seen.map(\.status).contains(.stopping))
    }

    @Test func capabilitiesComeFromTheEngine() async throws {
        let rig = Rig()
        let capabilities = await rig.engine.capabilities()
        #expect(capabilities.supported && capabilities.locales.map(\.locale) == [.defaultMandarin])
    }
}
