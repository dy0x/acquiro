/// A sentence in the language being studied and its English translation.
public struct ExampleSentence: Sendable, Hashable {
    public let source: String
    public let english: String

    public init(source: String, english: String) {
        self.source = source
        self.english = english
    }
}

public enum ExampleSentences {
    /// The most examples shown.
    public static let limit = 3

    /// Port of Flutter's `parseExampleSentences`. Reads `Source:` lines, each followed by an
    /// `English:` line, and keeps up to three complete pairs. An `English:` line with no pending
    /// `Source:` is ignored; a `Source:` replaces an earlier one that had no `English:`. A pair
    /// is dropped when either side is empty, when its source repeats an earlier pair's source,
    /// or when its source is only the selected word. That comparison ignores whitespace and the
    /// punctuation `。，！？.!?`, so a model that echoes the word back as its "sentence" gets no
    /// credit. The labels are case-sensitive, as in Flutter.
    public static func parse(_ text: String, selectedWord: String? = nil) -> [ExampleSentence] {
        let selected = selectedWord.map { strippedForComparison(Units($0)) }
        var pairs: [(source: Units, english: Units)] = []
        var source: Units?
        for rawLine in Units(text).split(separator: 0x0A, omittingEmptySubsequences: false) {
            let line = Dart.trim(Array(rawLine))
            if Dart.hasPrefix(line, sourceLabel) {
                source = Dart.trim(Array(line[sourceLabel.count...]))
            } else if Dart.hasPrefix(line, englishLabel), let pending = source {
                let english = Dart.trim(Array(line[englishLabel.count...]))
                if !pending.isEmpty, !english.isEmpty,
                   selected == nil || strippedForComparison(pending) != selected,
                   !pairs.contains(where: { $0.source == pending }) {
                    pairs.append((pending, english))
                    if pairs.count == limit { break }
                }
                source = nil
            }
        }
        return pairs.map { ExampleSentence(source: String(units: $0.source), english: String(units: $0.english)) }
    }

    private static let sourceLabel = Units("Source:")
    private static let englishLabel = Units("English:")

    /// `replaceAll(RegExp(r'[\s。，！？.!?]'), '')`.
    private static func strippedForComparison(_ units: Units) -> Units {
        units.filter { unit in
            switch unit {
            case 0x3002, 0xFF0C, 0xFF01, 0xFF1F, 0x2E, 0x21, 0x3F: false
            default: !Dart.isRegexWhitespace(unit)
            }
        }
    }
}
