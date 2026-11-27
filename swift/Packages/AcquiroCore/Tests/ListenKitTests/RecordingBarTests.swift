import Testing
@testable import ListenKit

@Suite struct RecordingBarTests {
    func snapshot(_ status: TranscriptionStatus) -> ListenSnapshot {
        ListenSnapshot(sequence: 1, status: status, session: nil, error: nil, progress: nil)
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

    @Test func offersReturnOnlyOutsideListen() {
        #expect(RecordingBar(snapshot: snapshot(.recording), onListenTab: false)?.offersReturn == true)
        #expect(RecordingBar(snapshot: snapshot(.recording), onListenTab: true)?.offersReturn == false)
    }

    @Test func offersPauseResumeOnlyOnListen() {
        for status in TranscriptionStatus.allCases where status.isActive {
            #expect(RecordingBar(snapshot: snapshot(status), onListenTab: false)?.pauseResume == nil, "\(status)")
            #expect(RecordingBar(snapshot: snapshot(status), onListenTab: true)?.pauseResume != nil, "\(status)")
        }
    }

    @Test func pauseWhileRecordingAndResumeWhilePaused() {
        #expect(RecordingBar(snapshot: snapshot(.recording), onListenTab: true)?.pauseResume
            == .init(paused: false, enabled: true))
        #expect(RecordingBar(snapshot: snapshot(.paused), onListenTab: true)?.pauseResume
            == .init(paused: true, enabled: true))
    }

    @Test func pauseResumeDisabledWhilePreparingSavingOrBusy() {
        for status in [TranscriptionStatus.preparing, .stopping, .interrupted] {
            #expect(RecordingBar(snapshot: snapshot(status), onListenTab: true)?.pauseResume?.enabled == false, "\(status)")
        }
        for status in [TranscriptionStatus.recording, .paused] {
            #expect(RecordingBar(snapshot: snapshot(status), onListenTab: true, commandInFlight: true)?
                .pauseResume?.enabled == false, "\(status)")
        }
    }

    @Test func microphoneIsLiveOnlyWhileRecording() {
        for status in TranscriptionStatus.allCases where status.isActive {
            #expect(RecordingBar(snapshot: snapshot(status), onListenTab: true)?.isListening == (status == .recording), "\(status)")
        }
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
