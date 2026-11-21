import Testing
@testable import ListenKit

/// Flutter's `TranscriptView` following: the live list follows new text until the reader touches
/// it, then offers "Return to live", counting final segments that arrived since.
@Suite struct TranscriptFollowingTests {
    @Test func aLiveListFollowsUntilTouchedThenCountsNewFinalText() {
        var following = TranscriptFollowing()
        #expect(following.isFollowing)
        #expect(following.returnTitle(finalCount: 3, isLive: true) == nil)
        following.stop(finalCount: 3, isLive: true)
        #expect(!following.isFollowing)
        #expect(following.returnTitle(finalCount: 3, isLive: true) == "Return to live")
        #expect(following.returnTitle(finalCount: 5, isLive: true) == "Return to live · 2 new")
        following.returnToLive()
        #expect(following.isFollowing)
        #expect(following.returnTitle(finalCount: 5, isLive: true) == nil)
    }

    @Test func aSecondTouchKeepsTheFirstCount() {
        var following = TranscriptFollowing()
        following.stop(finalCount: 1, isLive: true)
        following.stop(finalCount: 4, isLive: true)
        #expect(following.returnTitle(finalCount: 4, isLive: true) == "Return to live · 3 new")
    }

    @Test func aFinishedSessionNeitherStopsFollowingNorOffersReturn() {
        var following = TranscriptFollowing()
        following.stop(finalCount: 2, isLive: false)
        #expect(following.isFollowing)
        following = TranscriptFollowing()
        following.stop(finalCount: 2, isLive: true)
        #expect(following.returnTitle(finalCount: 6, isLive: false) == nil)
    }
}
