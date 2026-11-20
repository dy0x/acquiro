import SwiftUI

extension AttributedString {
    /// `text` with a background behind each range. Ranges are UTF-16 offsets in order, as
    /// `SearchHit.ranges` and `SearchMatchScope` give them; they never split a surrogate pair.
    init(_ text: String, highlighting ranges: [Range<Int>], with color: Color, matchFont: Font? = nil) {
        guard !ranges.isEmpty else { self.init(text); return }
        let length = text.utf16.count
        func index(_ offset: Int) -> String.Index { String.Index(utf16Offset: offset, in: text) }
        var result = AttributedString()
        var cursor = 0
        for range in ranges where range.lowerBound >= cursor && range.upperBound <= length {
            if range.lowerBound > cursor { result += AttributedString(String(text[index(cursor)..<index(range.lowerBound)])) }
            var match = AttributedString(String(text[index(range.lowerBound)..<index(range.upperBound)]))
            match.backgroundColor = color
            if let matchFont { match.font = matchFont }
            result += match
            cursor = range.upperBound
        }
        if cursor < length { result += AttributedString(String(text[index(cursor)...])) }
        self = result
    }
}
