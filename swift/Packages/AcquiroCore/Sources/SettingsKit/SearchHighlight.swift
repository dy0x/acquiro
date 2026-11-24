public enum SearchHighlight {
    public static func color(onDarkPage dark: Bool) -> SRGBColor {
        SRGBColor(rgb: dark ? 0x342B00 : 0xFFF4CC)
    }
}
