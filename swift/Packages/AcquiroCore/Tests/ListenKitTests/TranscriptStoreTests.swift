import Foundation
import Testing
@testable import ListenKit

/// A fresh folder under the temporary directory, removed when the test ends.
struct TemporaryFolder {
    let url: URL
    init() {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("ListenKitTests-\(UUID().uuidString)", isDirectory: true)
    }
    func child(_ name: String) -> URL { url.appendingPathComponent(name, isDirectory: true) }
    func remove() { try? FileManager.default.removeItem(at: url) }
}

func makeSegment(_ id: String, _ text: String, _ start: Int, final isFinal: Bool) -> TranscriptSegment {
    TranscriptSegment(id: id, text: text, startMs: start, endMs: start + 1000, isFinal: isFinal)!
}

func makeSession(_ title: String, startedAt: Date = Date(), id: UUID = UUID(), endedAt: Date? = nil, segments: [TranscriptSegment] = []) -> TranscriptSession {
    TranscriptSession(id: id, title: title, locale: .defaultMandarin, startedAt: startedAt, endedAt: endedAt, segments: segments)
}

@Suite struct TranscriptStoreTests {
    let folder = TemporaryFolder()

    // Ported from ios/RunnerTests/RunnerTests.swift: testSavedTranscriptExcludesProvisionalResultsAndRecoversInterruptedSession
    @Test func savedTranscriptExcludesProvisionalResultsAndRecoversInterruptedSession() throws {
        defer { folder.remove() }
        let directory = folder.child("Listen")
        let store = try TranscriptStore(directory: directory)
        let session = makeSession("Lecture", segments: [
            makeSegment("final", "你好", 0, final: true),
            makeSegment("live", "今天", 1000, final: false),
        ])
        try store.save(session)
        #expect(try store.read(session.id)?.segments.map(\.text) == ["你好"])

        let closedAt = Date(timeIntervalSince1970: 1_790_000_000)
        let recovered = try #require(try TranscriptStore(directory: directory, now: closedAt).read(session.id))
        #expect(recovered.interrupted)
        #expect(recovered.endedAt == closedAt)
        #expect(recovered.segments.map(\.text) == ["你好"])
    }

    // Ported from RunnerTests: testStoreRejectsPathsAndDeletesOnlyRequestedSession. A
    // session id is a UUID, so "../other" cannot be asked for; what is left to check is that
    // the id cannot be made, and that nothing outside the folder is reachable.
    @Test func idsAreUUIDsSoNoPathCanBeBuiltAndDeleteTouchesOnlyThatSession() throws {
        defer { folder.remove() }
        #expect(UUID(uuidString: "../other") == nil)
        #expect(UUID(uuidString: "../../6F1C2A90-3B7D-4E58-9A41-0C5D8E7B2F13") == nil)

        let store = try TranscriptStore(directory: folder.child("Listen"))
        let outside = folder.url.appendingPathComponent("6F1C2A90-3B7D-4E58-9A41-0C5D8E7B2F13.json")
        try Data("keep".utf8).write(to: outside)

        let first = makeSession("First", startedAt: Date(timeIntervalSince1970: 1_790_000_000), endedAt: Date(timeIntervalSince1970: 1_790_000_100))
        let second = makeSession("Second", startedAt: Date(timeIntervalSince1970: 1_790_001_000), endedAt: Date(timeIntervalSince1970: 1_790_001_100))
        try store.save(first)
        try store.save(second)
        #expect(try store.list().map(\.id) == [second.id, first.id])
        try store.delete(first.id)
        #expect(try store.read(first.id) == nil)
        #expect(try store.read(second.id) != nil)
        try store.delete(first.id) // already gone: not an error
        #expect(FileManager.default.fileExists(atPath: outside.path))
    }

    @Test func aSessionMadeWithTheCurrentTimeReadsBackEqual() throws {
        defer { folder.remove() }
        let store = try TranscriptStore(directory: folder.child("Listen"))
        let session = makeSession("Now", endedAt: Date().addingTimeInterval(5), segments: [makeSegment("a", "你好", 0, final: true)])
        try store.save(session)
        #expect(try store.read(session.id) == session)
    }

