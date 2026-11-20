import Foundation

/// Pure colour measures used to keep reader colours readable: WCAG 2 contrast for text and
/// glyphs, and CIE76 ΔE for whether two marks look different.
extension SRGBColor {
    /// WCAG 2 relative luminance.
    public var luminance: Double {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// WCAG 2 contrast ratio, from 1 (same luminance) to 21 (black on white).
    public func contrast(with other: SRGBColor) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// This colour at `opacity` painted over `background`, as the screen shows it.
    public func composited(opacity: Double, over background: SRGBColor) -> SRGBColor {
        func mix(_ f: Double, _ b: Double) -> Double { f * opacity + b * (1 - opacity) }
        return SRGBColor(red: mix(red, background.red), green: mix(green, background.green),
                         blue: mix(blue, background.blue))
    }

    /// CIE76 colour difference (D65). About 2 is barely noticeable; 10 is plainly different.
    public func difference(from other: SRGBColor) -> Double {
        let a = lab, b = other.lab
        return ((a.l - b.l) * (a.l - b.l) + (a.a - b.a) * (a.a - b.a) + (a.b - b.b) * (a.b - b.b)).squareRoot()
    }

    private var lab: (l: Double, a: Double, b: Double) {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let r = linear(red), g = linear(green), b = linear(blue)
        let x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
        let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
        func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116 }
        return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)))
    }
}
