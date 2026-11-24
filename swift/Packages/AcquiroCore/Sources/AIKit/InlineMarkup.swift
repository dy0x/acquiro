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

public enum InlineMarkup {
    public static func segments(in text: String) -> [InlineSegment] {
        let units = Units(text)
        let count = units.count
        var segments: [InlineSegment] = []
        var cursor = 0
        var index = 0
        while index + 1 < count {
            guard units[index] == star, units[index + 1] == star else { index += 1; continue }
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
