import Foundation
import Testing
@testable import ListenKit

@Suite struct SavedTranscriptsTests {
    let utc = TimeZone(identifier: "UTC")!
    let monday = Date(timeIntervalSince1970: 1_763_942_400)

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

    @Test func rowsAreNewestFirstWhateverOrderTheyArriveIn() {
        let old = session("Old", at: monday)
        let new = session("New", at: monday.addingTimeInterval(86_400))
        let middle = session("Middle", at: monday.addingTimeInterval(3_600))
        let rows = SavedTranscripts.rows([old, new, middle], timeZone: utc)
        #expect(rows.map(\.title) == ["New", "Middle", "Old"])
    }

    @Test func aRowSaysWhenHowLongAndHowManyLinesTheTranscriptShows() {
        let lecture = session("Lecture", at: monday.addingTimeInterval(14 * 3600 + 5 * 60), minutes: 75,
                              texts: ["我们开始吧。", "一。", "，二三四。"])
        let row = SavedTranscripts.rows([lecture], timeZone: utc)[0]
        #expect(row.detail == "24/11/2025 14:05 · 1 hr 15 min · 2 lines")
        #expect(row.status == nil)
    }

    @Test func shortSessionsAndSingleLinesReadNaturally() {
        let brief = session("Brief", at: monday, minutes: 0.5)
        let ten = session("Ten", at: monday, minutes: 10, texts: [])
        let rows = SavedTranscripts.rows([brief, ten], timeZone: utc)
        #expect(rows.map(\.detail).sorted() == ["24/11/2025 00:00 · 10 min · 0 lines",
                                                "24/11/2025 00:00 · Under 1 min · 1 line"])
    }

    @Test func anInterruptedSessionIsListedAndLabelledInterrupted() {
        let cut = session("Cut off", at: monday, minutes: 12, interrupted: true)
        let row = SavedTranscripts.rows([cut], timeZone: utc)[0]
        #expect(row.title == "Cut off")
        #expect(row.status == "Interrupted")
    }

    @Test func copyIsTheFinalTextOnePassagePerLine() throws {
        var lecture = session("Lecture", at: monday, texts: ["起初。", "神创造天地。"])
        lecture = lecture.withSegment(TranscriptSegment(id: "p", text: "还在说", startMs: 5000, endMs: 5500, isFinal: false)!)
        #expect(SavedTranscripts.copyText(lecture) == "起初。\n神创造天地。")
    }
}
