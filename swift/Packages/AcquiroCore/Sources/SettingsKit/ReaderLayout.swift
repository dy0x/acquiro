/// The window's horizontal size class. The app maps SwiftUI's size class to this, never
/// the device.
public enum WidthClass: Sendable {
    case compact, regular
}

/// How the reader arranges a page for the window it is in. Compact width, including a
/// regular-width window narrower than `regularWidthThreshold`, is the iPhone reader: the
/// English under each verse, the page full width and the definition in a bottom sheet.
/// Regular width centres capped text columns and puts the definition beside the page.
public struct ReaderLayout: Equatable, Sendable {
    public enum Verses: Equatable, Sendable {
        /// The English sits under each verse's Chinese, as on the iPhone.
        case stacked
        /// Each verse is one row, Chinese leading and English trailing, each column capped.
        case sideBySide
    }

    public enum Definition: Equatable, Sendable {
        case bottomSheet
        /// Beside the page, which stays visible.
        case trailingPanel
    }

    /// A column holds this many Chinese characters at the chosen size, counting the verse
    /// number beside it, about 33 characters of text a line.
    public static let columnEms = 36.0
    /// A regular-width window narrower than this, such as half of a 13-inch iPad in
    /// landscape, is laid out as compact width.
    public static let regularWidthThreshold = 700.0
    /// The space between the Chinese and English columns of side-by-side verses.
    public static let columnGap = 24.0
    /// The width of the trailing definition panel. The reader keeps the rest of the window.
    public static let definitionPanelWidth = 360.0

    /// How a host shows the word definition in a window: beside the page at regular width,
    /// otherwise a bottom sheet. Listen, which has no reading layout, asks for this alone.
    public static func definition(width: WidthClass, windowWidth: Double) -> Definition {
        isRegular(width, windowWidth) ? .trailingPanel : .bottomSheet
    }

    private static func isRegular(_ width: WidthClass, _ windowWidth: Double) -> Bool {
        width == .regular && windowWidth >= regularWidthThreshold
    }

    public let verses: Verses
    /// The widest each text column may be, in whole points, centred on the page and never
    /// wider than the window; nil fills the page.
    public let columnCap: Double?
    public let definition: Definition

    /// The widest a page's rows may be, centred: one column, or for side-by-side verses both
    /// columns and the gap between them; nil fills the page.
    public var rowCap: Double? {
        guard let columnCap else { return nil }
        return verses == .sideBySide ? columnCap * 2 + Self.columnGap : columnCap
    }

    /// `windowWidth` is the width in points the reader has. `fontScale` is the Dynamic Type
    /// multiplier on the chosen text size.
    public init(width: WidthClass, windowWidth: Double, mode: ReadingMode, showEnglish: Bool,
                textSize: TextSize, fontScale: Double = 1) {
        guard Self.isRegular(width, windowWidth) else {
            verses = .stacked
            columnCap = nil
            definition = .bottomSheet
            return
        }
        let readable = (Self.columnEms * ChineseLine.basePointSize(textSize) * fontScale).rounded()
        definition = Self.definition(width: width, windowWidth: windowWidth)
        if mode == .verse, showEnglish {
            verses = .sideBySide
            columnCap = min(readable, ((windowWidth - Self.columnGap) / 2).rounded(.down))
        } else {
            verses = .stacked
            columnCap = min(readable, windowWidth)
        }
    }
}
