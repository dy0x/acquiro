import Foundation
import Testing
@testable import ListenKit

@Suite struct LegacyTranscriptImportTests {
    let folder = TemporaryFolder()

    private func fixtureData(_ name: String) throws -> Data {
        try Data(contentsOf: #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")))
    }

    /// A legacy `Transcripts` folder holding the three Flutter fixtures under their own ids.
    private func legacyFolder() throws -> (url: URL, finished: UUID, interrupted: UUID, unfinished: UUID) {
        let legacy = folder.child("Transcripts")
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
        let ids = (
            finished: UUID(uuidString: "6F1C2A90-3B7D-4E58-9A41-0C5D8E7B2F13")!,
            interrupted: UUID(uuidString: "A2E4D7C1-58F0-4B36-8D9E-1F3A6C0B7E25")!,
            unfinished: UUID(uuidString: "0B9C4F6E-7A21-4D83-B5E0-92C1D3A8F764")!
        )
        try fixtureData("flutter-session-finished").write(to: legacy.appendingPathComponent("\(ids.finished.uuidString).json"))
        try fixtureData("flutter-session-interrupted").write(to: legacy.appendingPathComponent("\(ids.interrupted.uuidString).json"))
        try fixtureData("flutter-session-unfinished").write(to: legacy.appendingPathComponent("\(ids.unfinished.uuidString).json"))
        return (legacy, ids.finished, ids.interrupted, ids.unfinished)
    }

    private func snapshot(_ directory: URL) throws -> [String: Data] {
        var result: [String: Data] = [:]
        for url in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            result[url.lastPathComponent] = try Data(contentsOf: url)
        }
        return result
    }

    @Test func copiesTheOriginalBytesAndLeavesTheOriginalsUntouched() throws {
        defer { folder.remove() }
        let legacy = try legacyFolder()
        let before = try snapshot(legacy.url)
        let store = try TranscriptStore(directory: folder.child("Listen"))
        let now = Date(timeIntervalSince1970: 1_790_000_000)

        let report = try store.importLegacySessions(from: legacy.url, now: now)
        #expect(report.copied == 3 && report.skippedTotal == 0 && report.closedAsInterrupted == 1)
        #expect(try snapshot(legacy.url) == before)

        // Finished and interrupted sessions are byte-for-byte what Flutter wrote, including
        // its key order, which a re-encoding would not keep.
        #expect(try Data(contentsOf: store.url(for: legacy.finished)) == fixtureData("flutter-session-finished"))
        #expect(try Data(contentsOf: store.url(for: legacy.interrupted)) == fixtureData("flutter-session-interrupted"))
        #expect(try store.read(legacy.finished)?.segments.count == 3)

        // The session with no end time is closed the way opening the store closes one.
        let unfinished = try #require(try store.read(legacy.unfinished))
        #expect(unfinished.interrupted && unfinished.endedAt == now)
        #expect(try store.list().count == 3)
    }

    @Test func runningTwiceCopiesNothingNew() throws {
        defer { folder.remove() }
        let legacy = try legacyFolder()
        let store = try TranscriptStore(directory: folder.child("Listen"))
        _ = try store.importLegacySessions(from: legacy.url)
        let afterFirst = try snapshot(store.directory)

        let again = try store.importLegacySessions(from: legacy.url, now: Date().addingTimeInterval(3600))
        #expect(again.copied == 0 && again.skipped(.alreadyPresent) == 3)
        #expect(try snapshot(store.directory) == afterFirst)
    }

    @Test func neverOverwritesANewerSwiftFile() throws {
        defer { folder.remove() }
        let legacy = try legacyFolder()
        let store = try TranscriptStore(directory: folder.child("Listen"))
        let newer = makeSession("Edited in Swift", startedAt: Date(timeIntervalSince1970: 1_790_000_000), id: legacy.finished,
                                endedAt: Date(timeIntervalSince1970: 1_790_000_500), segments: [makeSegment("x", "新的", 0, final: true)])
        try store.save(newer)

        let report = try store.importLegacySessions(from: legacy.url)
        #expect(report.copied == 2 && report.skipped(.alreadyPresent) == 1)
        #expect(try store.read(legacy.finished) == newer)
    }

    @Test func aSessionDeletedAfterTheImportDoesNotComeBack() throws {
        defer { folder.remove() }
        let legacy = try legacyFolder()
        let store = try TranscriptStore(directory: folder.child("Listen"))
        _ = try store.importLegacySessions(from: legacy.url)
        try store.delete(legacy.finished)

        let again = try store.importLegacySessions(from: legacy.url)
        #expect(again.copied == 0 && again.skipped(.previouslyImported) == 1 && again.skipped(.alreadyPresent) == 2)
        #expect(try store.read(legacy.finished) == nil)
        // The record is not a session and is not listed.
        #expect(try store.list().count == 2)
    }

