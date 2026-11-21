/// The reader's accent: the passage title, selected chapters, active controls, and the
/// selected word's wash and underline.
///
/// Raw values are the stored and Flutter-imported names. The first five are Flutter's own
/// and keep their exact colours; the rest are Swift-only. A name this build does not know
/// (say, after a downgrade) reads as the default accent and is not written back.
///
/// The colour rule. An accent has two shades per page kind (light, sepia, dark/black):
/// - `text` is what the reader paints: title, chapter numbers, control glyphs, and the
///   selected word's underline. It reaches 4.5:1 on the page, the surface and the accent
///   wash drawn over the page (the divider colour is not a background it is drawn on), including the large passage title, so no
///   large-text exception is used.
/// - `swatch` is how the picker shows the choice. Classic and standard accents show their
///   text shade. A pastel always shows the pastel itself.
/// - The wash behind the selected word and chapter is `AccentWash`.
///
/// So a pastel is its own text colour on dark and black pages, where it reads well, and on
/// light and sepia pages the text is a deepened, softer shade of the same hue: a pure pastel
/// on white is unreadable. SettingsKitTests enforce every part of this for every accent.
public enum ReaderAccent: String, CaseIterable, Sendable {
    case ink, plum, teal, umber, slate
    case red, orange, gold, green, blue, indigo, violet, pink
    case rose, peach, butter, mint, sky, periwinkle, lavender, lilac

    public enum Family: CaseIterable, Sendable { case classic, standard, pastel }

    public var family: Family {
        switch self {
        case .ink, .plum, .teal, .umber, .slate: .classic
        case .red, .orange, .gold, .green, .blue, .indigo, .violet, .pink: .standard
        case .rose, .peach, .butter, .mint, .sky, .periwinkle, .lavender, .lilac: .pastel
        }
    }

    public static func members(of family: Family) -> [ReaderAccent] {
        allCases.filter { $0.family == family }
    }
}

public struct AccentShades: Equatable, Sendable {
    /// Text, glyphs, lines and washes on the page.
    public let text: SRGBColor
    /// The picker chip.
    public let swatch: SRGBColor
}

extension ReaderAccent {
    /// `sepia` is ignored on dark pages; dark and black share their shades.
    func shades(onDarkPage dark: Bool, sepia: Bool) -> AccentShades {
        let (light, sepiaText, darkText) = table
        let text = SRGBColor(rgb: dark ? darkText : sepia ? sepiaText : light)
        // A pastel's dark-page shade is the pastel itself.
        return AccentShades(text: text, swatch: family == .pastel ? SRGBColor(rgb: darkText) : text)
    }

    /// Text shades on light, sepia and dark/black pages. Standard and deepened pastel shades
    /// were found in OKLCH as the lightest tone of their hue reaching 4.7:1 on the page's
    /// darkest text surface; dark-page shades are mid-light (standard) or pastel.
    private var table: (UInt32, UInt32, UInt32) {
        switch self {
        // Flutter's accents, unchanged. Ink is each page's own text colour.
        case .ink: (0x1C1C1E, 0x2C1A0E, 0xECECF0)
        case .plum: (0x7A3E6E, 0x74355F, 0xD6A2C8)
        case .teal: (0x16676F, 0x155E65, 0x7CC6CC)
        case .umber: (0x8A4A28, 0x7C3F20, 0xE1A57E)
        case .slate: (0x4A5468, 0x454C5C, 0xAEB8CC)
        // Standard.
        case .red: (0xC32A28, 0xB4151A, 0xEE7469)
        case .orange: (0xAB4B01, 0x964102, 0xF69560)
        case .gold: (0x876204, 0x765504, 0xEBBC63)
        case .green: (0x03782E, 0x046928, 0x7ED18B)
        case .blue: (0x0C69BB, 0x015BA6, 0x74B2F8)
        case .indigo: (0x575DC6, 0x4B4EB6, 0x919CF4)
        case .violet: (0x814EBE, 0x7340AE, 0xBB95F2)
        case .pink: (0xB83173, 0xA82067, 0xF082AF)
        // Pastel. Peach and butter deepen towards tan and olive, so they stay apart from
        // umber and gold on light pages.
        case .rose: (0x9C525F, 0x8D4351, 0xFFC2C9)
        case .peach: (0x8B5F37, 0x7C5129, 0xFCC8A6)
        case .butter: (0x706A38, 0x625B2A, 0xE3D49C)
        case .mint: (0x227651, 0x0A6843, 0xA9E4C3)
        case .sky: (0x0F6F95, 0x026184, 0xA2DEFD)
        case .periwinkle: (0x5665A4, 0x495794, 0xC5D3FF)
        case .lavender: (0x725D9D, 0x644F8E, 0xDACBFF)
        case .lilac: (0x89568C, 0x7A487D, 0xEEC4F0)
        }
    }
}

/// The wash behind the selected word in the reader and lookup, and the selected chapter
/// chip: `color` painted at `opacity` over the page.
///
/// A pastel on a light or sepia page washes with the pastel itself, the colour its picker
/// chip shows. Every other accent, and a pastel on a dark or black page, washes with its
/// text shade, faint on light pages and stronger on dark ones.
///
/// The pastel opacities are the strongest that keep everything readable on the wash: each
/// tone colour keeps at least the contrast it had on the faintest-reading text-shade wash of
/// its page, and the accent text keeps 4.5:1. Sepia needs more than light because butter and
/// the search match's gold sit close on cream: below about 0.68 a selected butter word looks
/// like a search hit. SettingsKitTests check every accent on every page.
public struct AccentWash: Equatable, Sendable {
    public let color: SRGBColor
    public let opacity: Double
}

extension ReaderAccent {
    func wash(onDarkPage dark: Bool, sepia: Bool) -> AccentWash {
        let shades = shades(onDarkPage: dark, sepia: sepia)
        if family == .pastel && !dark {
            return AccentWash(color: shades.swatch, opacity: sepia ? 0.7 : 0.4)
        }
        return AccentWash(color: shades.text, opacity: dark ? 0.22 : 0.12)
    }
}

extension ReadingTheme {
    /// Dark and Black pages. System has no fixed answer and returns false.
    public var isDarkPage: Bool { self == .dark || self == .black }

    /// The accent's shades on this page, or nil for System (resolve the appearance first).
    public func accentShades(_ accent: ReaderAccent) -> AccentShades? {
        self == .system ? nil : accent.shades(onDarkPage: isDarkPage, sepia: self == .sepia)
    }

    /// The accent wash on this page, or nil for System (resolve the appearance first).
    public func accentWash(_ accent: ReaderAccent) -> AccentWash? {
        self == .system ? nil : accent.wash(onDarkPage: isDarkPage, sepia: self == .sepia)
    }

    /// The selected-word wash as it shows on this page.
    public func selectionWash(_ accent: ReaderAccent) -> SRGBColor? {
        guard let palette = palette(accent: accent), let wash = accentWash(accent) else { return nil }
        return wash.color.composited(opacity: wash.opacity, over: palette.background)
    }

    /// The accent text's lowest contrast on the surfaces it is drawn on: the page, surface
    /// and divider colours (sheet rows and grouped backgrounds use these), and its own wash.
    public func accentTextContrast(_ accent: ReaderAccent) -> Double? {
        guard let palette = palette(accent: accent), let wash = selectionWash(accent) else { return nil }
        return [palette.background, palette.surface, palette.divider, wash].map(palette.accent.contrast(with:)).min()
    }
}
