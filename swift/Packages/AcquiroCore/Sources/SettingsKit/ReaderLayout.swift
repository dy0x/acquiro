/// Which text leads in side-by-side verses at regular width.
public enum VerseOrder: String, Codable, CaseIterable, Sendable { case englishFirst, chineseFirst }
/// Which edge the definition panel sits on at regular width, in the reader and Listen.
public enum DictionarySide: String, Codable, CaseIterable, Sendable { case left, right }

/// The window's horizontal size class. The app maps SwiftUI's size class to this, never
/// the device.
public enum WidthClass: Sendable {
    case compact, regular
}

/// How the reader arranges a page. Regular width is decided once for the window, from its size
/// class and its whole width, by `definition(width:availableWidth:panelOpen:)`; the reader and the
/// definition presenter both follow that one answer. Compact width, including a regular-width
/// window narrower than `regularWidthThreshold`, is the iPhone reader: the English under each
/// verse, the page full width and the definition in a bottom sheet. Regular width centres capped
/// text columns and puts the definition in a panel at the chosen edge, with side-by-side verses in
/// the chosen order: by default English | Chinese | definition, so the Chinese is next to it.
///
/// Worked values at the default text size of 20, where a Chinese em is 22 points, with the panel
/// closed and then open (360 points narrower):
/// - 11-inch iPad, 834 × 1194: portrait, two 405-point columns filling 834, then 474 points, too
///   narrow for two columns, so one stacked 474-point column; landscape, two 528-point columns
///   (1080 with the gap) with 57-point margins, then two 405-point columns.
/// - 13-inch iPad, 1024 × 1366: portrait, two 500-point columns filling 1024, then two 320-point
///   columns; landscape, two 528-point columns centred with 143-point margins, then two 491-point
///   columns.
///
/// While a Listen session records at regular width, the live transcript can show as a column
/// beside the reader (`recording(...)`), on the side away from the definition panel. The reader then lays out for the width the column and
/// the panel leave it, so side-by-side verses stack when that is too narrow. On an iPad Air's
/// 1180-point landscape window the reader keeps 860 points beside the column, still side by side,
/// and 500 with the panel open too, stacked. The column needs a 988-point window at text size 20,
/// so an 11-inch iPad in portrait (834) shows the island instead.
public struct ReaderLayout: Equatable, Sendable {
    public enum Verses: Equatable, Sendable {
        /// The English sits under each verse's Chinese, as on the iPhone.
        case stacked
        /// Each verse is one row, Chinese leading and English trailing, each column capped.
        case sideBySide
    }

    public enum Definition: Equatable, Sendable {
        case bottomSheet
        /// Beside the page, which stays visible, on the side the reader chose.
        case sidePanel
    }

    /// One column of a page at regular width, as `columns(dictionary:)` orders them.
    public enum Column: Equatable, Sendable {
        /// The Chinese, with the English under each verse when the verses are stacked.
        case chinese
        /// The English of side-by-side verses.
        case english
        case definition
    }

    /// A single column holds this many Chinese characters at the chosen size, counting the verse
    /// number beside it, about 33 characters of text a line.
    public static let columnEms = 36.0
    /// Each side-by-side column holds this many Chinese ems: about 22 characters of Chinese, and
    /// about 65 characters a line of the English at its default 16 points. At text size 20 the
    /// pair is 1080 points, so it stays centred with margins in a 13-inch iPad's landscape window.
    public static let sideBySideColumnEms = 24.0
    /// Side-by-side columns narrower than this many Chinese ems give way to one stacked column.
    public static let minimumSideBySideColumnEms = 14.0
    /// A regular-width window narrower than this, such as half of a 13-inch iPad in
    /// landscape, is laid out as compact width.
    public static let regularWidthThreshold = 700.0
    /// The space between the Chinese and English columns of side-by-side verses.
    public static let columnGap = 24.0
    /// The width of the trailing definition panel. The reader keeps the rest of the window.
    public static let definitionPanelWidth = 360.0
    /// The width of the live transcript column beside the reader while recording.
    public static let transcriptColumnWidth = 320.0
    /// The transcript column shows only where the reader would keep this many Chinese ems beside
    /// it and the definition panel: the narrowest side-by-side column.
    public static let minimumReaderEms = minimumSideBySideColumnEms

