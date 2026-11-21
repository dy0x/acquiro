import Foundation
import Testing
@testable import ListenKit

@Suite struct TranscriptFormattingTests {
    @Test func timestampsAreMinutesAndPaddedSecondsWithoutWrappingAtTheHour() {
        #expect(TranscriptFormatting.timestamp(milliseconds: 0) == "0:00")
        #expect(TranscriptFormatting.timestamp(milliseconds: 123) == "0:00")
        #expect(TranscriptFormatting.timestamp(milliseconds: 59_999) == "0:59")
        #expect(TranscriptFormatting.timestamp(milliseconds: 61_000) == "1:01")
        #expect(TranscriptFormatting.timestamp(milliseconds: 75 * 60_000) == "75:00")
    }

    @Test func theSessionDateLeavesDayAndMonthUnpaddedAndUsesTheGivenZone() throws {
        let instant = try Date("2026-10-03T09:05:00Z", strategy: .iso8601)
        #expect(TranscriptFormatting.sessionDate(instant, in: try #require(TimeZone(identifier: "UTC"))) == "3/10/2026 09:05")
        #expect(TranscriptFormatting.sessionDate(instant, in: try #require(TimeZone(identifier: "Asia/Shanghai"))) == "3/10/2026 17:05")
        let newYear = try Date("2026-12-31T23:30:00Z", strategy: .iso8601)
        #expect(TranscriptFormatting.sessionDate(newYear, in: try #require(TimeZone(identifier: "Asia/Shanghai"))) == "1/1/2027 07:30")
    }
}
