/// The five tone colours of the Flutter reader (`AppColors.toneColor`): deeper shades on
/// light and sepia pages, lighter ones on dark and black. Tone 5 is the neutral tone.
public enum ToneColors {
    public static func color(tone: Int, onDarkPage dark: Bool) -> SRGBColor? {
        switch tone {
        case 1: SRGBColor(rgb: dark ? 0xFF7878 : 0xBD3038)
        case 2: SRGBColor(rgb: dark ? 0xFFD65A : 0x8A6A00)
        case 3: SRGBColor(rgb: dark ? 0x74D68A : 0x287C3E)
        case 4: SRGBColor(rgb: dark ? 0x7DB5FF : 0x2864BC)
        case 5: SRGBColor(rgb: dark ? 0xAAAAAE : 0x68686C)
        default: nil
        }
    }
}
