import Testing
@testable import ListenKit

/// A live transcript 2000pt tall in a 600pt window, so the bottom is an offset of 1400.
private struct Transcript {
    var following = TranscriptFollowing()
    var finalCount = 3
    var isLive = true
    var lookupOpen = false
    let contentHeight = 2000.0
    let windowHeight = 600.0

    var context: TranscriptFollowing.Context { .init(finalCount: finalCount, isLive: isLive, lookupOpen: lookupOpen) }
    var returnButton: TranscriptFollowing.ReturnButton? { following.returnButton(in: context) }

    @discardableResult mutating func send(_ event: TranscriptFollowing.Event) -> TranscriptFollowing.Effect? {
        following.handle(event, in: context)
    }

    @discardableResult mutating func phase(_ phase: TranscriptFollowing.ScrollPhase) -> TranscriptFollowing.Effect? {
        send(.scrollPhaseChanged(phase))
    }

    /// The view scrolled to `offset`; `contentHeight - windowHeight` is the very end.
    mutating func scroll(to offset: Double) {
        send(.scrolled(.init(offset: offset, visibleBottom: offset + windowHeight, contentHeight: contentHeight)))
    }

    /// The reader drags from where the view is to `offset` and lets go without a fling.
    @discardableResult mutating func drag(to offset: Double) -> TranscriptFollowing.Effect? {
        phase(.dragging)
        scroll(to: offset)
        return phase(.idle)
    }

    /// New final lines arrive.
    @discardableResult mutating func arrive(_ lines: Int = 1) -> TranscriptFollowing.Effect? {
        finalCount += lines
        return send(.segmentsChanged)
    }
}

