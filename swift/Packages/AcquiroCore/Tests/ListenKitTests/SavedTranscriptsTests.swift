import Foundation
import Testing
@testable import ListenKit

/// The saved transcripts list and screen: which sessions show, in what order, what each row says,
/// what Copy puts on the clipboard and when Delete is offered.
@Suite struct SavedTranscriptsTests {
    let utc = TimeZone(identifier: "UTC")!
    let monday = Date(timeIntervalSince1970: 1_763_942_400) // 24 Nov 2025 00:00 UTC

    func session(_ title: String, at start: Date, minutes: Double? = 30, interrupted: Bool = false,
                 texts: [String] = ["你好。"]) -> TranscriptSession {
        TranscriptSession(id: UUID(), title: title, locale: .defaultMandarin, startedAt: start,
                          endedAt: minutes.map { start.addingTimeInterval($0 * 60) },
                          segments: texts.enumerated().map { index, text in
                              TranscriptSegment(id: "\(index)", text: text, startMs: index * 1000,
                                                endMs: index * 1000 + 900, isFinal: true)!
                          },
                          interrupted: interrupted)
    }

    func snapshot(_ status: TranscriptionStatus, _ session: TranscriptSession?) -> ListenSnapshot {
        ListenSnapshot(sequence: 1, status: status, session: session, error: nil, progress: nil)
    }

    @Test func rowsAreNewestFirstWhateverOrderTheyArriveIn() {
        let old = session("Old", at: monday)
        let new = session("New", at: monday.addingTimeInterval(86_400))
        let middle = session("Middle", at: monday.addingTimeInterval(3_600))
        let rows = SavedTranscripts.rows([old, new, middle], snapshot: nil, timeZone: utc)
        #expect(rows.map(\.title) == ["New", "Middle", "Old"])
    }

    @Test func aRowSaysWhenHowLongAndHowManyPassages() {
        let lecture = session("Lecture", at: monday.addingTimeInterval(14 * 3600 + 5 * 60), minutes: 75,
                              texts: ["一。", "二。"])
        let row = SavedTranscripts.rows([lecture], snapshot: nil, timeZone: utc)[0]
        #expect(row.detail == "24/11/2025 14:05 · 1 hr 15 min · 2 passages")
        #expect(row.status == nil)
    }

    @Test func shortSessionsAndSinglePassagesReadNaturally() {
        let brief = session("Brief", at: monday, minutes: 0.5)
        let ten = session("Ten", at: monday, minutes: 10, texts: [])
        let rows = SavedTranscripts.rows([brief, ten], snapshot: nil, timeZone: utc)
        #expect(rows.map(\.detail).sorted() == ["24/11/2025 00:00 · 10 min · 0 passages",
                                                "24/11/2025 00:00 · Under 1 min · 1 passage"])
    }

    @Test func anInterruptedSessionIsListedAndLabelledInterrupted() {
        let cut = session("Cut off", at: monday, minutes: 12, interrupted: true)
        let row = SavedTranscripts.rows([cut], snapshot: nil, timeZone: utc)[0]
        #expect(row.title == "Cut off")
        #expect(row.status == "Interrupted")
    }

    @Test func theSessionBeingRecordedIsNotListedButAFinishedOneIs() {
        let old = session("Old", at: monday)
        let live = session("Live", at: monday.addingTimeInterval(60), minutes: nil)
        for status in [TranscriptionStatus.preparing, .recording, .paused, .interrupted, .stopping] {
            #expect(SavedTranscripts.rows([live, old], snapshot: snapshot(status, live), timeZone: utc).map(\.title) == ["Old"])
        }
        for status in [TranscriptionStatus.completed, .failed, .idle] {
            #expect(SavedTranscripts.rows([live, old], snapshot: snapshot(status, live), timeZone: utc).map(\.title) == ["Live", "Old"])
        }
    }

    @Test func deleteIsOfferedForEverySessionExceptTheActiveOne() {
        let live = session("Live", at: monday, minutes: nil)
        let other = session("Other", at: monday)
        #expect(SavedTranscripts.canDelete(other.id, snapshot: snapshot(.recording, live)))
        #expect(SavedTranscripts.canDelete(live.id, snapshot: nil))
        for status in [TranscriptionStatus.preparing, .recording, .paused, .interrupted, .stopping] {
            #expect(!SavedTranscripts.canDelete(live.id, snapshot: snapshot(status, live)))
        }
        for status in [TranscriptionStatus.completed, .failed, .idle] {
            #expect(SavedTranscripts.canDelete(live.id, snapshot: snapshot(status, live)))
        }
    }

    @Test func copyIsTheFinalTextOnePassagePerLine() throws {
        var lecture = session("Lecture", at: monday, texts: ["起初。", "神创造天地。"])
        lecture = lecture.withSegment(TranscriptSegment(id: "p", text: "还在说", startMs: 5000, endMs: 5500, isFinal: false)!)
        #expect(SavedTranscripts.copyText(lecture) == "起初。\n神创造天地。")
    }
}

/// The list over the real store: a session the app never closed comes back as interrupted, with
/// its text, and the session refuses to delete the one it is recording.
@MainActor
@Suite struct SavedTranscriptsStoreTests {
    let folder = TemporaryFolder()

    @Test func aSessionCutOffByAQuitIsListedAsInterruptedWithItsTextAtNextLaunch() async throws {
        defer { folder.remove() }
        let directory = folder.child("Listen")
        let start = Date(timeIntervalSince1970: 1_763_942_400)
        let unfinished = TranscriptSession(id: UUID(), title: "Sermon", locale: .defaultMandarin, startedAt: start,
                                           segments: [TranscriptSegment(id: "a", text: "平安。", startMs: 0, endMs: 900, isFinal: true)!])
        try TranscriptStore(directory: directory, now: start).save(unfinished)

        let handle = try await TranscriptStoreHandle.open(directory: directory, now: start.addingTimeInterval(600))
        let session = ListenSession(engine: FakeSpeechEngine(), store: handle)
        let saved = try await session.savedSessions()
        let rows = SavedTranscripts.rows(saved, snapshot: session.snapshot, timeZone: TimeZone(identifier: "UTC")!)
        #expect(rows.map(\.title) == ["Sermon"] && rows[0].status == "Interrupted")
        #expect(rows[0].detail == "24/11/2025 00:00 · 10 min · 1 passage")
        let opened = try #require(try await session.savedSession(unfinished.id))
        #expect(SavedTranscripts.copyText(opened) == "平安。")
    }

    @Test func whileRecordingTheActiveSessionIsHiddenAndCannotBeDeleted() async throws {
        let rig = Rig()
        try await rig.startRecording()
        let snapshot = rig.session.snapshot
        let rows = SavedTranscripts.rows(try await rig.session.savedSessions(), snapshot: snapshot, timeZone: .current)
        #expect(rows.isEmpty)
        #expect(!SavedTranscripts.canDelete(Rig.sessionID, snapshot: snapshot))
        await #expect(throws: ListenSessionError.cannotDeleteActiveSession) { try await rig.session.deleteSession(Rig.sessionID) }
        await rig.session.stop()
        #expect(SavedTranscripts.canDelete(Rig.sessionID, snapshot: rig.session.snapshot))
        #expect(SavedTranscripts.rows(try await rig.session.savedSessions(), snapshot: rig.session.snapshot,
                                      timeZone: .current).map(\.id) == [Rig.sessionID])
    }
}
