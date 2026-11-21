import Foundation

/// A plain-text legal document split for display, by the Flutter privacy screen's rules:
/// paragraphs are separated by a blank line; the first is the title, the second a note
/// such as the effective date, and a later one-line paragraph that does not end in a full
/// stop is a heading.
public struct LegalDocument: Sendable {
    public enum Block: Equatable, Sendable {
        case title(String), note(String), heading(String), paragraph(String)
    }

    public let blocks: [Block]

    /// The privacy policy: one paragraph per line, as the Flutter screen shows it.
    public init(policy text: String) {
        blocks = Self.paragraphs(text).enumerated().compactMap { index, raw in
            let paragraph = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !paragraph.isEmpty else { return nil }
            switch index {
            case 0: return .title(paragraph)
            case 1: return .note(paragraph)
            default:
                return !paragraph.contains("\n") && !paragraph.hasSuffix(".") ? .heading(paragraph) : .paragraph(paragraph)
            }
        }
    }

    /// A licence hard-wrapped for a wide terminal, reflowed for a phone screen without
    /// changing a word: a capitalised first line (PREAMBLE, DISCLAIMER) becomes a heading,
    /// as does a one-line paragraph that does not end in a full stop. Lines of dashes are
    /// rules, not text. A line ending in a full stop keeps its line break, so stacked
    /// notices such as copyright lines stay apart.
    public init(licence text: String) {
        blocks = Self.paragraphs(text).flatMap { paragraph -> [Block] in
            var lines = paragraph.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !$0.allSatisfy { $0 == "-" } }
            guard let first = lines.first else { return [] }
            var result: [Block] = []
            if lines.count > 1, first == first.uppercased(), first.contains(where: \.isLetter) {
                result.append(.heading(first))
                lines.removeFirst()
            } else if lines.count == 1, !first.hasSuffix(".") {
                return [.heading(first)]
            }
            var body = ""
            for line in lines {
                if !body.isEmpty { body += body.hasSuffix(".") ? "\n" : " " }
                body += line
            }
            result.append(.paragraph(body))
            return result
        }
    }

    private static func paragraphs(_ text: String) -> [String] {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: "\n\n")
    }
}
