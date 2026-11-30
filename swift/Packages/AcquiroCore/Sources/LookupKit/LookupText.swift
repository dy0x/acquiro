import BibleKit
import DictionaryKit
import Foundation
import ListenKit

/// Text a word can be looked up in: a Bible verse, or one passage of a Listen transcript.
public struct LookupText: Sendable {
    public let source: WordSource
    /// What is segmented, and the context the AI tools are sent.
    public let context: String
    /// Where `context` starts in the text view that shows it: a verse's place in its paragraph.
    public let offset: Int
    /// The chapter whose known words previous and next step through. Nil outside the Bible.
    let chapter: Chapter?

    public static func verse(_ verse: Verse, in chapter: Chapter?, offset: Int = 0) -> LookupText {
        LookupText(source: .verse(verse.reference), context: verse.text, offset: offset, chapter: chapter)
    }

    public static func passage(_ passage: TranscriptSegment, session: UUID, sessionTitle: String) -> LookupText {
        self.passage(TranscriptChunks.Line(segment: passage), session: session, sessionTitle: sessionTitle)
    }

    /// A transcript line as it is shown, which may hold shorter lines joined onto its end.
    public static func passage(_ line: TranscriptChunks.Line, session: UUID, sessionTitle: String) -> LookupText {
        LookupText(source: .transcript(TranscriptPassageSource(session: session, passageID: line.segment.id,
                                                               startMs: line.segment.startMs, sessionTitle: sessionTitle,
                                                               formerPassageIDs: line.formerIDs)),
                   context: line.segment.text, offset: 0, chapter: nil)
    }

    /// The verse or transcript line a lookup text is, whatever it reads now.
    enum Place: Hashable {
        case verse(VerseReference)
        case line(session: UUID, id: String)

        init(_ source: WordSource) {
            switch source {
            case .verse(let reference): self = .verse(reference)
            case .transcript(let passage): self = .line(session: passage.session, id: passage.passageID)
            }
        }
    }

    var place: Place { Place(source) }

    /// Whether a word chosen in `source` while it read `context` is in this text as it reads now.
    /// A transcript line revised since then no longer holds it. This is the one rule for what is
    /// highlighted and what previous and next can step from.
    func holds(_ source: WordSource, context: String) -> Bool {
        context == self.context && Place(source) == place
    }

    func holds(_ word: WordSelection) -> Bool { holds(word.source, context: word.context) }

    /// The segmented words where the text view draws them.
    func viewRanges(_ segmented: SegmentedText) -> [Range<Int>] {
        segmented.tokens.map { ($0.wordRange.lowerBound + offset)..<($0.wordRange.upperBound + offset) }
    }

    func word(token index: Int, in segmented: SegmentedText) -> WordSelection? {
        guard segmented.tokens.indices.contains(index) else { return nil }
        let token = segmented.tokens[index]
        return WordSelection(self, range: token.wordRange, entry: token.entry)
    }

    /// The Han character at a text view index, without a definition. Nil for anything else,
    /// such as punctuation, Latin letters, or a verse number in a paragraph.
    func hanCharacter(atView index: Int) -> WordSelection? {
        guard index >= offset else { return nil }
        var cursor = 0
        for scalar in context.unicodeScalars {
            let end = cursor + scalar.utf16.count
            if index - offset < end {
                return scalar.properties.isIdeographic ? WordSelection(self, range: cursor..<end, entry: nil) : nil
            }
            cursor = end
        }
        return nil
    }
}

/// Where a tap or a hold landed, as the text view measures it.
public struct LookupPoint {
    /// The point's height in its window, and the window's height. Nil when the view has no window.
    public let window: (y: Double, height: Double)?
    /// The text view index of the character drawn under the point.
    public let characterIndex: @MainActor () -> Int?
    /// The text view index of the character nearest the point, which says which verse of a
    /// paragraph the point is in.
    public let nearestCharacterIndex: @MainActor () -> Int?
    /// Which of these text view ranges is drawn under the point.
    public let wordIndex: @MainActor ([Range<Int>]) -> Int?

    public init(window: (y: Double, height: Double)?, characterIndex: @escaping @MainActor () -> Int?,
                nearestCharacterIndex: (@MainActor () -> Int?)? = nil,
                wordIndex: @escaping @MainActor ([Range<Int>]) -> Int?) {
        self.window = window
        self.characterIndex = characterIndex
        self.nearestCharacterIndex = nearestCharacterIndex ?? characterIndex
        self.wordIndex = wordIndex
    }

    /// A word looked up in the lower half of the window is scrolled up, clear of the sheet.
    var revealsWord: Bool { window.map { $0.y > $0.height * 0.5 } ?? false }
}

/// A request to scroll a looked-up word's verse or passage into view. Each request is new.
public struct LookupReveal: Equatable, Sendable {
    public let source: WordSource
    let id: Int
}

public enum LookupTap {
    /// No word there. `dismissed` says whether this closed an open definition sheet.
    case missed(dismissed: Bool)
    case selected
    /// A Han character was tapped before its text was segmented; the work selects the word.
    case lookingUp(Task<Void, Never>)

    /// Whether the tap belonged to lookup: it chose a word or closed the sheet.
    public var isHandled: Bool {
        if case .missed(false) = self { false } else { true }
    }
}
