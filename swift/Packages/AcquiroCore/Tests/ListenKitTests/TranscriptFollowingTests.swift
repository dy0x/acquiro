import Testing
@testable import ListenKit

@Suite struct TranscriptFollowingTests {
    @Test func aLiveListFollowsUntilTouchedThenCountsNewFinalText() {
        var following = TranscriptFollowing()
        #expect(following.isFollowing)
        #expect(following.returnButton(finalCount: 3, isLive: true) == nil)
        following.stop(finalCount: 3, isLive: true)
        #expect(!following.isFollowing)
        #expect(following.returnButton(finalCount: 3, isLive: true) == .init(title: nil, accessibilityLabel: "Return to live"))
        #expect(following.returnButton(finalCount: 5, isLive: true)
            == .init(title: "2 new", accessibilityLabel: "Return to live, 2 new lines"))
        following.returnToLive()
        #expect(following.isFollowing)
        #expect(following.returnButton(finalCount: 5, isLive: true) == nil)
    }

    @Test func oneNewLineIsSingular() {
        var following = TranscriptFollowing()
        following.stop(finalCount: 0, isLive: true)
        #expect(following.returnButton(finalCount: 1, isLive: true)
            == .init(title: "1 new", accessibilityLabel: "Return to live, 1 new line"))
    }

    @Test func aSecondTouchKeepsTheFirstCount() {
        var following = TranscriptFollowing()
        following.stop(finalCount: 1, isLive: true)
        following.stop(finalCount: 4, isLive: true)
        #expect(following.returnButton(finalCount: 4, isLive: true)?.title == "3 new")
    }

    @Test func reachingTheBottomResumesFollowingALiveTranscript() {
        var following = TranscriptFollowing()
        following.stop(finalCount: 2, isLive: true)
        following.reachedBottom(isLive: true)
        #expect(following.isFollowing)
        #expect(following.returnButton(finalCount: 6, isLive: true) == nil)
        following.stop(finalCount: 6, isLive: true)
        #expect(following.returnButton(finalCount: 7, isLive: true)?.title == "1 new")
    }

    @Test func reachingTheBottomOfAFinishedTranscriptChangesNothing() {
        var following = TranscriptFollowing()
        following.stop(finalCount: 2, isLive: true)
        following.reachedBottom(isLive: false)
        #expect(!following.isFollowing)
    }

    @Test func aFinishedSessionNeitherStopsFollowingNorOffersReturn() {
        var following = TranscriptFollowing()
        following.stop(finalCount: 2, isLive: false)
        #expect(following.isFollowing)
        following = TranscriptFollowing()
        following.stop(finalCount: 2, isLive: true)
        #expect(following.returnButton(finalCount: 6, isLive: false) == nil)
    }
}