    @Test func newestFirstWithAStableOrderForEqualStarts() throws {
        defer { folder.remove() }
        let store = try TranscriptStore(directory: folder.child("Listen"))
        let t = Date(timeIntervalSince1970: 1_790_000_000)
        let older = makeSession("Older", startedAt: t, endedAt: t)
        let newer = makeSession("Newer", startedAt: t.addingTimeInterval(60), endedAt: t)
        let tieA = makeSession("TieA", startedAt: t.addingTimeInterval(30), id: UUID(uuidString: "00000000-0000-4000-8000-00000000000A")!, endedAt: t)
        let tieB = makeSession("TieB", startedAt: t.addingTimeInterval(30), id: UUID(uuidString: "00000000-0000-4000-8000-00000000000B")!, endedAt: t)
        for session in [older, tieA, newer, tieB] { try store.save(session) }
        #expect(try store.list().map(\.title) == ["Newer", "TieB", "TieA", "Older"])
    }

    @Test func openingClosesOnlyUnfinishedSessions() throws {
        defer { folder.remove() }
        let directory = folder.child("Listen")
        let store = try TranscriptStore(directory: directory)
        let ended = Date(timeIntervalSince1970: 1_790_000_100)
        let finished = makeSession("Finished", startedAt: Date(timeIntervalSince1970: 1_790_000_000), endedAt: ended)
        let unfinished = makeSession("Unfinished", startedAt: Date(timeIntervalSince1970: 1_790_001_000))
        try store.save(finished)
        try store.save(unfinished)

        let reopened = try TranscriptStore(directory: directory, now: Date(timeIntervalSince1970: 1_790_002_000))
        #expect(try reopened.read(finished.id) == finished)
        let closed = try #require(try reopened.read(unfinished.id))
        #expect(closed.interrupted && closed.endedAt == Date(timeIntervalSince1970: 1_790_002_000))
    }

    @Test func aBadFileIsSkippedInTheListAndLeftOnDisk() throws {
        defer { folder.remove() }
        let directory = folder.child("Listen")
        let store = try TranscriptStore(directory: directory)
        let good = makeSession("Good", endedAt: Date())
        try store.save(good)

        let garbage = directory.appendingPathComponent("0B9C4F6E-7A21-4D83-B5E0-92C1D3A8F764.json")
        try Data("not json".utf8).write(to: garbage)
        // A valid session under another session's name.
        let misnamedID = UUID()
        let misnamed = directory.appendingPathComponent("\(misnamedID.uuidString).json")
        try Data(contentsOf: directory.appendingPathComponent("\(good.id.uuidString).json")).write(to: misnamed)
        try Data("x".utf8).write(to: directory.appendingPathComponent("notes.json"))

        #expect(try store.list().map(\.id) == [good.id])
        #expect(throws: TranscriptStoreError.unreadable(misnamedID)) { try store.read(misnamedID) }
        #expect(FileManager.default.fileExists(atPath: garbage.path))
        // Opening again does not touch or fail on any of them.
        _ = try TranscriptStore(directory: directory)
        #expect(try Data(contentsOf: garbage) == Data("not json".utf8))
    }

    @Test func theLegacyFolderIsRefused() {
        defer { folder.remove() }
        #expect(throws: TranscriptStoreError.legacyFolder) { try TranscriptStore(directory: folder.child("Transcripts")) }
        #expect(throws: TranscriptStoreError.legacyFolder) { try TranscriptStore(directory: folder.child("transcripts")) }
        #expect(!FileManager.default.fileExists(atPath: folder.child("Transcripts").path))
    }

    /// Owner decision, 2026-11-21: transcripts are in device backups. The Flutter store set
    /// the exclusion flag; this one must not, for the folder or any file in it.
    @Test func transcriptsAreIncludedInBackups() throws {
        defer { folder.remove() }
        let directory = folder.child("Listen")
        let store = try TranscriptStore(directory: directory)
        let session = makeSession("Backed up", endedAt: Date())
        try store.save(session)
        for url in [directory, store.url(for: session.id)] {
            let excluded = try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
            #expect(excluded != true)
        }
    }

    /// File protection cannot be read back on the Mac the tests run on, so what is pinned is
    /// what the store asks for.
    @Test func writesAreAtomicAndProtectedUntilFirstUnlock() {
        #expect(TranscriptStore.writeOptions.contains(.atomic))
        #expect(TranscriptStore.writeOptions.contains(.completeFileProtectionUntilFirstUserAuthentication))
        #expect(TranscriptStore.directoryAttributes[.protectionKey] as? FileProtectionType == .completeUntilFirstUserAuthentication)
    }
}
