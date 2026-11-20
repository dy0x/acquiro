import Testing
import SettingsKit

@Test func holdBeginsOnlyOnAWord() {
    #expect(PeekHold<String>.shouldBegin(on: "神"))
    #expect(!PeekHold<String>.shouldBegin(on: nil))
}

@Test func aHoldThatNeverBeganNeverSwallowsTheTap() {
    var hold = PeekHold<String>()
    hold.touchDown()
    #expect(!hold.consumesTap)
    #expect(hold.move(to: "神") == .none)
    #expect(hold.word == nil)
}

@Test func theReleaseIsSwallowedUntilTheNextTouchDown() {
    var hold = PeekHold<String>()
    hold.touchDown()
    #expect(hold.begin(on: "神") == .appeared)
    hold.end()
    // SwiftUI's tap may end before or after the long press's end action runs.
    #expect(hold.consumesTap)
    #expect(hold.word == nil)
    hold.touchDown()
    #expect(!hold.consumesTap)
}

@Test func slidingChangesHidesAndBringsBackTheCard() {
    var hold = PeekHold<String>()
    _ = hold.begin(on: "起初")
    #expect(hold.move(to: "起初") == .none)
    #expect(hold.move(to: "神") == .changed)
    #expect(hold.move(to: nil) == .hidden)
    #expect(hold.word == nil)
    #expect(hold.move(to: nil) == .none)
    #expect(hold.move(to: "天地") == .appeared)
    #expect(hold.word == "天地")
}

@Test func aCancelledHoldIgnoresLateMoves() {
    var hold = PeekHold<String>()
    _ = hold.begin(on: "神")
    hold.end()
    #expect(hold.move(to: "天地") == .none)
    #expect(hold.word == nil)
}

@Test func aSecondFingerDuringAHoldKeepsTheReleaseSwallowed() {
    var hold = PeekHold<String>()
    _ = hold.begin(on: "神")
    hold.touchDown()
    #expect(hold.consumesTap)
}
