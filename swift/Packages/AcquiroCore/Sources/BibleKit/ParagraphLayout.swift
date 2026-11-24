/// Verses set as running text: each verse's number, then its text, with the next verse
/// following on the same line. Offsets are UTF-16.
public struct ParagraphBlock: Sendable, Identifiable {
    public let verses: [Verse]
    /// "1 太初…。 2 地是…。": each number is followed by a narrow no-break space, so it never
    /// ends a line apart from its verse, and verses are joined by a plain space.
    public let text: String
    public let numberRanges: [Range<Int>]
    public let textOffsets: [Int]

    init(verses: [Verse]) {
        var text = ""
        var numbers: [Range<Int>] = []
        var offsets: [Int] = []
        var cursor = 0
        for (index, verse) in verses.enumerated() {
            if index > 0 { text += " "; cursor += 1 }
            let number = String(verse.reference.number)
            numbers.append(cursor..<(cursor + number.utf16.count))
            text += number + "\u{202F}"
            cursor += number.utf16.count + 1
            offsets.append(cursor)
            text += verse.text
            cursor += verse.text.utf16.count
        }
        self.verses = verses
        self.text = text
        self.numberRanges = numbers
        self.textOffsets = offsets
    }

    /// The verse whose number, text or following space holds a UTF-16 offset.
    public func verseIndex(at offset: Int) -> Int? {
        guard offset >= 0, offset < text.utf16.count else { return nil }
        return numberRanges.lastIndex { $0.lowerBound <= offset }
    }

    public var id: ClosedRange<Int> {
        (verses.first?.reference.number ?? 0)...(verses.last?.reference.number ?? 0)
    }

    public func index(of reference: VerseReference) -> Int? {
        verses.firstIndex { $0.reference == reference }
    }

    /// A range in one verse's text, moved to its place in `text`.
    public func range(_ range: Range<Int>, inVerse index: Int) -> Range<Int> {
        (range.lowerBound + textOffsets[index])..<(range.upperBound + textOffsets[index])
    }
}

public enum ParagraphLayout {
    /// Blocks covering every verse of `chapter` in order. A block closes after a verse that
    /// ends with 。！or ？ (closing quotes and brackets allowed after it) once it holds
    /// `target` UTF-16 units, and before a verse that would take it past `limit`. A single
    /// verse longer than `limit` is a block by itself.
    public static func blocks(for chapter: Chapter, target: Int = 150, limit: Int = 400) -> [ParagraphBlock] {
        var blocks: [ParagraphBlock] = []
        var current: [Verse] = []
        var length = 0
        for verse in chapter.verses {
            let size = verse.text.utf16.count + String(verse.reference.number).utf16.count + 2
            if !current.isEmpty, length + size > limit {
                blocks.append(ParagraphBlock(verses: current))
                current = []
                length = 0
            }
            current.append(verse)
            length += size
            if length >= target, endsSentence(verse.text) {
                blocks.append(ParagraphBlock(verses: current))
                current = []
                length = 0
            }
        }
        if !current.isEmpty { blocks.append(ParagraphBlock(verses: current)) }
        return blocks
    }

    /// Blocks sized for the reader's type, so a block stays under about 4,000 points tall and
    /// about 400 UTF-16 units long, aiming for half that.
    public static func blocks(for chapter: Chapter, pointSize: Double, lineHeight: Double) -> [ParagraphBlock] {
        let lines = max(1, Int(4000 / lineHeight))
        let perLine = max(1, Int(320 / pointSize))
        let limit = min(400, lines * perLine)
        return blocks(for: chapter, target: min(150, limit / 2), limit: limit)
    }

    public static func block(holding verse: VerseReference, in blocks: [ParagraphBlock]) -> ParagraphBlock? {
        blocks.first { $0.index(of: verse) != nil }
    }

    static func endsSentence(_ text: String) -> Bool {
        let closing: Set<Character> = ["」", "』", "”", "’", "）", "〉", "》"]
        guard let last = text.reversed().first(where: { !closing.contains($0) && !$0.isWhitespace }) else { return false }
        return "。！？".contains(last)
    }
}
