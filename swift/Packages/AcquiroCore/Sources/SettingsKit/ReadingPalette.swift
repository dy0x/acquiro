/// An opaque sRGB colour. Components are normalized to 0...1.
public struct SRGBColor: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public init(rgb: UInt32) {
        red = Double((rgb >> 16) & 255) / 255
        green = Double((rgb >> 8) & 255) / 255
        blue = Double(rgb & 255) / 255
    }
}

public struct ReadingPalette: Equatable, Sendable {
    public let background: SRGBColor
    public let surface: SRGBColor
    public let text: SRGBColor
    public let muted: SRGBColor
    public let verseNumber: SRGBColor
    public let divider: SRGBColor
    public let highlight: SRGBColor
    public let border: SRGBColor
    public let frequencyBible: SRGBColor
    public let frequencyCorpus: SRGBColor
    public let accent: SRGBColor
}

extension ReadingTheme {
    /// System has no fixed palette. Resolve the device appearance in the app first.
    public func palette(accent: ReaderAccent = .teal) -> ReadingPalette? {
        switch self {
        case .system: return nil
        case .light:
            return ReadingPalette(
                background: SRGBColor(rgb: 0xFFFFFF),
                surface: SRGBColor(rgb: 0xFFFFFF),
                text: SRGBColor(rgb: 0x1C1C1E),
                muted: SRGBColor(rgb: 0x68686D),
                verseNumber: SRGBColor(rgb: 0x68686D),
                divider: SRGBColor(rgb: 0xF2F2F7),
                highlight: SRGBColor(rgb: 0xEEF0F5),
                border: SRGBColor(rgb: 0xE5E5EA),
                frequencyBible: SRGBColor(rgb: 0x9B7D2F),
                frequencyCorpus: SRGBColor(rgb: 0x2F6F9B),
                accent: accentColor(accent))
        case .sepia:
            return ReadingPalette(
                background: SRGBColor(rgb: 0xF5EDD6),
                surface: SRGBColor(rgb: 0xEFE4C5),
                text: SRGBColor(rgb: 0x2C1A0E),
                muted: SRGBColor(rgb: 0x70583E),
                verseNumber: SRGBColor(rgb: 0x70583E),
                divider: SRGBColor(rgb: 0xE3D5B5),
                highlight: SRGBColor(rgb: 0xE8D9A8),
                border: SRGBColor(rgb: 0xD9C89A),
                frequencyBible: SRGBColor(rgb: 0x8E6B21),
                frequencyCorpus: SRGBColor(rgb: 0x2F6880),
                accent: accentColor(accent))
        case .dark:
            return ReadingPalette(
                background: SRGBColor(rgb: 0x0E0E10),
                surface: SRGBColor(rgb: 0x1C1C1E),
                text: SRGBColor(rgb: 0xECECF0),
                muted: SRGBColor(rgb: 0x99999E),
                verseNumber: SRGBColor(rgb: 0x99999E),
                divider: SRGBColor(rgb: 0x2C2C2E),
                highlight: SRGBColor(rgb: 0x2C2C3A),
                border: SRGBColor(rgb: 0x2C2C2E),
                frequencyBible: SRGBColor(rgb: 0xE0B84F),
                frequencyCorpus: SRGBColor(rgb: 0x6DB7E8),
                accent: accentColor(accent))
        case .black:
            return ReadingPalette(
                background: SRGBColor(rgb: 0x000000),
                surface: SRGBColor(rgb: 0x0A0A0A),
                text: SRGBColor(rgb: 0xECECF0),
                muted: SRGBColor(rgb: 0x99999E),
                verseNumber: SRGBColor(rgb: 0x99999E),
                divider: SRGBColor(rgb: 0x1C1C1E),
                highlight: SRGBColor(rgb: 0x1A1A2E),
                border: SRGBColor(rgb: 0x1C1C1E),
                frequencyBible: SRGBColor(rgb: 0xE0B84F),
                frequencyCorpus: SRGBColor(rgb: 0x6DB7E8),
                accent: accentColor(accent))
        }
    }
    private func accentColor(_ accent: ReaderAccent) -> SRGBColor {
        let dark = self == .dark || self == .black
        let sepia = self == .sepia
        let rgb: UInt32
        switch accent {
        case .ink: rgb = dark ? 0xECECF0 : sepia ? 0x2C1A0E : 0x1C1C1E
        case .plum: rgb = dark ? 0xD6A2C8 : sepia ? 0x74355F : 0x7A3E6E
        case .teal: rgb = dark ? 0x7CC6CC : sepia ? 0x155E65 : 0x16676F
        case .umber: rgb = dark ? 0xE1A57E : sepia ? 0x7C3F20 : 0x8A4A28
        case .slate: rgb = dark ? 0xAEB8CC : sepia ? 0x454C5C : 0x4A5468
        }
        return SRGBColor(rgb: rgb)
    }
}