    @Test func aBadFileDoesNotStopTheRestAndEachReasonIsCounted() throws {
        defer { folder.remove() }
        let legacy = try legacyFolder()
        func put(_ name: String, _ text: String) throws {
            try Data(text.utf8).write(to: legacy.url.appendingPathComponent(name))
        }
        let uuid = "11111111-2222-4333-8444-555555555555"
        try put("\(uuid).json", "{ not json")
        // Inventory-readable but not decodable here: an empty locale, a backwards range, a date with no zone.
        let base = #""id":"22222222-2222-4333-8444-555555555555","title":"T""#
        try put("22222222-2222-4333-8444-555555555555.json", #"{\#(base),"locale":"","startedAt":"2026-10-03T10:00:00Z","segments":[],"interrupted":false}"#)
        try put("33333333-2222-4333-8444-555555555555.json", #"{"id":"33333333-2222-4333-8444-555555555555","title":"T","locale":"zh-CN","startedAt":"2026-10-03T10:00:00Z","segments":[{"id":"a","text":"x","startMs":2000,"endMs":1000,"isFinal":true}],"interrupted":false}"#)
        try put("44444444-2222-4333-8444-555555555555.json", #"{"id":"44444444-2222-4333-8444-555555555555","title":"T","locale":"zh-CN","startedAt":"2026-10-03T10:00:00","segments":[],"interrupted":false}"#)
        // The id inside is another valid UUID, and another is not a UUID at all.
        try put("55555555-2222-4333-8444-555555555555.json", #"{"id":"66666666-2222-4333-8444-555555555555","title":"T","locale":"zh-CN","startedAt":"2026-10-03T10:00:00Z","endedAt":"2026-10-03T10:01:00Z"}"#)
        try put("77777777-2222-4333-8444-555555555555.json", #"{"id":"not-a-uuid","title":"T","locale":"zh-CN","startedAt":"2026-10-03T10:00:00Z"}"#)
        // Not session files at all.
        try put("notes.txt", "hello")
        try put("lowercase-not-a-uuid.json", "{}")
        // Present in the folder but unreadable: a directory where a file should be.
        try FileManager.default.createDirectory(at: legacy.url.appendingPathComponent("88888888-2222-4333-8444-555555555555.json"), withIntermediateDirectories: false)

        let store = try TranscriptStore(directory: folder.child("Listen"))
        let report = try store.importLegacySessions(from: legacy.url)
        #expect(report.copied == 3)
        #expect(report.skipped(.malformed) == 5) // bad JSON, empty locale, backwards range, zone-less date, inner id not a UUID
        #expect(report.skipped(.idMismatch) == 1)
        #expect(report.skipped(.notASessionFile) == 2)
        #expect(report.skipped(.unreadable) == 1)
        #expect(report.skippedTotal == 9)
        #expect(try store.list().count == 3)
        // Nothing skipped was recorded, so a later run looks at it again.
        let again = try store.importLegacySessions(from: legacy.url)
        #expect(again.copied == 0 && again.skipped(.malformed) == 5 && again.skipped(.idMismatch) == 1)
    }

    @Test func aFileMissingOptionalKeysStillCopiesAsItIs() throws {
        defer { folder.remove() }
        let legacy = folder.child("Transcripts")
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
        // The inventory calls this malformed (no segments, no interrupted); Dart and this
        // decoder read it, so it is copied.
        let text = #"{"id":"99999999-2222-4333-8444-555555555555","title":"T","locale":"zh-CN","startedAt":"2026-10-03T10:00:00Z","endedAt":"2026-10-03T10:01:00Z"}"#
        try Data(text.utf8).write(to: legacy.appendingPathComponent("99999999-2222-4333-8444-555555555555.json"))
        let store = try TranscriptStore(directory: folder.child("Listen"))
        #expect(try store.importLegacySessions(from: legacy).copied == 1)
        #expect(try Data(contentsOf: store.url(for: UUID(uuidString: "99999999-2222-4333-8444-555555555555")!)) == Data(text.utf8))
    }

    @Test func aMissingLegacyFolderIsAnEmptyReportAndTheSameFolderIsRefused() throws {
        defer { folder.remove() }
        let store = try TranscriptStore(directory: folder.child("Listen"))
        let report = try store.importLegacySessions(from: folder.child("Transcripts"))
        #expect(report == LegacyImportReport())
        #expect(throws: TranscriptStoreError.sameFolder) { try store.importLegacySessions(from: store.directory) }
        // Importing never creates the legacy folder.
        #expect(!FileManager.default.fileExists(atPath: folder.child("Transcripts").path))
    }
}
