import Foundation

public struct PinyinSyllable: Equatable, Sendable {
    public let text: String
    /// 1...5; neutral and zero map to 5. Lexical tones, without tone sandhi.
    public let tone: Int
}
public struct PinyinAnnotation: Equatable, Sendable {
    public let range: Range<Int>
    public let syllable: PinyinSyllable
}

public enum ChinesePinyin {
    private static let marks = [Array("āēīōūǖ"), Array("áéíóúǘ"), Array("ǎěǐǒǔǚ"), Array("àèìòùǜ")]
    private static let plain = Array("aeiouv")
    private static let pattern = "^(?:(?:zh|ch|sh|[bpmfdtnlgkhjqxrzcswy])?(?:iang|iong|uang|ueng|ang|eng|ing|ong|iao|uai|ian|uan|ai|ei|ao|ou|an|en|in|un|ia|ie|ua|uo|ue|iu|ui|a|o|e|i|u|er|m|n|ng)|[nl](?:van|vn|ve|v))[0-5]?$"

    /// Returns nil when the reading cannot be aligned unambiguously by the reference parser.
    public static func syllables(for reading: String, characterCount: Int) -> [PinyinSyllable]? {
        let chunks = reading.lowercased().components(separatedBy: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "'’·-"))).filter { !$0.isEmpty }
        let input = Array(chunks.joined())
        guard characterCount > 0, characterCount <= 100, !input.isEmpty, input.count <= 100 else { return nil }
        var boundaries: [Int] = [], cursor = 0
        for chunk in chunks { cursor += chunk.count; boundaries.append(cursor) }
        var failed = Set<Int>()
        func parse(_ start: Int, _ remaining: Int) -> [String]? {
            if remaining == 0 { return start == input.count ? [] : nil }
            guard start < input.count else { return nil }
            let key = start * 101 + remaining
            if failed.contains(key) { return nil }
            let boundary = boundaries.first { $0 > start }!
            for end in stride(from: min(start + 7, boundary), through: start + 1, by: -1) {
                let part = Array(input[start..<end])
                var normalized = "", count = 0
                for char in part {
                    var base = char == "ü" ? Character("v") : char
                    for row in marks {
                        if let i = row.firstIndex(of: char) { base = plain[i]; count += 1 }
                    }
                    normalized.append(base)
                }
                guard count <= 1, normalized.range(of: pattern, options: .regularExpression) != nil else { continue }
                if let tail = parse(end, remaining - 1) { return [String(part)] + tail }
            }
            failed.insert(key); return nil
        }
        return parse(0, characterCount)?.map(convert)
    }

    private static func convert(_ raw: String) -> PinyinSyllable {
        var chars = Array(raw), tone = 5
        if let last = chars.last, let digit = Int(String(last)) {
            tone = digit == 0 ? 5 : digit; chars.removeLast()
            chars = chars.map { $0 == "v" ? "ü" : $0 }
            if tone < 5 {
                let target = chars.firstIndex(of: "a") ?? chars.firstIndex(of: "e") ?? (String(chars).contains("ou") ? chars.firstIndex(of: "o") : chars.lastIndex(where: { "aeiouü".contains($0) }))
                if let target, let column = Array("aeiouü").firstIndex(of: chars[target]) { chars[target] = marks[tone - 1][column] }
            }
        } else {
            for (i, row) in marks.enumerated() where chars.contains(where: row.contains) { tone = i + 1 }
        }
        return PinyinSyllable(text: String(chars), tone: tone)
    }

    /// Han-only annotations with UTF-16 offsets, including supplementary-plane Han.
    public static func annotations(in text: String, reading: String, offset: Int = 0) -> [PinyinAnnotation] {
        let count = text.unicodeScalars.filter { isHan($0) }.count
        guard let syllables = syllables(for: reading, characterCount: count) else { return [] }
        var cursor = offset, index = 0
        var result: [PinyinAnnotation] = []
        for scalar in text.unicodeScalars {
            let end = cursor + scalar.utf16.count
            if isHan(scalar) {
                result.append(PinyinAnnotation(range: cursor..<end, syllable: syllables[index])); index += 1
            }
            cursor = end
        }
        return result
    }
}

extension PinyinAnnotation {
    /// The same reading moved `offset` UTF-16 units along, for a verse set inside longer text.
    public func shifted(by offset: Int) -> PinyinAnnotation {
        PinyinAnnotation(range: (range.lowerBound + offset)..<(range.upperBound + offset), syllable: syllable)
    }
}
