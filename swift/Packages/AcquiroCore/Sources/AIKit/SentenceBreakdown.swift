/// One phrase of a verse with what it means and a note on it.
public struct SentenceBreakdownItem: Sendable, Hashable {
    public let segment: String
    public let meaning: String
    /// Empty when the model gave no note.
    public let explanation: String

    public init(segment: String, meaning: String, explanation: String) {
        self.segment = segment
        self.meaning = meaning
        self.explanation = explanation
    }

    /// `meaning` split for inline bold. The phrase itself is drawn as plain text.
    public var meaningSegments: [InlineSegment] { InlineMarkup.segments(in: meaning) }
    public var explanationSegments: [InlineSegment] { InlineMarkup.segments(in: explanation) }
}

public enum SentenceBreakdown {
    /// Port of Flutter's `parseSentenceBreakdown`. Tolerant of what models actually return:
    /// `Phrase:` or `Source phrase:` starts an item, `Meaning:` and `Grammar:` or `Explanation:`
    /// fill it, labels can share a line when separated by `;` or `；`, a label can stand alone with
    /// its text on the next lines, a `[source phrase]` tag or a blank line starts the next item
    /// after an explanation, a `Sentence breakdown:` heading is skipped, and one pair of straight
    /// or curly double quotes around a value is removed. Items with no phrase or no meaning
    /// are dropped. An empty result means nothing could be read, and the caller shows the raw text.
    ///
    /// Flutter's rules are kept, including these: labels are matched ignoring ASCII case only;
    /// splitting is on `\n` alone, so a lone `\r` does not end a line; a line with a `\r`,
    /// U+2028 or U+2029 after its label is not treated as a label line.
    public static func parse(_ text: String) -> [SentenceBreakdownItem] {
        // Flutter's rules first, so anything Flutter reads is read the same. Only when they find
        // nothing are commas treated as separators: the on-device model answers
        // `Phrase:…, Meaning:…, Grammar:…` on one line, which Flutter shows as raw text.
        let strict = parse(text, commasSeparate: false)
        return strict.isEmpty ? parse(text, commasSeparate: true) : strict
    }

    private static func parse(_ text: String, commasSeparate: Bool) -> [SentenceBreakdownItem] {
        var items: [SentenceBreakdownItem] = []
        var segment = Units()
        var meaning = Units()
        var explanation = Units()
        var field = Field.segment
        var boundary = false

        func clean(_ value: Units) -> String {
            var result = Dart.trim(value)
            if result.count > 1 {
                let first = result[0]
                let last = result[result.count - 1]
                if (first == 0x22 && last == 0x22) || (first == 0x201C && last == 0x201D) {
                    result = Dart.trim(Array(result[1..<(result.count - 1)]))
                }
            }
            return String(units: result)
        }

        func flush() {
            if !segment.isEmpty, !meaning.isEmpty {
                items.append(SentenceBreakdownItem(
                    segment: clean(segment), meaning: clean(meaning), explanation: clean(explanation)
                ))
            }
            segment = []
            meaning = []
            explanation = []
            field = .segment
        }

        for rawLine in splitInlineLabels(Units(text), commas: commasSeparate).split(separator: 0x0A, omittingEmptySubsequences: false) {
            let line = Dart.trim(Array(rawLine))
            if line.isEmpty {
                boundary = true
                continue
            }
            if isHeading(line) { continue }
            if let (label, rest) = labelLine(line) {
                switch label {
                case .phrase:
                    flush()
                    segment = rest
                case .meaning:
                    field = .meaning
                    meaning = rest
                case .explanation:
                    field = .explanation
                    explanation = rest
                }
                boundary = false
                continue
            }
            let source = removingSourcePhraseTag(line)
            if field == .explanation, !meaning.isEmpty, boundary || source != line {
                flush()
                segment = source
            } else if field == .explanation {
                explanation = Dart.trim(explanation + [0x20] + line)
            } else if field == .meaning {
                meaning = Dart.trim(meaning + [0x20] + line)
            } else {
                segment = Dart.trim(segment + [0x20] + source)
            }
            boundary = false
        }
        flush()
        return items
    }

    private enum Field { case segment, meaning, explanation }
    private enum Label { case phrase, meaning, explanation }

    // Longest spelling first is unnecessary: no spelling is a prefix of another before the colon.
    private static let labelSpellings: [(Units, Label)] = [
        (Units("Phrase"), .phrase),
        (Units("Source phrase"), .phrase),
        (Units("Meaning"), .meaning),
        (Units("Explanation"), .explanation),
        (Units("Grammar"), .explanation),
    ]

    /// Which label, if any, starts at `index`, and the index of its colon.
    private static func labelAt(_ index: Int, in units: Units) -> (Label, colon: Int)? {
        for (spelling, label) in labelSpellings where Dart.hasPrefixIgnoringCase(units, at: index, spelling) {
            let colon = index + spelling.count
            if colon < units.count, units[colon] == 0x3A { return (label, colon) }
        }
        return nil
    }

    /// `[;；]\s*(?=Label:)` becomes a line break, so inline labels each get their own line. With
    /// `commas` (the fallback in `parse`), `,` and `，` count too.
    private static func splitInlineLabels(_ units: Units, commas: Bool) -> Units {
        var result = Units()
        result.reserveCapacity(units.count)
        var index = 0
        while index < units.count {
            let unit = units[index]
            if unit == 0x3B || unit == 0xFF1B || (commas && (unit == 0x2C || unit == 0xFF0C)) {
                let next = Dart.regexWhitespaceEnd(units, from: index + 1)
                if labelAt(next, in: units) != nil {
                    result.append(0x0A)
                    index = next
                    continue
                }
            }
            result.append(unit)
            index += 1
        }
        return result
    }

    /// `^Sentence breakdown:?$`, ignoring case.
    private static func isHeading(_ line: Units) -> Bool {
        let heading = Units("Sentence breakdown")
        guard Dart.hasPrefixIgnoringCase(line, at: 0, heading) else { return false }
        return line.count == heading.count || (line.count == heading.count + 1 && line[heading.count] == 0x3A)
    }

    /// `^(Phrase|Source phrase|Meaning|Explanation|Grammar):\s*(.*)$`. The rest of the line must
    /// have no line terminator, because `.` does not match one and `$` is the end of the text.
    private static func labelLine(_ line: Units) -> (Label, Units)? {
        guard let (label, colon) = labelAt(0, in: line) else { return nil }
        let restStart = Dart.regexWhitespaceEnd(line, from: colon + 1)
        let rest = Array(line[restStart...])
        guard !rest.contains(where: Dart.isLineTerminator) else { return nil }
        return (label, rest)
    }

    /// `^\[source phrase\]\s*`, ignoring case, removed from the start of the line.
    private static func removingSourcePhraseTag(_ line: Units) -> Units {
        let tag = Units("[source phrase]")
        guard Dart.hasPrefixIgnoringCase(line, at: 0, tag) else { return line }
        return Array(line[Dart.regexWhitespaceEnd(line, from: tag.count)...])
    }
}
