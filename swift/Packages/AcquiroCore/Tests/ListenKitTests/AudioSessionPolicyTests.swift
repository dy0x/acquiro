import Testing
@testable import ListenKit

/// The app has one audio session, shared by recording and word audio. These are the rules that
/// keep the pronounce button from ending a recording, and a recording from cutting off a word.
@Suite struct AudioSessionPolicyTests {
    @Test func recordingConfiguresRecordAndPlaybackThenActivates() {
        var policy = AudioSessionPolicy()
        #expect(policy.recordingStarted() == [.configureForRecording, .activate])
        #expect(policy.recordingPaused() == [.deactivate])
        #expect(policy.recordingResumed() == [.activate])
        #expect(policy.recordingEnded() == [.deactivate])
    }

    @Test func wordAudioAloneUsesPlaybackAndEndsTheSessionAfterward() {
        var policy = AudioSessionPolicy()
        #expect(policy.wordStarted() == [.configureForPlayback, .activate])
        #expect(policy.wordEnded() == [.deactivate])
    }

    @Test func aWordDuringARecordingNeitherReconfiguresNorDeactivates() {
        var policy = AudioSessionPolicy()
        _ = policy.recordingStarted()
        #expect(policy.wordStarted() == [.activate])
        #expect(policy.wordEnded() == [])
        #expect(policy.recordingEnded() == [.deactivate])
    }

    @Test func aRecordingThatEndsMidWordLeavesTheSessionForTheWord() {
        var policy = AudioSessionPolicy()
        _ = policy.recordingStarted()
        _ = policy.wordStarted()
        #expect(policy.recordingEnded() == [])
        #expect(policy.wordEnded() == [.deactivate])
    }

    @Test func pausingDuringAWordWaitsForTheWordBeforeTurningTheSessionOff() {
        var policy = AudioSessionPolicy()
        _ = policy.recordingStarted()
        _ = policy.wordStarted()
        #expect(policy.recordingPaused() == [])
        #expect(policy.wordEnded() == [.deactivate])
        // A word while paused keeps the record category, plays, then turns the session off again.
        #expect(policy.wordStarted() == [.activate])
        #expect(policy.wordEnded() == [.deactivate])
        #expect(policy.recordingResumed() == [.activate])
    }

    @Test func aRecordingStartedDuringAWordTakesOverTheCategory() {
        var policy = AudioSessionPolicy()
        _ = policy.wordStarted()
        #expect(policy.recordingStarted() == [.configureForRecording, .activate])
        #expect(policy.wordEnded() == [])
    }

    @Test func aSecondWordReplacingTheFirstKeepsOneActivation() {
        var policy = AudioSessionPolicy()
        _ = policy.wordStarted()
        #expect(policy.wordStarted() == [.activate])
        #expect(policy.wordEnded() == [.deactivate])
        #expect(policy.wordEnded() == [])
    }

    @Test func endingWhatIsNotRunningDoesNothing() {
        var policy = AudioSessionPolicy()
        #expect(policy.recordingEnded() == [])
        #expect(policy.recordingPaused() == [])
        #expect(policy.recordingResumed() == [])
        #expect(policy.wordEnded() == [])
    }
}
