import CoreGraphics
import Testing
import SettingsKit

/// An iPhone-sized safe area: 393 by 852 with the status bar and home indicator removed.
private let phone = CGRect(x: 0, y: 59, width: 393, height: 852 - 59 - 34)

@Test func centresAboveTheFingerWhenThereIsRoom() {
    let placement = PeekCardPlacement(touch: CGPoint(x: 196, y: 500), in: phone)
    #expect(placement.isAbove)
    #expect(placement.frame == CGRect(x: 36, y: 500 - 16 - 220, width: 320, height: 220))
}

@Test func goesBelowTheFingerNearTheTop() {
    let placement = PeekCardPlacement(touch: CGPoint(x: 196, y: 150), in: phone)
    #expect(!placement.isAbove)
    #expect(placement.frame.minY == 166)
    #expect(placement.frame.height == 220)
}

@Test func staysInsideTheSideMarginsAtEitherEdge() {
    let left = PeekCardPlacement(touch: CGPoint(x: 4, y: 500), in: phone)
    #expect(left.frame.minX == 12)
    let right = PeekCardPlacement(touch: CGPoint(x: 390, y: 500), in: phone)
    #expect(right.frame.maxX == CGFloat(393 - 12))
    #expect(right.frame.width == 320)
}

@Test func narrowAreaShrinksTheWidthToFit() {
    let narrow = CGRect(x: 0, y: 0, width: 300, height: 800)
    let placement = PeekCardPlacement(touch: CGPoint(x: 150, y: 400), in: narrow)
    #expect(placement.frame.width == 276)
    #expect(placement.frame.minX == 12)
}

@Test func tinyAreaNeverGoesNegativeOrOutside() {
    let tiny = CGRect(x: 10, y: 20, width: 20, height: 10)
    let placement = PeekCardPlacement(touch: CGPoint(x: 15, y: 25), in: tiny)
    #expect(placement.frame.width == 0)
    #expect(placement.frame.height == 0)
    #expect(placement.frame.minX == 22)
    #expect(placement.frame.minY == 28)
}

@Test func cardTallerThanEitherSideIsShortenedAboveUnlessTooLittleRoom() {
    // 300 points tall: neither side of the finger has 220 points to spare.
    let short = CGRect(x: 0, y: 0, width: 393, height: 300)
    let high = PeekCardPlacement(touch: CGPoint(x: 196, y: 220), in: short)
    #expect(high.isAbove)
    #expect(high.frame.height == CGFloat(220 - 16 - 8))
    #expect(high.frame.maxY == CGFloat(220 - 16))
    let low = PeekCardPlacement(touch: CGPoint(x: 196, y: 100), in: short)
    #expect(!low.isAbove)
    #expect(low.frame.minY == 116)
    #expect(low.frame.maxY == CGFloat(300 - 8))
}

@Test func prefersAShortenedCardAboveToOneUnderTheThumb() {
    // A word a few lines down the page: 130 points above the finger, a full card below.
    // The hand comes from below, so the card goes above, shortened, clear of the thumb.
    let placement = PeekCardPlacement(touch: CGPoint(x: 196, y: 59 + 8 + 16 + 130), in: phone)
    #expect(placement.isAbove)
    #expect(placement.frame.height == 130)
    #expect(placement.frame.maxY == CGFloat(59 + 8 + 130))
}

@Test func keepsAMinimumHeightAndStaysInsideTheArea() {
    let short = CGRect(x: 0, y: 0, width: 393, height: 160)
    let placement = PeekCardPlacement(touch: CGPoint(x: 196, y: 80), in: short)
    #expect(placement.frame.height == PeekCardPlacement.minimumHeight)
    #expect(placement.frame.minY >= 8)
    #expect(placement.frame.maxY <= CGFloat(160 - 8))
}

@Test func fingerAtTheVeryBottomStillPutsTheCardAbove() {
    let placement = PeekCardPlacement(touch: CGPoint(x: 196, y: phone.maxY), in: phone)
    #expect(placement.isAbove)
    #expect(placement.frame.maxY == phone.maxY - 16)
}
