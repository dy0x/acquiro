import Foundation
import Testing
@testable import ListenKit

/// The fixtures are the bytes the Flutter app's native plugin wrote: its `Codable` structs,
/// copied from `ios/Runner/TranscriptionPlugin.swift`, encoded with a default `JSONEncoder`.
@Suite struct TranscriptSessionTests {
    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")))
    }

    private func object(_ data: Data) throws -> NSDictionary {
        try #require(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    private func date(_ iso: String) throws -> Date { try Date(iso, strategy: .iso8601) }

    @Test func aFinishedFlutterSessionReadsAndWritesBackToTheSameJSON() throws {
        let data = try fixture("flutter-session-finished")
        let session = try JSONDecoder().decode(TranscriptSession.self, from: data)
        #expect(session.id == UUID(uuidString: "6F1C2A90-3B7D-4E58-9A41-0C5D8E7B2F13"))
        #expect(session.locale.identifier == "zh_CN" && session.locale.isMandarin)
        #expect(session.startedAt == (try date("2026-10-03T10:00:00Z")))
        #expect(session.endedAt == (try date("2026-10-03T10:12:41Z")))
        #expect(session.segments.count == 3 && !session.interrupted)
        #expect(session.segments[2].text == "𬸊鸟也在这里；" && session.segments[1].startMs == 4200)
        #expect(try object(JSONEncoder().encode(session)) == object(data))
    }

    @Test func anInterruptedSessionKeepsItsFlag() throws {
        let data = try fixture("flutter-session-interrupted")
        let session = try JSONDecoder().decode(TranscriptSession.self, from: data)
        #expect(session.interrupted && session.locale.identifier == "zh-CN")
        #expect(try object(JSONEncoder().encode(session)) == object(data))
    }

    @Test func anUnfinishedSessionHasNoEndedAtKeyInEitherDirection() throws {
        let data = try fixture("flutter-session-unfinished")
        let session = try JSONDecoder().decode(TranscriptSession.self, from: data)
        #expect(session.endedAt == nil)
        let written = try object(JSONEncoder().encode(session))
        let original = try object(data)
        #expect(written["endedAt"] == nil && written == original)
    }

    @Test func readingIsAsForgivingAsDart() throws {
        let id = "6F1C2A90-3B7D-4E58-9A41-0C5D8E7B2F13"
        func decode(_ extra: String) throws -> TranscriptSession {
            let json = #"{"id":"\#(id)","title":"T","locale":"zh-CN",\#(extra)}"#
            return try JSONDecoder().decode(TranscriptSession.self, from: Data(json.utf8))
        }
        let minimal = try decode(#""startedAt":"2026-10-03T10:00:00Z""#)
        #expect(minimal.segments.isEmpty && !minimal.interrupted)
        let fractional = try decode(#""startedAt":"2026-10-03T10:00:00.250Z""#)
        #expect(fractional.startedAt == (try date("2026-10-03T10:00:00Z")))
        let offset = try decode(#""startedAt":"2026-10-03T18:00:00+08:00""#)
        #expect(offset.startedAt == (try date("2026-10-03T10:00:00Z")))
    }

    @Test func datesAreWholeSecondsSoASavedSessionEqualsTheLiveOne() throws {
        let now = Date(timeIntervalSince1970: 1_790_000_000.75)
        let session = TranscriptSession(id: UUID(), title: "T", locale: .defaultMandarin, startedAt: now)
            .ending(at: now.addingTimeInterval(60.1))
        #expect(session.startedAt.timeIntervalSince1970 == 1_790_000_000)
        #expect(session.endedAt?.timeIntervalSince1970 == 1_790_000_060)
        let reread = try JSONDecoder().decode(TranscriptSession.self, from: JSONEncoder().encode(session))
        #expect(reread == session)
    }

    @Test func endingNeverClearsTheInterruptedFlag() {
        let marked = empty.ending(at: Date(timeIntervalSince1970: 10), interrupted: true)
        #expect(marked.interrupted && marked.endedAt == Date(timeIntervalSince1970: 10))
        #expect(marked.ending(at: Date(timeIntervalSince1970: 20)).interrupted)
    }

    @Test func invalidStatesDoNotDecode() throws {
        func fails(_ json: String) -> Bool {
            (try? JSONDecoder().decode(TranscriptSession.self, from: Data(json.utf8))) == nil
        }
        let ok = #""title":"T","locale":"zh-CN","startedAt":"2026-10-03T10:00:00Z""#
        #expect(fails(#"{"id":"../other",\#(ok)}"#))
        #expect(fails(#"{"id":"6F1C2A90-3B7D-4E58-9A41-0C5D8E7B2F13","title":"T","locale":"","startedAt":"2026-10-03T10:00:00Z"}"#))
        #expect(fails(#"{"id":"6F1C2A90-3B7D-4E58-9A41-0C5D8E7B2F13","title":"T","locale":"zh-CN","startedAt":"yesterday"}"#))
        let backwards = #""segments":[{"id":"a","text":"x","startMs":2000,"endMs":1000,"isFinal":true}]"#
        #expect(fails(#"{"id":"6F1C2A90-3B7D-4E58-9A41-0C5D8E7B2F13",\#(ok),\#(backwards)}"#))
    }

    private func segment(_ id: String, _ text: String, _ start: Int, final isFinal: Bool) -> TranscriptSegment {
        TranscriptSegment(id: id, text: text, startMs: start, endMs: start + 500, isFinal: isFinal)!
    }

    private var empty: TranscriptSession {
        TranscriptSession(id: UUID(), title: "T", locale: .defaultMandarin, startedAt: Date(timeIntervalSince1970: 0))
    }

    @Test func aRevisionReplacesProvisionalTextButNeverFinalText() {
        let live = empty.withSegment(segment("b", "今天", 1000, final: false))
            .withSegment(segment("a", "你好", 0, final: true))
        #expect(live.segments.map(\.id) == ["a", "b"])

        let revised = live.withSegment(segment("b", "今天我们", 1000, final: false))
        #expect(revised.segments.map(\.text) == ["你好", "今天我们"])

        let finished = revised.withSegment(segment("b", "今天我们学习", 1000, final: true))
        #expect(finished.segments[1].isFinal)
        #expect(finished.withSegment(segment("b", "改了", 1000, final: false)) == finished)
    }

    @Test func plainTextIsTheFinalPassagesOnePerLine() {
        let session = empty.withSegment(segment("a", "你好", 0, final: true))
            .withSegment(segment("b", "再见", 1000, final: true))
            .withSegment(segment("c", "未完成", 2000, final: false))
        #expect(session.plainText == "你好\n再见")
    }
}
