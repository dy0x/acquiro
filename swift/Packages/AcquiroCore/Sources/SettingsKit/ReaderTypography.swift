extension ReaderFont {
    /// The font files the app bundles from `assets/fonts` and lists under `UIAppFonts`.
    public static let bundledFontFiles = [
        "NotoSansSC-Regular.ttf", "NotoSansSC-Bold.ttf",
        "NotoSerifSC-Regular.ttf", "NotoSerifSC-Bold.ttf",
    ]

    /// The PostScript name to load for this choice, or nil for the system font.
    /// Each Noto family ships a regular and a bold face; Bold Text picks the bold one.
    public func postScriptName(bold: Bool) -> String? {
        guard let family = familyIdentifier else { return nil }
        return "\(family)-\(bold ? "Bold" : "Regular")"
    }
}

extension TextSize {
    public static let step = 2.0
    public static let range = 14.0...32.0
}

/// The Chinese line the reader, the definition sheet's passage and Listen share.
public enum ChineseLine {
    /// Chinese is set a tenth larger than the chosen size, before Dynamic Type scaling.
    public static func basePointSize(_ size: TextSize) -> Double { size.points * 1.1 }

    /// Pinyin above the characters needs the taller line.
    public static func height(pointSize: Double, showPinyin: Bool) -> Double { pointSize * (showPinyin ? 2.8 : 1.9) }
}
