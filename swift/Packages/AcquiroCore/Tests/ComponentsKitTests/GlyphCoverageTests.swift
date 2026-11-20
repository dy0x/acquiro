import ComponentsKit
import CoreText
import Testing

private var pingFang: CTFont { CTFontCreateWithName("PingFangSC-Regular" as CFString, 18, nil) }
private var hostHasPingFang: Bool { (CTFontCopyPostScriptName(pingFang) as String) == "PingFangSC-Regular" }

/// A supplementary-plane part is two UTF-16 units; the glyph check must not read the
/// second slot Core Text leaves empty, or every Extension B part shows as a code point.
@Test(.enabled(if: hostHasPingFang, "needs PingFang SC, the system CJK font"))
func aSupplementaryPlaneCharacterTheFontHasIsDrawable() {
    let jí = Unicode.Scalar(0x20BB7)!  // 𠮷
    #expect(GlyphCoverage.canDraw(jí, in: pingFang))
    #expect(GlyphCoverage.display(jí, in: pingFang) == "𠮷")
}

@Test func anUnassignedScalarShowsItsCodePoint() {
    // U+2FFFD is an unassigned supplementary-plane code point, so no font can draw it.
    let unassigned = Unicode.Scalar(0x2FFFD)!
    #expect(!GlyphCoverage.canDraw(unassigned, in: pingFang))
    #expect(GlyphCoverage.display(unassigned, in: pingFang) == "U+2FFFD")
}

@Test(.enabled(if: hostHasPingFang, "needs PingFang SC, the system CJK font"))
func aBasicPlaneCharacterIsDrawable() {
    #expect(GlyphCoverage.display("申".unicodeScalars.first!, in: pingFang) == "申")
}
