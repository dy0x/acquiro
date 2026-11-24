import Foundation

extension ExampleSentences {
    public static func parseTolerant(_ text: String, selectedWord: String? = nil) -> [ExampleSentence] {
        let strict = parse(text, selectedWord: selectedWord)
        let loose = parse(normalized(text), selectedWord: selectedWord)
        return loose.count >= strict.count ? loose : strict
    }

    static func normalized(_ text: String) -> String {
        var lines: [String] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = cleaned(raw)
            if line.isEmpty { continue }
            if let content = value(of: line, labels: sourceLabels) {
                if let (head, tail) = splitAtEnglishLabel(content) {
                    lines.append("Source: \(unquoted(head))")
                    lines.append("English: \(unquoted(tail))")
                } else if let (head, tail) = splitSentenceAndTranslation(content) {
                    lines.append("Source: \(unquoted(head))")
                    lines.append("English: \(unquoted(tail))")
                } else {
                    lines.append("Source: \(unquoted(content))")
                }
            } else if let content = value(of: line, labels: englishLabels) {
                lines.append("English: \(unquoted(content))")
            } else if isHeading(line) {
                continue
            } else if let (head, tail) = splitSentenceAndTranslation(line) {
                lines.append("Source: \(unquoted(head))")
                lines.append("English: \(unquoted(tail))")
            } else if containsHan(line) {
                lines.append("Source: \(unquoted(line))")
            } else if containsLetter(line), !looksLikePinyin(line) {
                lines.append("English: \(unquoted(stripParentheses(line)))")
            }
        }
        return lines.joined(separator: "\n")
    }

    private static let sourceLabels = ["source", "chinese", "mandarin", "sentence", "中文", "原文", "例句"]
    private static let englishLabels = ["english", "translation", "英文", "英语", "翻译", "译文"]

    private static func cleaned(_ raw: String) -> String {
        var line = raw.replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while line.hasPrefix("#") { line.removeFirst() }
        line = line.trimmingCharacters(in: .whitespaces)
        if let first = line.first, "-•·–—*".contains(first), line.dropFirst().first?.isWhitespace == true {
            line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        var digits = line.prefix { $0.isASCII && $0.isNumber }
        if line.hasPrefix("(") { digits = line.dropFirst().prefix { $0.isASCII && $0.isNumber } }
        if !digits.isEmpty, digits.count <= 2 {
            let open = line.hasPrefix("(") ? 1 : 0
            let rest = line.dropFirst(open + digits.count)
            if let mark = rest.first, ".)、）:：".contains(mark) {
                line = String(rest.dropFirst()).trimmingCharacters(in: .whitespaces)
            }
        }
        if let content = headingNumber(line), !content.isEmpty { line = content }
        return line
    }

    private static func value(of line: String, labels: [String]) -> String? {
        let lowered = line.lowercased()
        for label in labels where lowered.hasPrefix(label) {
            var rest = line.dropFirst(label.count)
            rest = rest.drop { $0 == " " }
            if rest.first == "(" || rest.first == "（", let close = rest.firstIndex(where: { $0 == ")" || $0 == "）" }) {
                rest = rest[rest.index(after: close)...].drop { $0 == " " }
            }
            guard let colon = rest.first, colon == ":" || colon == "：" else { continue }
            return String(rest.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    private static func isHeading(_ line: String) -> Bool {
        guard !containsHan(line) else { return false }
        if line.hasSuffix(":") || line.hasSuffix("：") { return true }
        return headingNumber(line) != nil && headingNumber(line)?.isEmpty == true
    }

    private static func headingNumber(_ line: String) -> String? {
        let lowered = line.lowercased()
        for word in ["example", "sentence"] where lowered.hasPrefix(word) {
            var rest = line.dropFirst(word.count).drop { $0 == " " }
            let digits = rest.prefix { $0.isASCII && $0.isNumber }
            guard !digits.isEmpty else { return nil }
            rest = rest.dropFirst(digits.count).drop { $0 == " " }
            if let colon = rest.first, colon == ":" || colon == "：" { rest = rest.dropFirst() }
            return rest.trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    private static func splitAtEnglishLabel(_ content: String) -> (String, String)? {
        for label in ["english", "translation"] {
            var search = content.startIndex
            while let found = content.range(of: label, options: .caseInsensitive, range: search..<content.endIndex) {
                var after = content[found.upperBound...].drop { $0 == " " }
                if let colon = after.first, colon == ":" || colon == "：" {
                    after = after.dropFirst()
                    let head = content[..<found.lowerBound].trimmingCharacters(in: .whitespaces.union(.init(charactersIn: "-–—|/")))
                    let tail = after.trimmingCharacters(in: .whitespaces)
                    if !head.isEmpty, !tail.isEmpty { return (head, tail) }
                }
                search = found.upperBound
            }
        }
        return nil
    }

    private static func splitSentenceAndTranslation(_ line: String) -> (String, String)? {
        guard let lastHan = line.lastIndex(where: isChinese) else { return nil }
        let head = line[...lastHan].trimmingCharacters(in: .whitespaces)
        var tail = line[line.index(after: lastHan)...].trimmingCharacters(in: separators)
        tail = tail.trimmingCharacters(in: .whitespaces)
        tail = stripParentheses(tail)
        guard !head.isEmpty, containsLetter(tail), !containsHan(tail), !looksLikePinyin(tail) else { return nil }
        return (head, tail)
    }

    private static let separators = CharacterSet.whitespaces.union(.init(charactersIn: "-–—|/:：(（[【"))

    private static func stripParentheses(_ text: String) -> String {
        var value = text.trimmingCharacters(in: .whitespaces)
        if let open = value.first, let close = value.last, "(（[【".contains(open), ")）]】".contains(close), value.count >= 2 {
            value = String(value.dropFirst().dropLast())
        } else if let close = value.last, ")）]】".contains(close), !value.contains(where: { "(（[【".contains($0) }) {
            value = String(value.dropLast())
        }
        return value.trimmingCharacters(in: .whitespaces)
    }

    private static func unquoted(_ text: String) -> String {
        let value = text.trimmingCharacters(in: .whitespaces)
        let pairs: [(Character, Character)] = [("\"", "\""), ("“", "”"), ("「", "」"), ("『", "』"), ("'", "'"), ("‘", "’")]
        guard value.count >= 2, let first = value.first, let last = value.last,
              pairs.contains(where: { $0.0 == first && $0.1 == last }) else { return value }
        return String(value.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
    }

    private static func isChinese(_ character: Character) -> Bool {
        character.unicodeScalars.contains { isHan($0) || isChinesePunctuation($0) }
    }

    private static func isHan(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x2FFFF: true
        default: false
        }
    }

    private static func isChinesePunctuation(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3001...0x3003, 0x3008...0x3011, 0xFF01, 0xFF0C, 0xFF1A, 0xFF1B, 0xFF1F, 0x201C, 0x201D: true
        default: false
        }
    }

    private static func containsHan(_ text: String) -> Bool { text.unicodeScalars.contains(where: isHan) }

    private static func containsLetter(_ text: String) -> Bool {
        text.unicodeScalars.contains { $0.properties.isAlphabetic && !isHan($0) }
    }

    private static func looksLikePinyin(_ text: String) -> Bool {
        text.unicodeScalars.contains { "āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜ".unicodeScalars.contains($0) }
    }
}
