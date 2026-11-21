import SettingsKit
import SwiftUI
import UIKit

/// The reading theme resolved to SwiftUI colours. System uses the platform's semantic
/// colours so it follows light, dark and increased contrast; the fixed themes paint
/// SettingsKit's palettes.
struct ReaderColors {
    var background: Color
    var surface: Color
    var text: Color
    var muted: Color
    var verseNumber: Color
    var divider: Color
    var highlight: Color
    var border: Color
    var accent: Color
    /// The selected-chapter and selected-word fill; see `AccentWash`.
    var accentWash: Color { Color(uiAccentWash) }
    /// UIKit form of `accentWash`, for the TextKit-backed verse view.
    var uiAccentWash: UIColor
    /// The wash behind a search match in the reader; see `SearchHighlight`.
    var searchHighlight: Color { Color(SearchHighlight.color(onDarkPage: isDark)) }
    var isDark: Bool
    /// UIKit form of `text`, for the TextKit-backed verse view.
    var uiText: UIColor
    /// Whether the theme has its own background that sheets and lists should paint.
    var paintsBackground: Bool

    /// `increasedContrast` strengthens the fixed palettes' secondary text and lines;
    /// System's semantic colours already follow the setting.
    init(theme: ReadingTheme, accent: ReaderAccent, scheme: ColorScheme, increasedContrast: Bool = false) {
        if let palette = theme.palette(accent: accent) {
            background = Color(palette.background)
            surface = Color(palette.surface)
            text = Color(palette.text)
            muted = Color(palette.muted)
            verseNumber = Color(palette.verseNumber)
            divider = Color(palette.divider)
            highlight = Color(palette.highlight)
            border = Color(palette.border)
            self.accent = Color(palette.accent)
            uiAccentWash = UIColor(theme.accentWash(accent)!)
            uiText = UIColor(palette.text)
            paintsBackground = true
            isDark = theme.colorScheme == .dark
            if increasedContrast {
                muted = muted.mix(with: text, by: 0.45)
                verseNumber = verseNumber.mix(with: text, by: 0.45)
                divider = divider.mix(with: text, by: 0.25)
                border = border.mix(with: text, by: 0.35)
            }
        } else {
            let referenceTheme: ReadingTheme = scheme == .dark ? .dark : .light
            let reference = referenceTheme.palette(accent: accent)!
            background = Color(uiColor: .systemBackground)
            surface = Color(uiColor: .secondarySystemBackground)
            text = Color(uiColor: .label)
            muted = Color(uiColor: .secondaryLabel)
            verseNumber = Color(uiColor: .secondaryLabel)
            divider = Color(uiColor: .separator)
            highlight = Color(uiColor: .tertiarySystemFill)
            border = Color(uiColor: .separator)
            self.accent = Color(reference.accent)
            uiAccentWash = UIColor(referenceTheme.accentWash(accent)!)
            uiText = .label
            paintsBackground = false
            isDark = scheme == .dark
        }
    }
}

extension ReadingTheme {
    /// Fixed themes pin the appearance so system controls match the page; System follows the device.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light, .sepia: .light
        case .dark, .black: .dark
        }
    }
}

extension Color {
    init(_ color: SRGBColor) { self.init(.sRGB, red: color.red, green: color.green, blue: color.blue) }
}

extension UIColor {
    convenience init(_ color: SRGBColor) {
        self.init(red: color.red, green: color.green, blue: color.blue, alpha: 1)
    }

    convenience init(_ wash: AccentWash) {
        self.init(red: wash.color.red, green: wash.color.green, blue: wash.color.blue, alpha: wash.opacity)
    }
}

extension EnvironmentValues {
    @Entry var readerColors = ReaderColors(theme: .system, accent: .teal, scheme: .light)
    @Entry var readerSettings = ReaderSettings()
}

/// Resolves the theme for the current appearance and hands it to everything below.
struct ReaderTheming: ViewModifier {
    let settings: ReaderSettings
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.legibilityWeight) private var legibilityWeight

    func body(content: Content) -> some View {
        let colors = ReaderColors(theme: settings.theme, accent: settings.accent, scheme: scheme,
                                  increasedContrast: contrast == .increased)
        content
            .environment(\.readerColors, colors)
            .environment(\.readerTypeface, ReaderTypeface(font: settings.font, bold: legibilityWeight == .bold))
            .environment(\.readerSettings, settings)
            .tint(colors.accent)
    }
}

extension View {
    /// Paints the theme's page colour behind a screen, and behind a list's rows.
    func readerBackground(_ colors: ReaderColors) -> some View {
        background(colors.background.ignoresSafeArea())
    }
}

/// Text sizes in the reader follow both the reader's own size setting and Dynamic Type:
/// a setting's points are the size at the default content size, scaled like body text.
struct ReaderMetrics {
    let dynamicTypeSize: DynamicTypeSize

    func scaled(_ points: Double, relativeTo style: UIFont.TextStyle = .body) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
        return UIFontMetrics(forTextStyle: style).scaledValue(for: points, compatibleWith: traits)
    }
}
