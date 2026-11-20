/// The wash behind a search match in the reader: Flutter's `searchHighlight`, a pale gold on
/// light pages and a deep one on dark pages. It is not the theme's `highlight`, so a match
/// stays distinct from other marks, and every reader text colour keeps 4.5:1 on it.
public enum SearchHighlight {
    public static func color(onDarkPage dark: Bool) -> SRGBColor {
        SRGBColor(rgb: dark ? 0x342B00 : 0xFFF4CC)
    }
}
