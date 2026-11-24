public struct LabeledSection: Sendable, Hashable {
    public let label: String
    public let text: String

    public init(label: String, text: String) {
        self.label = label
        self.text = text
    }

    public var segments: [InlineSegment] { InlineMarkup.segments(in: text) }
}

public enum LabeledSections {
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

    private static func nextMatch(in units: Units, from: Int, candidates: [Units]) -> Match? {
        var runStart = -1
        var runEnd = -1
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
            if index == 0, let found = match(start: 0, whitespaceFrom: 0) { return found }
            if units[index] == newline, let found = match(start: index, whitespaceFrom: index + 1) { return found }
            index += 1
        }
        return nil
    }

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
                index = dataStart
                continue
            }
            index += 1
        }
        return units
    }
}
