import Testing
@testable import ListenKit

@Suite struct RecordingBarTests {
    func snapshot(_ status: TranscriptionStatus) -> ListenSnapshot {
        ListenSnapshot(sequence: 1, status: status, session: nil, error: nil, progress: nil, activeSessionID: nil)
    }

    @Test func showsForEveryActiveStatusOnEveryTab() {
        for onListenTab in [false, true] {
            for status in TranscriptionStatus.allCases {
                let bar = RecordingBar(snapshot: snapshot(status), onListenTab: onListenTab)
                #expect((bar != nil) == status.isActive, "\(status) onListenTab: \(onListenTab)")
                #expect(bar?.label == (status.isActive ? status.label : nil))
            }
        }
    }

    @Test func hiddenBeforeTranscriptsOpen() {
        #expect(RecordingBar(snapshot: nil, onListenTab: false) == nil)
        #expect(RecordingBar(snapshot: nil, onListenTab: true) == nil)
    }

    @Test func offersReturnOutsideListenAndPauseResumeOnListen() {
        for status in TranscriptionStatus.allCases where status.isActive {
            #expect(RecordingBar(snapshot: snapshot(status), onListenTab: false)?.offer == .returnToTranscript, "\(status)")
        }
        #expect(RecordingBar(snapshot: snapshot(.recording), onListenTab: true)?.offer == .pauseResume(paused: false, enabled: true))
        #expect(RecordingBar(snapshot: snapshot(.paused), onListenTab: true)?.offer == .pauseResume(paused: true, enabled: true))
    }

    @Test func pauseResumeDisabledWhilePreparingSavingOrBusy() {
        for status in [TranscriptionStatus.preparing, .stopping, .interrupted] {
            #expect(RecordingBar(snapshot: snapshot(status), onListenTab: true)?.offer == .pauseResume(paused: false, enabled: false),
                    "\(status)")
        }
        #expect(RecordingBar(snapshot: snapshot(.recording), onListenTab: true, commandInFlight: true)?.offer
            == .pauseResume(paused: false, enabled: false))
        #expect(RecordingBar(snapshot: snapshot(.paused), onListenTab: true, commandInFlight: true)?.offer
            == .pauseResume(paused: true, enabled: false))
    }

    @Test func stopIsOfferedWhileRecordingPausedOrPreparing() {
        for onListenTab in [false, true] {
            for status in [TranscriptionStatus.preparing, .recording, .paused] {
                #expect(RecordingBar(snapshot: snapshot(status), onListenTab: onListenTab)?.canStop == true)
                #expect(RecordingBar(snapshot: snapshot(status), onListenTab: onListenTab, commandInFlight: true)?.canStop == false)
            }
        }
    }

    @Test func stopIsUnavailableWhileSaving() {
        for onListenTab in [false, true] {
            for status in [TranscriptionStatus.stopping, .interrupted] {
                #expect(RecordingBar(snapshot: snapshot(status), onListenTab: onListenTab)?.canStop == false)
            }
        }
    }
}
