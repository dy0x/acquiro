import Testing
@testable import ListenKit

/// When the recording bar shows outside Listen, and when its Stop works.
@Suite struct RecordingBarTests {
    func snapshot(_ status: TranscriptionStatus) -> ListenSnapshot {
        ListenSnapshot(sequence: 1, status: status, session: nil, error: nil, progress: nil)
    }

    @Test func showsForEveryActiveStatusOutsideListen() {
        for status in TranscriptionStatus.allCases {
            let bar = RecordingBar(snapshot: snapshot(status), onListenTab: false)
            #expect((bar != nil) == status.isActive, "\(status)")
            #expect(bar?.label == (status.isActive ? status.label : nil))
        }
    }

    @Test func hiddenOnListenAndBeforeTranscriptsOpen() {
        #expect(RecordingBar(snapshot: snapshot(.recording), onListenTab: true) == nil)
        #expect(RecordingBar(snapshot: nil, onListenTab: false) == nil)
    }

    @Test func stopIsOfferedWhileRecordingPausedOrPreparing() {
        for status in [TranscriptionStatus.preparing, .recording, .paused] {
            #expect(RecordingBar(snapshot: snapshot(status), onListenTab: false)?.canStop == true)
            #expect(RecordingBar(snapshot: snapshot(status), onListenTab: false, commandInFlight: true)?.canStop == false)
        }
    }

    @Test func stopIsUnavailableWhileSaving() {
        for status in [TranscriptionStatus.stopping, .interrupted] {
            #expect(RecordingBar(snapshot: snapshot(status), onListenTab: false)?.canStop == false)
        }
    }
}
