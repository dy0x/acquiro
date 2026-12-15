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
    }

    public let verses: Verses
    /// The widest each text column may be, centred on the page; nil fills the page.
    public let columnCap: Double?
    public let definition: Definition

    /// `fontScale` is the Dynamic Type multiplier on the chosen text size.
    public init(width: WidthClass, windowWidth: Double, mode: ReadingMode, showEnglish: Bool,
                textSize: TextSize, fontScale: Double = 1) {
        verses = .stacked
        columnCap = nil
        definition = .bottomSheet
    }
}
