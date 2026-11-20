import CoreText
import Synchronization

/// Whether a font, with its cascade list and then the system's own fallback, can draw a
/// component. Some radicals and strokes in the source are in blocks few fonts cover; the
/// sheet shows those as their code point instead of an empty box.
public enum GlyphCoverage {
    private struct Key: Hashable {
        let scalar: Unicode.Scalar
        let font: String
        let size: CGFloat
    }

    private static let cache = Mutex<[Key: Bool]>([:])

    /// The part as text when it can be drawn, otherwise "U+2E8C". Remembered per scalar,
    /// font and size, because the sheet asks on every redraw.
    public static func display(_ scalar: Unicode.Scalar, in font: CTFont) -> String {
        let key = Key(scalar: scalar, font: CTFontCopyPostScriptName(font) as String, size: CTFontGetSize(font))
        let drawable = cache.withLock { $0[key] } ?? {
            let result = canDraw(scalar, in: font)
            cache.withLock { $0[key] = result }
            return result
        }()
        return drawable ? String(scalar) : String(format: "U+%04X", scalar.value)
    }

    public static func canDraw(_ scalar: Unicode.Scalar, in font: CTFont) -> Bool {
        let text = String(scalar)
        let units = Array(text.utf16)
        let used = CTFontCreateForString(font, text as CFString, CFRange(location: 0, length: units.count))
        if (CTFontCopyPostScriptName(used) as String).contains("LastResort") { return false }
        var glyphs = [CGGlyph](repeating: 0, count: units.count)
        // For a surrogate pair Core Text puts the glyph in the first slot and leaves the
        // second 0, so only the first slot and the return value say anything.
        return CTFontGetGlyphsForCharacters(used, units, &glyphs, units.count) && glyphs[0] != 0
    }
}
