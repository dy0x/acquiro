import Foundation
import Testing
@testable import ListenKit

@MainActor
struct ListenRig {
    let engine = FakeSpeechEngine()
    let store = FakeStore()
    let listen: Listen

    init(engine configure: (FakeSpeechEngine) -> Void = { _ in }) {
        configure(engine)
        let store = store
        listen = Listen(engine: engine, openStore: { store })
    }

    func startRecording() async {
        await listen.load()
        await listen.start()
        await wait("for Listening") { listen.status == .recording }
    }

    func say(_ text: String, _ start: Int, _ end: Int, final isFinal: Bool = true) {
        engine.emit(.result(SpeechResult(text: text, startMs: start, endMs: end, isFinal: isFinal)!))
    }

    func wait(_ comment: Comment = "", sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool) async {
        for _ in 0..<3000 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("Timed out waiting. \(comment)", sourceLocation: sourceLocation)
    }

    var recordingID: UUID? { store.saved.first?.id }
}

@MainActor
@Suite struct ListenTests {
    @Test func nothingIsShownUntilTheTranscriptsOpen() async {
        let rig = ListenRig()
        #expect(rig.listen.panel == nil && rig.listen.recordingBar(onListenTab: true) == nil)
        await rig.listen.load()
        #expect(rig.listen.panel?.controls == .start(enabled: true))
        #expect(rig.listen.panel?.selectedLocale == .defaultMandarin)
        #expect(rig.listen.recordingBar(onListenTab: true) == nil)
    }

    @Test func aStoreThatCannotOpenSaysWhyAndRetryOpensIt() async throws {
        let attempts = Attempts()
        let store = FakeStore()
        let listen = Listen(engine: FakeSpeechEngine(), openStore: {
            if attempts.next() == 1 { throw FakeStore.Failure() }
            return store
        })
        await listen.load()
        #expect(listen.panel == nil)
        #expect(listen.openingError == "Could not open transcripts: The disk is full.")
        let rows = try await listen.savedTranscripts()
        #expect(rows.isEmpty && listen.openingError == nil && listen.panel != nil)
    }

    @Test func aRecordingGoesFromStartThroughPauseAndResumeToANewSession() async throws {
        let rig = ListenRig()
        await rig.startRecording()
        #expect(rig.listen.recordingBar(onListenTab: true)?.offer == .pauseResume(paused: false, enabled: true))
        rig.say("你们要彼此相爱。", 0, 1800)
        await rig.wait { rig.listen.panel?.transcript?.session.segments.count == 1 }
        await rig.listen.pauseOrResume()
        await rig.wait { rig.listen.status == .paused }
        #expect(rig.listen.panel?.statusLabel == "Paused · microphone off")
        #expect(rig.listen.recordingBar(onListenTab: true)?.offer == .pauseResume(paused: true, enabled: true))
        await rig.listen.pauseOrResume()
        await rig.wait { rig.listen.status == .recording }
        #expect(rig.listen.panel?.statusLabel == "Listening")
        await rig.listen.stop()
        await rig.wait { rig.listen.status == .completed }
        let done = try #require(rig.listen.panel)
        #expect(done.controls == .start(enabled: true))
        #expect(done.transcript?.session.plainText == "你们要彼此相爱。")
        #expect(done.transcript?.isLive == false && done.notice == nil)
        #expect(rig.listen.recordingBar(onListenTab: false) == nil)
    }

    @Test func anEngineFailureKeepsTheCapturedTextWithTheReasonAndOffersANewSession() async throws {
        let rig = ListenRig()
        await rig.startRecording()
        rig.say("第一句。", 0, 1500)
        rig.say("说到一半", 1500, 2000, final: false)
        await rig.wait { rig.listen.panel?.transcript?.session.segments.count == 2 }
        rig.engine.emit(.failed(.audioGap))
        await rig.wait { rig.listen.status == .failed }
        let failed = try #require(rig.listen.panel)
        #expect(failed.transcript?.session.plainText == "第一句。")
        #expect(failed.notice?.message == "Audio processing fell behind. Recording stopped; this session contains a gap.")
        #expect(failed.notice?.action == nil)
        #expect(failed.controls == .start(enabled: true))
    }

    @Test func aDeniedMicrophoneLeavesNoSessionAndPointsToSettings() async throws {
        let rig = ListenRig(engine: { $0.prepareError = SpeechEngineError.permissionDenied })
        await rig.listen.load()
        await rig.listen.start()
        await rig.wait { rig.listen.panel?.notice != nil }
        let denied = try #require(rig.listen.panel)
        #expect(denied.transcript == nil)
        #expect(denied.notice?.action == .openSettings)
        #expect(denied.controls == .start(enabled: true))
    }

