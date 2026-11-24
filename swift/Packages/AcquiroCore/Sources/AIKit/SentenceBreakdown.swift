public struct SentenceBreakdownItem: Sendable, Hashable {
    public let segment: String
    public let meaning: String
    public let explanation: String

    public init(segment: String, meaning: String, explanation: String) {
        self.segment = segment
        self.meaning = meaning
        self.explanation = explanation
    }

    public var meaningSegments: [InlineSegment] { InlineMarkup.segments(in: meaning) }
    public var explanationSegments: [InlineSegment] { InlineMarkup.segments(in: explanation) }
}

public enum SentenceBreakdown {
    public static func parse(_ text: String) -> [SentenceBreakdownItem] {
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

    private static let labelSpellings: [(Units, Label)] = [
        (Units("Phrase"), .phrase),
        (Units("Source phrase"), .phrase),
        (Units("Meaning"), .meaning),
        (Units("Explanation"), .explanation),
        (Units("Grammar"), .explanation),
    ]

    private static func labelAt(_ index: Int, in units: Units) -> (Label, colon: Int)? {
        for (spelling, label) in labelSpellings where Dart.hasPrefixIgnoringCase(units, at: index, spelling) {
            let colon = index + spelling.count
            if colon < units.count, units[colon] == 0x3A { return (label, colon) }
        }
        return nil
    }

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

    private static func isHeading(_ line: Units) -> Bool {
        let heading = Units("Sentence breakdown")
        guard Dart.hasPrefixIgnoringCase(line, at: 0, heading) else { return false }
        return line.count == heading.count || (line.count == heading.count + 1 && line[heading.count] == 0x3A)
    }

    private static func labelLine(_ line: Units) -> (Label, Units)? {
        guard let (label, colon) = labelAt(0, in: line) else { return nil }
        let restStart = Dart.regexWhitespaceEnd(line, from: colon + 1)
        let rest = Array(line[restStart...])
        guard !rest.contains(where: Dart.isLineTerminator) else { return nil }
        return (label, rest)
    }

    private static func removingSourcePhraseTag(_ line: Units) -> Units {
        let tag = Units("[source phrase]")
        guard Dart.hasPrefixIgnoringCase(line, at: 0, tag) else { return line }
        return Array(line[Dart.regexWhitespaceEnd(line, from: tag.count)...])
    }
}
