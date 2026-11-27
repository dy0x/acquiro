import Foundation
import Testing
@testable import ListenKit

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
        try store.delete(first.id)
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
        let misnamedID = UUID()
        let misnamed = directory.appendingPathComponent("\(misnamedID.uuidString).json")
        try Data(contentsOf: directory.appendingPathComponent("\(good.id.uuidString).json")).write(to: misnamed)
        try Data("x".utf8).write(to: directory.appendingPathComponent("notes.json"))

        #expect(try store.list().map(\.id) == [good.id])
        #expect(throws: TranscriptStoreError.unreadable(misnamedID)) { try store.read(misnamedID) }
        #expect(FileManager.default.fileExists(atPath: garbage.path))
        _ = try TranscriptStore(directory: directory)
        #expect(try Data(contentsOf: garbage) == Data("not json".utf8))
    }

    @Test func theLegacyFolderIsRefused() {
        defer { folder.remove() }
        #expect(throws: TranscriptStoreError.legacyFolder) { try TranscriptStore(directory: folder.child("Transcripts")) }
        #expect(throws: TranscriptStoreError.legacyFolder) { try TranscriptStore(directory: folder.child("transcripts")) }
        #expect(!FileManager.default.fileExists(atPath: folder.child("Transcripts").path))
    }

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

    @Test func cleanupRemovesOnlyEmptySessionsAndSkipsTheActiveOneAndUnreadableFiles() throws {
        defer { folder.remove() }
        let directory = folder.child("Listen")
        let store = try TranscriptStore(directory: directory)
        let t = Date(timeIntervalSince1970: 1_790_000_000)
        let kept = makeSession("Kept", startedAt: t, endedAt: t, segments: [makeSegment("a", "你好", 0, final: true)])
        let empty = makeSession("Empty", startedAt: t, endedAt: t)
        let active = makeSession("Active", startedAt: t)
        for session in [kept, empty, active] { try store.save(session) }
        let garbage = directory.appendingPathComponent("\(UUID().uuidString).json")
        try Data("not json".utf8).write(to: garbage)

        #expect(try store.deleteEmptySessions(except: active.id) == 1)
        #expect(try store.read(kept.id) == kept)
        #expect(try store.read(empty.id) == nil)
        #expect(try store.read(active.id) != nil)
        #expect(try Data(contentsOf: garbage) == Data("not json".utf8))
    }

    @Test func aSessionWithOnlyProvisionalTextCountsAsEmpty() throws {
        defer { folder.remove() }
        let directory = folder.child("Listen")
        let store = try TranscriptStore(directory: directory)
        let session = makeSession("Provisional", endedAt: Date(), segments: [makeSegment("live", "今天", 0, final: false)])
        // Saves drop provisional text, so write the file as an older build might have.
        try JSONEncoder().encode(session).write(to: store.url(for: session.id))
        #expect(try store.deleteEmptySessions() == 1)
        #expect(try store.read(session.id) == nil)
    }

    @Test func openingTheStoreAtLaunchCleansUpEmptySessions() async throws {
        defer { folder.remove() }
        let directory = folder.child("Listen")
        let store = try TranscriptStore(directory: directory)
        let t = Date(timeIntervalSince1970: 1_790_000_000)
        let kept = makeSession("Kept", startedAt: t, endedAt: t, segments: [makeSegment("a", "你好", 0, final: true)])
        let empty = makeSession("Empty", startedAt: t.addingTimeInterval(60), endedAt: t)
        for session in [kept, empty] { try store.save(session) }
        let handle = try await TranscriptStoreHandle.open(directory: directory)
        #expect(try await handle.list().map(\.id) == [kept.id])
    }

    @Test func aCleanedUpLegacyTranscriptIsNotCopiedAgain() throws {
        defer { folder.remove() }
        let legacy = folder.child("Transcripts")
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
        let empty = makeSession("Flutter", endedAt: Date(timeIntervalSince1970: 1_790_000_000))
        try JSONEncoder().encode(empty).write(to: legacy.appendingPathComponent("\(empty.id.uuidString).json"))
        let store = try TranscriptStore(directory: folder.child("Listen"))
        #expect(try store.importLegacySessions(from: legacy).copied == 1)
        #expect(try store.deleteEmptySessions() == 1)
        let again = try store.importLegacySessions(from: legacy)
        #expect(again.copied == 0 && again.skipped(.previouslyImported) == 1)
        #expect(try store.read(empty.id) == nil)
    }

    /// File protection cannot be read back on the Mac the tests run on, so what is pinned is
    /// what the store asks for.
    @Test func writesAreAtomicAndProtectedUntilFirstUnlock() {
        #expect(TranscriptStore.writeOptions.contains(.atomic))
        #expect(TranscriptStore.writeOptions.contains(.completeFileProtectionUntilFirstUserAuthentication))
        #expect(TranscriptStore.directoryAttributes[.protectionKey] as? FileProtectionType == .completeUntilFirstUserAuthentication)
    }
}