@Suite struct TranscriptFollowingTests {
    @Test func aLiveTranscriptFollowsNewText() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        #expect(transcript.following.isFollowing)
        #expect(transcript.returnButton == nil)
        #expect(transcript.arrive() == .scrollToEnd)
    }

    @Test func aFinishedTranscriptDoesNotScrollForText() {
        var transcript = Transcript()
        transcript.isLive = false
        #expect(transcript.arrive() == nil)
    }

    @Test func draggingUpOffTheBottomStopsAtOnceAndCountsNewLines() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        transcript.phase(.dragging)
        transcript.scroll(to: 1300)
        #expect(!transcript.following.isFollowing)
        #expect(transcript.returnButton == .init(title: nil, accessibilityLabel: "Return to live"))
        #expect(transcript.arrive(2) == nil)
        #expect(transcript.returnButton == .init(title: "2 new", accessibilityLabel: "Return to live, 2 new lines"))
        #expect(transcript.phase(.idle) == nil)
        #expect(!transcript.following.isFollowing)
    }

    @Test func oneNewLineIsSingular() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        transcript.drag(to: 1000)
        transcript.arrive()
        #expect(transcript.returnButton == .init(title: "1 new", accessibilityLabel: "Return to live, 1 new line"))
    }

    @Test func aNudgeWithin44PointsOfTheEndKeepsFollowing() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        transcript.drag(to: 1356)
        #expect(transcript.following.isFollowing)
        transcript.drag(to: 1355)
        #expect(!transcript.following.isFollowing)
    }

    @Test func textArrivingOrAFingerMovingDownOffTheBottomKeepsFollowing() {
        var transcript = Transcript()
        // New text moves the end away from a view that is not being scrolled.
        transcript.scroll(to: 1000)
        #expect(transcript.following.isFollowing)
        // Under a finger, the end moves but the offset does not, or the finger moves the view down.
        transcript.phase(.dragging)
        transcript.scroll(to: 1000)
        transcript.scroll(to: 1100)
        #expect(transcript.following.isFollowing)
    }

    @Test func aScrollTheReaderDidNotMakeNeverStopsFollowing() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        transcript.phase(.other)
        transcript.scroll(to: 500)
        #expect(transcript.phase(.idle) == nil)
        #expect(transcript.following.isFollowing)
    }

    @Test func aFlingAtTheBottomKeepsFollowingAndCatchesUpAtRest() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        transcript.phase(.dragging)
        transcript.scroll(to: 1400)
        transcript.phase(.coasting)
        // The bounce moves the view up, and a line lands mid-bounce.
        transcript.scroll(to: 1300)
        #expect(transcript.arrive() == nil)
        transcript.scroll(to: 1380)
        #expect(transcript.following.isFollowing)
        #expect(transcript.phase(.idle) == .scrollToEnd)
        #expect(transcript.following.isFollowing)
    }

    @Test func aFlingThatRestsOffTheBottomOnlyBecauseTextArrivedKeepsFollowing() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        transcript.phase(.dragging)
        transcript.phase(.coasting)
        transcript.send(.scrolled(.init(offset: 1400, visibleBottom: 2000, contentHeight: 2100)))
        #expect(transcript.phase(.idle) == nil)
        #expect(transcript.following.isFollowing)
        #expect(transcript.arrive() == .scrollToEnd)
    }

    @Test func newTextWaitsWhileTheReaderScrolls() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        transcript.phase(.dragging)
        #expect(transcript.arrive() == nil)
        transcript.phase(.coasting)
        #expect(transcript.arrive() == nil)
        #expect(transcript.phase(.idle) == .scrollToEnd)
        #expect(transcript.arrive() == .scrollToEnd)
    }

    @Test func aCoastThatRestsAboveWhereTheGestureBeganStops() {
        var transcript = Transcript()
        transcript.scroll(to: 1000)
        transcript.phase(.dragging)
        transcript.phase(.coasting)
        transcript.scroll(to: 900)
        #expect(transcript.following.isFollowing)
        #expect(transcript.phase(.idle) == nil)
        #expect(!transcript.following.isFollowing)
    }

    @Test func aCoastThatRestsBelowWhereTheGestureBeganKeepsFollowing() {
        var transcript = Transcript()
        transcript.scroll(to: 1000)
        transcript.phase(.dragging)
        transcript.phase(.coasting)
        transcript.scroll(to: 1100)
        transcript.phase(.idle)
        #expect(transcript.following.isFollowing)
    }

    @Test func catchingACoastingScrollKeepsWhereTheGestureBegan() {
        var transcript = Transcript()
        transcript.scroll(to: 1000)
        transcript.phase(.dragging)
        transcript.phase(.coasting)
        transcript.scroll(to: 1200)
        // The finger catches the coast and flings again, still below where the first drag began.
        transcript.phase(.dragging)
        transcript.phase(.coasting)
        transcript.scroll(to: 1100)
        transcript.phase(.idle)
        #expect(transcript.following.isFollowing)
    }

    @Test func scrollingBackToTheBottomResumesFollowing() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        transcript.drag(to: 800)
        transcript.arrive(3)
        transcript.phase(.dragging)
        transcript.scroll(to: 1390)
        #expect(transcript.following.isFollowing)
        #expect(transcript.returnButton == nil)
        #expect(transcript.phase(.idle) == .scrollToEnd)
        // A later stop counts from then.
        transcript.drag(to: 800)
        transcript.arrive()
        #expect(transcript.returnButton?.title == "1 new")
    }

    @Test func aSecondStopKeepsTheFirstCount() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        transcript.drag(to: 1000)
        transcript.arrive(3)
        transcript.drag(to: 600)
        #expect(transcript.returnButton?.title == "3 new")
    }

    @Test func openingTheWordSheetStopsFollowing() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        transcript.send(.lookupPresentedChanged)
        #expect(transcript.following.isFollowing)
        transcript.lookupOpen = true
        #expect(transcript.send(.lookupPresentedChanged) == nil)
        #expect(!transcript.following.isFollowing)
        #expect(transcript.arrive() == nil)
        #expect(transcript.returnButton?.title == "1 new")
    }

    @Test func reachingTheBottomUnderTheWordSheetDoesNotResume() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        transcript.lookupOpen = true
        transcript.send(.lookupPresentedChanged)
        transcript.phase(.dragging)
        transcript.scroll(to: 1300)
        transcript.scroll(to: 1400)
        #expect(transcript.phase(.idle) == nil)
        #expect(!transcript.following.isFollowing)
    }

    @Test func aShortTranscriptResumesWhenScrolledAfterTheSheetCloses() {
        var transcript = Transcript()
        transcript.lookupOpen = true
        transcript.send(.lookupPresentedChanged)
        transcript.lookupOpen = false
        transcript.send(.lookupPresentedChanged)
        #expect(!transcript.following.isFollowing)
        // Shorter than the window, so every offset is at the bottom.
        transcript.phase(.dragging)
        transcript.send(.scrolled(.init(offset: -10, visibleBottom: 590, contentHeight: 300)))
        #expect(transcript.following.isFollowing)
    }

    @Test func returnToLiveClosesTheSheetAndJumpsToTheEnd() {
        var transcript = Transcript()
        transcript.scroll(to: 1400)
        transcript.lookupOpen = true
        transcript.send(.lookupPresentedChanged)
        #expect(transcript.send(.returnToLiveTapped) == .dismissLookupAndJumpToEnd)
        #expect(transcript.following.isFollowing)
        #expect(transcript.returnButton == nil)
    }

    @Test func aFinishedTranscriptNeitherStopsNorResumesNorOffersReturn() {
        var transcript = Transcript()
        transcript.isLive = false
        transcript.scroll(to: 1400)
        transcript.drag(to: 500)
        #expect(transcript.following.isFollowing)
        #expect(transcript.returnButton == nil)

        var stopped = Transcript()
        stopped.scroll(to: 1400)
        stopped.drag(to: 500)
        stopped.isLive = false
        #expect(stopped.returnButton == nil)
        #expect(stopped.drag(to: 1400) == nil)
        #expect(!stopped.following.isFollowing)
    }
}
