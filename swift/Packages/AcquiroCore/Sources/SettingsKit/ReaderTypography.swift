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
    /// The reader's size controls move in 2-point steps, as in the Flutter sheet.
    public static let step = 2.0
    public static let range = 14.0...32.0
}
