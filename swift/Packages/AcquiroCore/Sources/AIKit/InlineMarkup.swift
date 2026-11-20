/// A run of text that is either plain or bold.
public struct InlineSegment: Sendable, Hashable {
    public enum Style: Sendable, Hashable {
        case plain
        case bold
    }

    public let text: String
    public let style: Style

    public init(_ text: String, style: Style) {
        self.text = text
        self.style = style
    }
}

/// The only inline Markdown the word panel shows: `**bold**`. Models add it to answers even
/// when told not to. The UI renders the segments, so no Markdown parser is involved.
public enum InlineMarkup {
    /// Splits `text` into plain and bold segments, in order, with the markers removed.
    ///
    /// This is Flutter's `RegExp(r'\*\*(.+?)\*\*', dotAll: true)` over the text: a bold run is
    /// the shortest span of at least one character between two `**`, and it may contain newlines.
    /// Markers that find no partner stay in the text as plain characters, so `**` alone shows
    /// as `**` and `****` is not an empty bold run. Empty input gives no segments (Flutter gives
    /// one empty span, which draws nothing).
    public static func segments(in text: String) -> [InlineSegment] {
        let units = Units(text)
        let count = units.count
        var segments: [InlineSegment] = []
        var cursor = 0
        var index = 0
        while index + 1 < count {
            guard units[index] == star, units[index + 1] == star else { index += 1; continue }
            // The closing marker must leave at least one character of content. If this opener
            // finds no closer, a later one would not either, so the scan can stop.
            var close = index + 3
            while close + 1 < count, !(units[close] == star && units[close + 1] == star) { close += 1 }
            guard close + 1 < count else { break }
            if index > cursor { segments.append(InlineSegment(String(units: units[cursor..<index]), style: .plain)) }
            segments.append(InlineSegment(String(units: units[(index + 2)..<close]), style: .bold))
            cursor = close + 2
            index = cursor
        }
        if cursor < count { segments.append(InlineSegment(String(units: units[cursor...]), style: .plain)) }
        return segments
    }

    private static let star: UInt16 = 0x2A
}
