/// One labeled part of an AI answer, such as the "Grammar" card of an Explain answer.
public struct LabeledSection: Sendable, Hashable {
    /// The label as the caller wrote it in `labels`, whatever case the model used.
    public let label: String
    /// The text after the label, cleaned. Never empty. It can contain `**bold**` markers.
    public let text: String

    public init(label: String, text: String) {
        self.label = label
        self.text = text
    }

    /// `text` split for inline bold.
    public var segments: [InlineSegment] { InlineMarkup.segments(in: text) }
}

public enum LabeledSections {
    /// Port of Flutter's `parseLabeledAiSections`. Finds `Label:` at the start of the text or of
    /// a line (leading whitespace allowed, case ignored) and takes everything up to the next
    /// label. From each value it drops a trailing echo that starts at a `Data:` line, trims it,
    /// and removes one pair of enclosing square brackets (models copy the `[placeholder]` form
    /// of the prompt). Sections with an empty value are left out.
    ///
    /// The result is in order of first appearance and has each label once. When a label appears
    /// twice, the later non-empty value replaces the earlier one and keeps its position, as
    /// Dart's map does.
    ///
    /// Flutter's quirks are kept on purpose. A label's own trailing whitespace includes line
    /// breaks, so an empty `Meaning:` followed by a newline and `Grammar:` swallows `Grammar:`
    /// as text of Meaning. Matching works on UTF-16 code units, and "ignoring case" is Dart's
    /// regular-expression rule, not Unicode folding.
    ///
    /// Labels that are empty or start with whitespace are ignored; Dart's behaviour for them is
    /// accidental and the panel never uses them.
    public static func parse(_ text: String, labels: [String]) -> [LabeledSection] {
        let units = Units(text)
        let candidates: [(label: String, units: Units)] = labels.compactMap { label in
            let labelUnits = Units(label)
            guard let first = labelUnits.first, !Dart.isRegexWhitespace(first) else { return nil }
            return (label, labelUnits)
        }
        guard !candidates.isEmpty else { return [] }

        let candidateUnits = candidates.map(\.units)
        var matches: [Match] = []
        var searchFrom = 0
        while let match = nextMatch(in: units, from: searchFrom, candidates: candidateUnits) {
            matches.append(match)
            searchFrom = match.end
        }

        var result: [LabeledSection] = []
        for (position, match) in matches.enumerated() {
            let stop = position + 1 < matches.count ? matches[position + 1].start : units.count
            var value = Dart.trim(Array(units[match.end..<stop]))
            value = Dart.trim(withoutDataEcho(value))
            if value.first == 0x5B, value.last == 0x5D, value.count >= 2 {
                value = Dart.trim(Array(value[1..<(value.count - 1)]))
            }
            guard !value.isEmpty else { continue }

            let matched = Array(units[match.labelStart..<match.labelEnd])
            let lowered = String(units: matched).lowercased()
            let label = candidates.first { $0.label.lowercased() == lowered }?.label ?? candidates[match.candidate].label
            let section = LabeledSection(label: label, text: String(units: value))
            if let existing = result.firstIndex(where: { $0.label == label }) {
                result[existing] = section
            } else {
                result.append(section)
            }
        }
        return result
    }

    private struct Match {
        var start: Int
        var end: Int
        var labelStart: Int
        var labelEnd: Int
        var candidate: Int
    }

    private static let colon: UInt16 = 0x3A
    private static let newline: UInt16 = 0x0A

    /// The leftmost match of `(?:^|\n)\s*(labels):\s*` at or after `from`, as Dart finds it.
    private static func nextMatch(in units: Units, from: Int, candidates: [Units]) -> Match? {
        var runStart = -1
        var runEnd = -1
        /// End of the whitespace run at `index`, remembered because a long run of blank lines
        /// would otherwise be rescanned from every line break in it.
        func whitespaceEnd(_ index: Int) -> Int {
            if runStart >= 0, index >= runStart, index <= runEnd { return runEnd }
            let end = Dart.regexWhitespaceEnd(units, from: index)
            runStart = index
            runEnd = end
            return end
        }

        func match(start: Int, whitespaceFrom: Int) -> Match? {
            let labelStart = whitespaceEnd(whitespaceFrom)
            for (index, candidate) in candidates.enumerated() {
                let colonIndex = labelStart + candidate.count
                guard Dart.hasPrefixIgnoringCase(units, at: labelStart, candidate),
                      colonIndex < units.count, units[colonIndex] == colon else { continue }
                return Match(
                    start: start,
                    end: Dart.regexWhitespaceEnd(units, from: colonIndex + 1),
                    labelStart: labelStart,
                    labelEnd: colonIndex,
                    candidate: index
                )
            }
            return nil
        }

        var index = from
        while index < units.count {
            // `^` only matches at the very start of the text, never after a previous match.
            if index == 0, let found = match(start: 0, whitespaceFrom: 0) { return found }
            if units[index] == newline, let found = match(start: index, whitespaceFrom: index + 1) { return found }
            index += 1
        }
        return nil
    }

    /// Removes the first `\n\s*Data\s*:` and everything after it.
    private static func withoutDataEcho(_ units: Units) -> Units {
        let data = Units("Data")
        var index = 0
        while index < units.count {
            if units[index] == newline {
                let dataStart = Dart.regexWhitespaceEnd(units, from: index + 1)
                if Dart.hasPrefixIgnoringCase(units, at: dataStart, data) {
                    let colonIndex = Dart.regexWhitespaceEnd(units, from: dataStart + data.count)
                    if colonIndex < units.count, units[colonIndex] == colon { return Array(units[..<index]) }
                }
                // Every line break in this whitespace run leads to the same place.
                index = dataStart
                continue
            }
            index += 1
        }
        return units
    }
}
