import Foundation

public enum TranscriptChunks {
    public static let clauseThreshold = 40

    /// The lines a transcript shows, without their earlier IDs.
    public static func split(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        lines(segments).map(\.segment)
    }

    /// The lines a transcript shows. The saved segments are never changed: a line skips the
    /// punctuation and spaces at its start, and a line of `fragmentLength` characters or fewer
    /// (punctuation and spaces not counted) is shown at the end of the line before it. The newest
    /// line stands alone while it is still being heard, so the line before it doesn't change as it grows.
    public static func lines(_ segments: [TranscriptSegment]) -> [Line] {
        return lines(segments, continuing: [])
    }

    static func lines(_ segments: [TranscriptSegment], continuing prefix: [Line]) -> [Line] {
        var lines = prefix
        let pieces = segments.flatMap(pieces)
        for (index, piece) in pieces.enumerated() {
            let text = String(piece.text.unicodeScalars.drop(while: isLeading))
            let growing = !piece.isFinal && index == pieces.count - 1
            if text.isEmpty || (isFragment(text) && !growing), let last = lines.popLast() {
                lines.append(last.joining(text, from: piece))
            } else if !text.isEmpty {
                lines.append(Line(segment: piece.with(text: text), formerIDs: []))
            }
        }
        return lines
    }

    /// The ID of the line that shows a line saved under `id`, which may since have been joined
    /// onto the line before it. Nil when no line shows it.
    public static func lineID(containing id: String, in segments: [TranscriptSegment]) -> String? {
        lines(segments).first { $0.segment.id == id || $0.formerIDs.contains(id) }?.segment.id
    }

    /// A line as the transcript shows it, and the IDs of the shorter lines now joined onto its end.
    public struct Line: Equatable, Sendable {
        public let segment: TranscriptSegment
        public let formerIDs: [String]

        public init(segment: TranscriptSegment, formerIDs: [String] = []) {
            self.segment = segment
            self.formerIDs = formerIDs
        }

        fileprivate func joining(_ text: String, from piece: TranscriptSegment) -> Line {
            Line(segment: TranscriptSegment(id: segment.id, text: segment.text + text, startMs: segment.startMs,
                                            endMs: max(segment.endMs, piece.endMs),
                                            isFinal: segment.isFinal && piece.isFinal)!,
                 formerIDs: formerIDs + [piece.id])
        }
    }

    public static let fragmentLength = 2

    private static func isFragment(_ text: String) -> Bool {
        text.unicodeScalars.lazy.filter { !isPunctuation($0) }.prefix(fragmentLength + 1).count <= fragmentLength
    }

    private static func isPunctuation(_ scalar: Unicode.Scalar) -> Bool {
        isLeading(scalar) || scalar.properties.generalCategory.isPunctuationOrSymbol || scalar.properties.isWhitespace
    }

    /// The engine's text cut at sentence breaks and long clauses, exactly as heard.
    private static func pieces(_ segment: TranscriptSegment) -> [TranscriptSegment] {
        var chunks: [TranscriptSegment] = []
        let text = segment.text
        var chunkStart = text.unicodeScalars.startIndex
        var startUnits = 0
        var lengthUnits = 0

        func append(through end: String.UnicodeScalarView.Index) {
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

    /// What a line does not start with: the punctuation it is split at, and spaces.
    private static func isLeading(_ scalar: Unicode.Scalar) -> Bool {
        isBoundary(scalar) || isClause(scalar)
    }

    private static func isBoundary(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "。", "！", "？", "!", "?", "；", ";", "\n": true
        default: false
        }
    }

    private static func isClause(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x2C, 0x3A, 0xFF0C, 0x3001, 0xFF1A: true
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF: true
        default: false
        }
    }
}

private extension TranscriptSegment {
    func with(text: String) -> TranscriptSegment {
        TranscriptSegment(id: id, text: text, startMs: startMs, endMs: endMs, isFinal: isFinal)!
    }
}

private extension Unicode.GeneralCategory {
    var isPunctuationOrSymbol: Bool {
        switch self {
        case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation, .initialPunctuation,
             .finalPunctuation, .otherPunctuation, .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol: true
        default: false
        }
    }
}
