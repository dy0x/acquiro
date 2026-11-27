import Foundation
import Testing
@testable import ListenKit

@MainActor
@Suite struct ListenSessionStoreTests {
    let folder = TemporaryFolder()

    @Test func aRecordedSessionReadsBackFromDiskWithOnlyItsFinalText() async throws {
        defer { folder.remove() }
        let directory = folder.child("Listen")
        let handle = try await TranscriptStoreHandle.open(directory: directory)
        let engine = FakeSpeechEngine()
        engine.eventsOnStop = [.result(SpeechResult(text: "最后。", startMs: 2000, endMs: 3000, isFinal: true)!)]
        let ticks = Ticks()
        let session = ListenSession(engine: engine, store: handle, clock: TestClock(),
                                    now: { ticks.next() }, makeID: { Fixed.sessionID }, makeTitle: { _ in "Lecture" })
        try await session.start(locale: .defaultMandarin)
        engine.emit(.result(SpeechResult(text: "你好。", startMs: 0, endMs: 900, isFinal: true)!))
        engine.emit(.result(SpeechResult(text: "说着", startMs: 900, endMs: 1500, isFinal: false)!))
        for _ in 0..<2000 where session.snapshot.session?.segments.count != 2 { try await Task.sleep(for: .milliseconds(1)) }

        let midway = try #require(try await handle.read(Fixed.sessionID))
        #expect(midway.segments.map(\.text) == ["你好。"] && midway.endedAt == nil)
        await session.stop()
        #expect(session.snapshot.status == .completed)

        let onDisk = try #require(try await handle.read(Fixed.sessionID))
        #expect(onDisk == session.snapshot.session)
        #expect(onDisk.plainText == "你好。\n最后。" && onDisk.segments.allSatisfy(\.isFinal))
        #expect(onDisk.endedAt == Fixed.endedAt && !onDisk.interrupted)
        #expect(try await session.savedSessions().map(\.id) == [Fixed.sessionID])
        try await session.deleteSession(Fixed.sessionID)
        #expect(try await handle.list().isEmpty)
    }

    @Test func stoppingWithNothingTranscribedLeavesNoFile() async throws {
        defer { folder.remove() }
        let handle = try await TranscriptStoreHandle.open(directory: folder.child("Listen"))
        let session = ListenSession(engine: FakeSpeechEngine(), store: handle, clock: TestClock(), makeID: { Fixed.sessionID })
        try await session.start(locale: .defaultMandarin)
        #expect(try await handle.read(Fixed.sessionID) != nil)
        await session.stop()
        #expect(session.snapshot.status == .idle && session.snapshot.error?.kind == .nothingTranscribed)
        #expect(try await handle.read(Fixed.sessionID) == nil)
    }

    @Test func aFailureWithNothingTranscribedLeavesNoFile() async throws {
        defer { folder.remove() }
        let handle = try await TranscriptStoreHandle.open(directory: folder.child("Listen"))
        let engine = FakeSpeechEngine()
        let session = ListenSession(engine: engine, store: handle, clock: TestClock(), makeID: { Fixed.sessionID })
        try await session.start(locale: .defaultMandarin)
        engine.emit(.failed(.audioGap))
        for _ in 0..<2000 where session.snapshot.status != .failed { try await Task.sleep(for: .milliseconds(1)) }
        #expect(session.snapshot.status == .failed)
        #expect(try await handle.read(Fixed.sessionID) == nil)
    }

    @Test func aSessionThatWasRecordingWhenTheAppDiedIsClosedAsInterruptedAtNextOpen() async throws {
        defer { folder.remove() }
        let directory = folder.child("Listen")
        let handle = try await TranscriptStoreHandle.open(directory: directory)
        let engine = FakeSpeechEngine()
        let session = ListenSession(engine: engine, store: handle, clock: TestClock(), makeID: { Fixed.sessionID })
        try await session.start(locale: .defaultMandarin)
        engine.emit(.result(SpeechResult(text: "你好。", startMs: 0, endMs: 900, isFinal: true)!))
        for _ in 0..<2000 where session.snapshot.session?.finalSegments.count != 1 { try await Task.sleep(for: .milliseconds(1)) }
        let reopened = try await TranscriptStoreHandle.open(directory: directory)
        let recovered = try #require(try await reopened.read(Fixed.sessionID))
        #expect(recovered.interrupted && recovered.endedAt != nil && recovered.plainText == "你好。")
    }
}
