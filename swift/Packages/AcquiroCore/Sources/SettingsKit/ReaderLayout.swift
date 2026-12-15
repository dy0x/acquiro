/// The window's horizontal size class. The app maps SwiftUI's size class to this, never
/// the device.
public enum WidthClass: Sendable {
    case compact, regular
}

/// How the reader arranges a page for the window it is in.
public struct ReaderLayout: Equatable, Sendable {
    public enum Verses: Equatable, Sendable {
        /// The English sits under each verse's Chinese, as on the iPhone.
        case stacked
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

    public let verses: Verses
    /// The widest each text column may be, in whole points, centred on the page and never
    /// wider than the window; nil fills the page.
    public let columnCap: Double?
    public let definition: Definition

    /// `fontScale` is the Dynamic Type multiplier on the chosen text size.
    public init(width: WidthClass, windowWidth: Double, mode: ReadingMode, showEnglish: Bool,
                textSize: TextSize, fontScale: Double = 1) {
        verses = .stacked
        guard width == .regular, windowWidth >= Self.regularWidthThreshold else {
            columnCap = nil
            definition = .bottomSheet
            return
        }
        let readable = (Self.columnEms * ChineseLine.basePointSize(textSize) * fontScale).rounded()
        columnCap = min(readable, windowWidth)
        definition = .trailingPanel
    }
}
