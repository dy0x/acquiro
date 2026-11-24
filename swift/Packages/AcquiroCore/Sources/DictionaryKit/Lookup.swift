import Foundation

/// One tappable unit of reading text. Offsets are UTF-16.
public struct LookupToken: Equatable, Sendable {
    /// The token with any punctuation that follows it.
    public let range: Range<Int>
    /// The letters and digits only: what a tap must land on and what gets highlighted.
    public let wordRange: Range<Int>
    /// Nil for characters the dictionary does not know, and for leading punctuation.
    public let entry: DictionaryEntry?
}

public struct SegmentedText: Sendable {
    public let text: String
    public let tokens: [LookupToken]
    /// Han characters of known words, each with the syllable from its word's primary reading.
    /// Words whose reading cannot be aligned get none.
    public let pinyin: [PinyinAnnotation]

    public init(text: String, tokens: [LookupToken]) {
        self.text = text
        self.tokens = tokens
        let utf16 = text.utf16
        pinyin = tokens.flatMap { token -> [PinyinAnnotation] in
            guard let entry = token.entry else { return [] }
            let start = utf16.index(utf16.startIndex, offsetBy: token.range.lowerBound)
            let end = utf16.index(utf16.startIndex, offsetBy: token.range.upperBound)
            let part = String(text[start..<end])
            return ChinesePinyin.annotations(in: part, reading: entry.primary.reading, offset: token.range.lowerBound)
        }
    }

    /// The text of a UTF-16 range, such as a token's word.
    public func substring(_ range: Range<Int>) -> String {
        let utf16 = text.utf16
        let start = utf16.index(utf16.startIndex, offsetBy: range.lowerBound)
        let end = utf16.index(utf16.startIndex, offsetBy: range.upperBound)
        return String(text[start..<end])
    }
}

extension ChineseDictionary {
    public func segmented(_ text: String) throws -> SegmentedText {
        SegmentedText(text: text, tokens: try segments(in: text))
    }
}

public struct WordDefinition: Equatable, Sendable {
    public struct Alternative: Equatable, Sendable {
        /// "ANOTHER READING · fà", or "ANOTHER DICTIONARY ENTRY" when the reading is the same.
        public let heading: String
        public let glosses: [String]
    }

    public let reading: String
    public let glosses: [String]
    public let alternatives: [Alternative]
    /// One label per frequency source, such as "Bible #19" and "Daily life #1,896".
    public let frequencies: [String]
    /// The labels as one quiet line, "Bible #19 · Daily life #1,896"; empty without data.
    public var frequency: String { frequencies.joined(separator: " · ") }

    /// `inBible` is true for words tapped in a Bible verse, where 圣经 leads with its
    /// scriptural sense.
    public init(entry: DictionaryEntry, selectedText: String, inBible: Bool) {
        let primary = entry.primary
        reading = primary.reading
        let scripture = "(Christianity, Judaism) the holy scriptures"
        if inBible, selectedText == entry.term, ["圣经", "聖經"].contains(entry.term), primary.glosses.contains(scripture) {
            glosses = [scripture] + primary.glosses.filter { $0 != scripture }
        } else {
            glosses = primary.glosses
        }
        alternatives = entry.alternatives.map { sense in
            Alternative(
                heading: sense.reading.isEmpty || sense.reading == primary.reading
                    ? "ANOTHER DICTIONARY ENTRY" : "ANOTHER READING · \(sense.reading)",
                glosses: sense.glosses)
        }
        frequencies = entry.frequencies.map(Self.frequencyLabel)
    }

    private static func frequencyLabel(_ frequency: DictionaryFrequency) -> String {
        let source = frequency.source.trimmingCharacters(in: .whitespaces)
        let lower = source.lowercased()
        let label = lower.contains("blcu") ? "Daily life" : lower.contains("cuv") ? "Bible" : source.isEmpty ? "Frequency:" : source
        guard let rank = frequency.rank else { return "\(label) \(frequency.displayValue)" }
        return "\(label) #\(rank.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US"))))"
    }
}

extension DictionaryEntry {
    /// The quiet line under each character when a word has several: "shèng · holy", the
    /// reading and the first meaning.
    public var characterSummary: String {
        [primary.reading, primary.glosses.first ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The reading, every meaning, then each other reading as "fà: hair; …", one per line.
    public var standaloneLines: [String] {
        ([primary.reading] + primary.glosses + alternatives.map { "\($0.reading): \($0.glosses.joined(separator: "; "))" })
            .filter { !$0.isEmpty }
    }
}
