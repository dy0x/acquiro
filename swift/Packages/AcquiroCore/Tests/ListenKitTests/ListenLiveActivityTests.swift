import Foundation
import Testing
@testable import ListenKit

@Suite struct ListenLiveActivityTests {
    let started = Date(timeIntervalSince1970: 1_800_000_000)

    func segment(_ text: String, _ start: Int, final isFinal: Bool = true) -> TranscriptSegment {
        TranscriptSegment(id: "s\(start)", text: text, startMs: start, endMs: start + 1000, isFinal: isFinal)!
    }

    func snapshot(_ status: TranscriptionStatus, _ segments: [TranscriptSegment] = [], session: Bool = true) -> ListenSnapshot {
        let recording = TranscriptSession(id: UUID(), title: "Sermon", locale: .defaultMandarin, startedAt: started,
                                          segments: segments)
        return ListenSnapshot(sequence: 1, status: status, session: session ? recording : nil, error: nil, progress: nil,
                              activeSessionID: nil)
    }

    func next(_ previous: ListenLiveActivity?, _ snapshot: ListenSnapshot?, at seconds: TimeInterval,
              commandInFlight: Bool = false) -> ListenLiveActivity? {
        ListenLiveActivity.next(after: previous, snapshot: snapshot, commandInFlight: commandInFlight,
                                now: started.addingTimeInterval(seconds))
    }

    @Test func showsForEveryActiveStatusWithTheBarsLabel() {
        for status in TranscriptionStatus.allCases where status.isActive {
            let activity = next(nil, snapshot(status), at: 0)
            #expect(activity?.label == status.label, "\(status)")
            #expect(activity?.isFinished == false, "\(status)")
        }
        #expect(next(nil, snapshot(.recording), at: 0)?.status == .listening)
        #expect(next(nil, snapshot(.paused), at: 0)?.status == .paused)
        #expect(next(nil, snapshot(.preparing, session: false), at: 0)?.status == .preparing)
        #expect(next(nil, snapshot(.stopping), at: 0)?.status == .saving)
        #expect(next(nil, snapshot(.interrupted), at: 0)?.status == .saving)
    }

    @Test func noActivityWithoutARecording() {
        #expect(next(nil, nil, at: 0) == nil)
        for status in [TranscriptionStatus.idle, .completed, .failed] {
            #expect(next(nil, snapshot(status), at: 0) == nil, "\(status)")
        }
    }

    @Test func controlsMatchTheRecordingBarOnListen() {
        for status in TranscriptionStatus.allCases where status.isActive {
            for busy in [false, true] {
                let bar = RecordingBar(snapshot: snapshot(status), onListenTab: true, commandInFlight: busy)
                let activity = next(nil, snapshot(status), at: 0, commandInFlight: busy)
                guard case .pauseResume(let paused, let enabled) = bar?.offer else {
                    Issue.record("The bar on Listen offers Pause/Resume")
                    continue
                }
                #expect(activity?.isPaused == paused, "\(status) busy: \(busy)")
                #expect(activity?.canPauseResume == enabled, "\(status) busy: \(busy)")
                #expect(activity?.canStop == bar?.canStop, "\(status) busy: \(busy)")
            }
        }
    }

    @Test func latestLineIsTheNewestFinishedClauseAndIgnoresProvisionalText() {
        #expect(next(nil, snapshot(.recording), at: 0)?.latestLine == nil)
        #expect(next(nil, snapshot(.recording, [segment("说到一半", 0, final: false)]), at: 0)?.latestLine == nil)
        let speech = snapshot(.recording, [
            segment("起初，神创造天地。", 0),
            segment("地是空虚混沌。渊面黑暗；", 1000),
            segment("神的灵运行在水面上", 2000, final: false),
        ])
        #expect(next(nil, speech, at: 0)?.latestLine == "渊面黑暗；")
        #expect(next(nil, snapshot(.recording, [segment("  ", 0)]), at: 0)?.latestLine == nil)
    }