    /// How a host shows the word definition, which is also whether the window is regular width.
    /// `availableWidth` is the host's measured content width, which the open panel narrows, so
    /// the panel is counted back to give the whole window and opening it never turns it back into
    /// a sheet. Unmeasured (nil), the size class alone decides, so a full-screen iPad starts with
    /// the panel rather than switching from a sheet on its first frame.
    public static func definition(width: WidthClass, availableWidth: Double?, panelOpen: Bool) -> Definition {
        guard width == .regular else { return .bottomSheet }
        guard let availableWidth else { return .sidePanel }
        let window = availableWidth + (panelOpen ? definitionPanelWidth : 0)
        return window >= regularWidthThreshold ? .sidePanel : .bottomSheet
    }

    /// Where a Listen session's controls show while recording.
    public enum Recording: Equatable, Sendable {
        /// The bar above the tab bar, as on the iPhone.
        case bottomAccessory
        /// A compact floating island. `offersColumn` when the transcript column fits beside the reader.
        case island(offersColumn: Bool)
        /// The live transcript beside the reader, with the controls at its top.
        case transcriptColumn
    }

    /// Where the recording controls show. `windowWidth` is the whole window, nil before it is
    /// measured; `onReader` whether the Bible reader is on screen, the only screen with the
    /// column; `columnWanted` the reader's choice to show it. The column shows only where the
    /// reader keeps its minimum beside both the column and the definition panel, so opening a
    /// word never moves the column.
    public static func recording(width: WidthClass, windowWidth: Double?, onReader: Bool,
                                 columnWanted: Bool, textSize: TextSize, fontScale: Double = 1) -> Recording {
        guard definition(width: width, availableWidth: windowWidth, panelOpen: false) == .sidePanel else {
            return .bottomAccessory
        }
        guard onReader else { return .island(offersColumn: false) }
        let em = ChineseLine.basePointSize(textSize) * fontScale
        let reader = windowWidth.map { $0 - definitionPanelWidth - transcriptColumnWidth }
        guard reader ?? .infinity >= (minimumReaderEms * em).rounded() else { return .island(offersColumn: false) }
        return columnWanted ? .transcriptColumn : .island(offersColumn: true)
    }

    /// The transcript column sits on the side away from the definition panel, so the panel stays
    /// beside the text it was placed next to.
    public static func transcriptColumnSide(dictionary: DictionarySide) -> DictionarySide {
        dictionary == .left ? .right : .left
    }

    public let verses: Verses
    /// The widest each text column may be, in whole points, centred on the page and never
    /// wider than the width the reader has; nil fills the page.
    public let columnCap: Double?
    /// The texts of a row from left to right: the Chinese alone when the verses are stacked, or
    /// both in the chosen order for side-by-side verses.
    public let textColumns: [Column]

    /// The page's columns from left to right. The definition sits at the chosen edge when it is a
    /// side panel, never between the two texts; a bottom sheet is not a column.
    public func columns(dictionary: DictionarySide) -> [Column] {
        guard definition == .sidePanel else { return textColumns }
        return dictionary == .left ? [.definition] + textColumns : textColumns + [.definition]
    }

    private let definition: Definition

    /// The widest a page's rows may be, centred: one column, or for side-by-side verses both
    /// columns and the gap between them; nil fills the page.
    public var rowCap: Double? {
        guard let columnCap else { return nil }
        return verses == .sideBySide ? columnCap * 2 + Self.columnGap : columnCap
    }

    /// `definition` is the window's answer from `definition(width:availableWidth:panelOpen:)`: the
    /// trailing panel means regular width. `availableWidth` is the width in points the reader
    /// actually has, nil before it is measured. `fontScale` is the Dynamic Type multiplier on the
    /// chosen text size.
    public init(definition: Definition, availableWidth: Double?, mode: ReadingMode, showEnglish: Bool,
                textSize: TextSize, fontScale: Double = 1, verseOrder: VerseOrder = .englishFirst) {
        self.definition = definition
        guard definition == .sidePanel else {
            verses = .stacked
            columnCap = nil
            textColumns = [.chinese]
            return
        }
        let em = ChineseLine.basePointSize(textSize) * fontScale
        let available = availableWidth ?? .infinity
        let shared = ((available - Self.columnGap) / 2).rounded(.down)
        if mode == .verse, showEnglish, shared >= (Self.minimumSideBySideColumnEms * em).rounded() {
            verses = .sideBySide
            columnCap = min((Self.sideBySideColumnEms * em).rounded(), shared)
            textColumns = verseOrder == .englishFirst ? [.english, .chinese] : [.chinese, .english]
        } else {
            verses = .stacked
            columnCap = min((Self.columnEms * em).rounded(), available)
            textColumns = [.chinese]
        }
    }
}
