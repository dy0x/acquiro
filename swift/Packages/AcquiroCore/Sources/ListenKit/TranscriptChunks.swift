import Foundation

/// Splits recognized speech into the passages the transcript shows. A port of Flutter's
/// `transcriptChunks`, to the code unit.
///
/// A passage ends after any of `。！？!?；;` or a newline. A longer run ends at the first
/// `，,、：:` or whitespace once it is 40 UTF-16 units long, so a long clause breaks at a
/// pause and never inside a word. Text with no break stays whole. Every character lands in
/// exactly one passage, in order.
///
/// A passage keeps its segment's times and finality. Its id is the segment's id for the first
/// passage and `<segment id>/<UTF-16 offset>` for the rest, so a revised segment keeps the
/// ids of the passages it still shares a start with.
public enum TranscriptChunks {
    public static let clauseThreshold = 40

    public static func split(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        segments.flatMap(split)
    }

    public static func split(_ segment: TranscriptSegment) -> [TranscriptSegment] {
        var chunks: [TranscriptSegment] = []
        let text = segment.text
        var chunkStart = text.unicodeScalars.startIndex
        var startUnits = 0
        var lengthUnits = 0

        func append(through end: String.UnicodeScalarView.Index) {
            // The times come from a valid segment, so the chunk's range is valid too.
            chunks.append(TranscriptSegment(
                id: startUnits == 0 ? segment.id : "\(segment.id)/\(startUnits)",
                text: String(text.unicodeScalars[chunkStart..<end]),
                startMs: segment.startMs, endMs: segment.endMs, isFinal: segment.isFinal)!)
            chunkStart = end
            startUnits += lengthUnits
            lengthUnits = 0
        }

        var index = text.unicodeScalars.startIndex
        while index < text.unicodeScalars.endIndex {
            let scalar = text.unicodeScalars[index]
            lengthUnits += scalar.utf16.count
            index = text.unicodeScalars.index(after: index)
            if isBoundary(scalar) || (lengthUnits >= clauseThreshold && isClause(scalar)) {
                append(through: index)
            }
        }
        if chunkStart < text.unicodeScalars.endIndex { append(through: text.unicodeScalars.endIndex) }
        return chunks
    }

    /// Dart `[。！？!?；;\n]`.
    private static func isBoundary(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "。", "！", "？", "!", "?", "；", ";", "\n": true
        default: false
        }
    }

    /// Dart `[，,、：:\s]`. Dart's `\s` is JavaScript's: the ASCII whitespace plus the Unicode
    /// space separators, line and paragraph separators, and U+FEFF.
    private static func isClause(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x2C, 0x3A, 0xFF0C, 0x3001, 0xFF1A: true
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF: true
        default: false
        }
    }
}
