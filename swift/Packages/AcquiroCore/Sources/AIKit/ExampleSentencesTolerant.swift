import Foundation

/// The shapes Apple's on-device model (and sometimes a cloud model) gives instead of the
/// `Source:` / `English:` lines the prompt asks for. Flutter's parser, which `parse` ports
/// exactly, reads only those lines: its own test fixture expects no examples from numbered
/// lines, so a model that numbers its sentences shows "Could not generate example sentences".
/// This is a deliberate difference from Flutter (see `docs/swift-rewrite-plan.md`, slice 41).
///
/// `parseTolerant` reads the answer both ways and keeps the looser reading unless it finds fewer
/// pairs, so it never finds fewer than `parse`. For an answer that follows the format it gives
/// what `parse` gives, except that Markdown bold and a pair of quotation marks around a line are
/// dropped (Flutter would show the asterisks). Tolerated:
/// - labels in any case, with a fullwidth colon, in Markdown bold (`**Source:**`), or with a
///   parenthetical (`Source (Chinese):`); `Chinese:`, `Mandarin:` and `Sentence:` for the
///   Chinese line, `Translation:` for the English one, and the Chinese labels 中文 / 原文 /
///   例句 and 英文 / 英语 / 翻译 / 译文
/// - bullets and numbering before a line (`1.`, `2)`, `-`, `•`), and `Example 1:` headings
/// - the English label on the same line as the Chinese, and a Chinese sentence followed by
///   its translation on one line (`你好。(Hello.)`, `你好。 - Hello.`)
/// - no labels at all: a Chinese line followed by an English line
/// - a preamble or closing remark, and pinyin lines between the two
///
/// The same rules as `parse` then apply: up to three pairs, no empty side, no repeated
/// source, no echo of the selected word.
extension ExampleSentences {
    public static func parseTolerant(_ text: String, selectedWord: String? = nil) -> [ExampleSentence] {
        let strict = parse(text, selectedWord: selectedWord)
        let loose = parse(normalized(text), selectedWord: selectedWord)
        return loose.count >= strict.count ? loose : strict
    }

    // MARK: Normalising

    /// Rewrites the answer as `Source:` and `English:` lines for `parse`.
    static func normalized(_ text: String) -> String {
        var lines: [String] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = cleaned(raw)
            if line.isEmpty { continue }
            if let content = value(of: line, labels: sourceLabels) {
                // "Source: 你好。 English: Hello." on one line.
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

    /// A line without Markdown emphasis, bullets or numbering, trimmed.
    private static func cleaned(_ raw: String) -> String {
        var line = raw.replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while line.hasPrefix("#") { line.removeFirst() }
        line = line.trimmingCharacters(in: .whitespaces)
        // A bullet, then a number with its punctuation. "2024" at the start of a sentence is not one.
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
        // "Example 1: 你好。" is the sentence behind a heading.
        if let content = headingNumber(line), !content.isEmpty { line = content }
        return line
    }

    /// What follows one of `labels` and a colon at the start of `line`, ignoring case and an
    /// optional parenthetical after the label. Nil when the line does not start with one.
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

    /// A line that introduces the examples ("Here are three examples:") or numbers one
    /// ("Example 2") without giving it. English only: a Chinese line is a sentence.
    private static func isHeading(_ line: String) -> Bool {
        guard !containsHan(line) else { return false }
        if line.hasSuffix(":") || line.hasSuffix("：") { return true }
        return headingNumber(line) != nil && headingNumber(line)?.isEmpty == true
    }

    /// For "Example 2" or "Sentence 3:": what follows the number and its colon. Nil for any
    /// other line.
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

    /// Splits "你好。 English: Hello." at the English label.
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

    /// Splits a Chinese sentence followed by its English translation on one line: "你好。(Hello.)",
    /// "你好。 - Hello.", "你好。 Hello." The Chinese part ends at the last Chinese character or
    /// punctuation mark; what follows must be English with no Chinese.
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

    /// Removes one pair of quotation marks around a whole sentence.
    private static func unquoted(_ text: String) -> String {
        let value = text.trimmingCharacters(in: .whitespaces)
        let pairs: [(Character, Character)] = [("\"", "\""), ("“", "”"), ("「", "」"), ("『", "』"), ("'", "'"), ("‘", "’")]
        guard value.count >= 2, let first = value.first, let last = value.last,
              pairs.contains(where: { $0.0 == first && $0.1 == last }) else { return value }
        return String(value.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
    }

    // MARK: Character classes

    /// A Han character, or Chinese or fullwidth punctuation that belongs to a Chinese sentence.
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

    /// Pinyin with tone marks ("nǐ hǎo"): the prompt forbids it, and it is not a translation.
    private static func looksLikePinyin(_ text: String) -> Bool {
        text.unicodeScalars.contains { "āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜ".unicodeScalars.contains($0) }
    }
}
