public enum ToneColors {
    public static func color(tone: Int, onDarkPage dark: Bool) -> SRGBColor? {
        switch tone {
        case 1: SRGBColor(rgb: dark ? 0xFF7878 : 0xBD3038)
        case 2: SRGBColor(rgb: dark ? 0xFFD65A : 0x866700)
        case 3: SRGBColor(rgb: dark ? 0x74D68A : 0x287A3D)
        case 4: SRGBColor(rgb: dark ? 0x7DB5FF : 0x2864BC)
        case 5: SRGBColor(rgb: dark ? 0xAAAAAE : 0x68686C)
        default: nil
        }
    }
}