    @Test func elapsedTimeCountsFromTheStartAndStopsWhilePaused() throws {
        let preparing = try #require(next(nil, snapshot(.preparing, session: false), at: 0))
        #expect(preparing.elapsed == nil)

        let listening = try #require(next(preparing, snapshot(.recording), at: 1))
        #expect(listening.elapsed == .init(startedAt: started, countingFrom: started, frozenAt: nil))

        let paused = try #require(next(listening, snapshot(.paused), at: 60))
        #expect(paused.elapsed?.countingFrom == started)
        #expect(paused.elapsed?.frozenAt == started.addingTimeInterval(60))

        let resumed = try #require(next(paused, snapshot(.recording), at: 90))
        #expect(resumed.elapsed == .init(startedAt: started, countingFrom: started.addingTimeInterval(30), frozenAt: nil))

        let saving = try #require(next(resumed, snapshot(.stopping), at: 120))
        #expect(saving.elapsed?.frozenAt == started.addingTimeInterval(120))
        #expect(saving.elapsed?.countingFrom == started.addingTimeInterval(30))
    }

    @Test func unchangedStatusAndLineGiveAnEqualValueSoNothingIsPushed() throws {
        let line = [segment("你们要彼此相爱。", 0)]
        let first = try #require(next(nil, snapshot(.recording, line), at: 0))
        #expect(next(first, snapshot(.recording, line), at: 45) == first)
        #expect(next(first, snapshot(.recording, line + [segment("还没说完", 1000, final: false)]), at: 50) == first)
        #expect(next(first, snapshot(.recording, line + [segment("第二句。", 1000)]), at: 55) != first)
    }

    @Test func endsSavedOrStoppedAndThenStaysPut() throws {
        let saving = try #require(next(nil, snapshot(.stopping, [segment("阿们。", 0)]), at: 100))
        let saved = try #require(next(saving, snapshot(.completed, [segment("阿们。", 0)]), at: 101))
        #expect(saved.status == .saved && saved.isFinished && saved.label == "Transcript saved")
        #expect(saved.latestLine == "阿们。")
        #expect(!saved.canStop && !saved.canPauseResume)
        #expect(saved.elapsed?.frozenAt == started.addingTimeInterval(100))
        #expect(next(saved, snapshot(.completed, [segment("阿们。", 0)]), at: 500) == saved)

        let listening = try #require(next(nil, snapshot(.recording), at: 0))
        let stopped = try #require(next(listening, snapshot(.failed), at: 30))
        #expect(stopped.status == .stopped && stopped.label == "Recording stopped")
        #expect(stopped.elapsed?.frozenAt == started.addingTimeInterval(30))
    }

    @Test func aCancelledPreparationEndsWithNothingToShow() throws {
        let preparing = try #require(next(nil, snapshot(.preparing, session: false), at: 0))
        #expect(next(preparing, snapshot(.idle, session: false), at: 1) == nil)
    }

    @Test func aNewRecordingStartsItsOwnClock() throws {
        let saved = try #require(next(next(nil, snapshot(.recording), at: 0), snapshot(.completed), at: 600))
        let later = started.addingTimeInterval(3600)
        let session = TranscriptSession(id: UUID(), title: "Evening", locale: .defaultMandarin, startedAt: later)
        let second = ListenSnapshot(sequence: 2, status: .recording, session: session, error: nil, progress: nil,
                                    activeSessionID: session.id)
        let activity = try #require(next(saved, second, at: 3601))
        #expect(activity.elapsed == .init(startedAt: later, countingFrom: later, frozenAt: nil))
        #expect(activity.status == .listening)
    }

    @Test func roundTripsThroughCodableForTheWidget() throws {
        let activity = try #require(next(nil, snapshot(.paused, [segment("阿们。", 0)]), at: 10))
        let decoded = try JSONDecoder().decode(ListenLiveActivity.self, from: JSONEncoder().encode(activity))
        #expect(decoded == activity)
    }
}

@MainActor
@Suite struct ListenLiveActivityFollowsListenTests {
    @Test func followsARecordingFromStartToSaved() async {
        let rig = ListenRig()
        #expect(rig.listen.liveActivity == nil)
        await rig.startRecording()
        #expect(rig.listen.liveActivity?.status == .listening)
        rig.say("你们要彼此相爱。", 0, 1800)
        rig.say("像我爱你们", 1800, 2500, final: false)
        await rig.wait { rig.listen.liveActivity?.latestLine == "你们要彼此相爱。" }
        await rig.listen.pauseOrResume()
        await rig.wait { rig.listen.liveActivity?.status == .paused }
        #expect(rig.listen.liveActivity?.elapsed?.frozenAt != nil)
        await rig.listen.pauseOrResume()
        await rig.wait { rig.listen.liveActivity?.status == .listening }
        await rig.listen.stop()
        await rig.wait { rig.listen.liveActivity?.status == .saved }
    }
}