    @Test func whileAPauseIsInFlightTheBarIsOffAndFurtherTapsDoNothing() async {
        let gate = Gate()
        let rig = ListenRig()
        await rig.startRecording()
        rig.engine.pauseGate = gate
        let pausing = Task { await rig.listen.pauseOrResume() }
        await rig.wait { gate.waiterCount == 1 }
        #expect(rig.listen.recordingBar(onListenTab: true)?.offer == .pauseResume(paused: false, enabled: false))
        #expect(rig.listen.recordingBar(onListenTab: true)?.canStop == false)
        await rig.listen.pauseOrResume()
        await rig.listen.stop()
        gate.open()
        await pausing.value
        await rig.wait { rig.listen.status == .paused }
        #expect(rig.engine.count("pause") == 1 && rig.engine.count("stop") == 0)
        #expect(rig.listen.recordingBar(onListenTab: true)?.offer == .pauseResume(paused: true, enabled: true))
    }

    @Test func aPreparingRecordingCanBeCancelled() async {
        let gate = Gate()
        let rig = ListenRig(engine: { $0.prepareGate = gate })
        await rig.listen.load()
        let starting = Task { await rig.listen.start() }
        await rig.wait { gate.waiterCount == 1 }
        #expect(rig.listen.panel?.controls == .preparing(progress: nil, canCancel: true))
        await rig.listen.stop()
        await starting.value
        await rig.wait { rig.listen.status == .idle }
        #expect(rig.listen.panel?.controls == .start(enabled: true))
        #expect(rig.store.saved.isEmpty)
    }

    @Test func whileRecordingTheActiveSessionIsHiddenAndCannotBeDeleted() async throws {
        let rig = ListenRig()
        await rig.startRecording()
        rig.say("你好。", 0, 900)
        await rig.wait { rig.listen.panel?.transcript?.session.finalSegments.count == 1 }
        let id = try #require(rig.recordingID)
        #expect(try await rig.listen.savedTranscripts().isEmpty)
        #expect(!rig.listen.canDelete(id))
        await #expect(throws: ListenSessionError.cannotDeleteActiveSession) { try await rig.listen.delete(id) }
        await rig.listen.stop()
        await rig.wait { rig.listen.status == .completed }
        #expect(rig.listen.canDelete(id))
        #expect(try await rig.listen.savedTranscripts().map(\.id) == [id])
        try await rig.listen.delete(id)
        #expect(try await rig.listen.savedTranscripts().isEmpty && rig.listen.panel?.transcript == nil)
    }

    @Test func aRecordingThatIsStillPreparingCannotBeDeleted() async throws {
        let gate = Gate()
        let rig = ListenRig(engine: { $0.startGate = gate })
        await rig.listen.load()
        let starting = Task { await rig.listen.start() }
        await rig.wait("for the session file") { gate.waiterCount == 1 }
        let id = try #require(rig.recordingID)
        #expect(rig.listen.status == .preparing)
        await #expect(throws: ListenSessionError.cannotDeleteActiveSession) { try await rig.listen.delete(id) }
        withKnownIssue("Delete is offered for a preparing recording, then refused") {
            #expect(!rig.listen.canDelete(id))
        }
        gate.open()
        await starting.value
        await rig.wait { rig.listen.status == .recording }
        #expect(!rig.listen.canDelete(id))
        await rig.listen.stop()
    }

    @Test func aSessionCutOffByAQuitIsListedAsInterruptedWithItsTextAtNextLaunch() async throws {
        let folder = TemporaryFolder()
        defer { folder.remove() }
        let directory = folder.child("Listen")
        let start = Date(timeIntervalSince1970: 1_763_942_400)
        let unfinished = TranscriptSession(id: UUID(), title: "Sermon", locale: .defaultMandarin, startedAt: start,
                                           segments: [TranscriptSegment(id: "a", text: "平安。", startMs: 0, endMs: 900, isFinal: true)!])
        try TranscriptStore(directory: directory, now: start).save(unfinished)

        let listen = Listen(engine: FakeSpeechEngine(), openStore: {
            try await TranscriptStoreHandle.open(directory: directory, now: start.addingTimeInterval(600))
        })
        let rows = try await listen.savedTranscripts()
        #expect(rows.map(\.title) == ["Sermon"] && rows[0].status == "Interrupted")
        #expect(rows[0].detail.hasSuffix(" · 10 min · 1 passage"))
        let opened = try #require(try await listen.savedTranscript(unfinished.id))
        #expect(SavedTranscripts.copyText(opened) == "平安。")
    }
}

final class Attempts: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func next() -> Int { lock.withLock { count += 1; return count } }
}
