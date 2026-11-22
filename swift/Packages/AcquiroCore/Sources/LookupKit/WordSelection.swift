import AIKit
import BibleKit
import DictionaryKit
import Foundation
import ListenKit

/// A passage of a Listen transcript, as the transcript shows it (one `TranscriptChunks`
/// passage, not the whole recognized segment).
public struct TranscriptPassageSource: Hashable, Sendable {
    public let session: UUID
    /// The passage's id from `TranscriptChunks`, stable while its segment is revised.
    public let passageID: String
    public let startMs: Int

    public init(session: UUID, passageID: String, startMs: Int) {
        self.session = session
        self.passageID = passageID
        self.startMs = startMs
    }
}

/// Where a selected word was read: a Bible verse, or a passage of spoken Mandarin.
public enum WordSource: Hashable, Sendable {
    case verse(VerseReference)
    case transcript(TranscriptPassageSource)
}

/// The selected word and its context. Ranges are UTF-16, matching the text view.
public struct WordSelection: Equatable, Sendable {
    public let source: WordSource
    /// The verse, or the transcript passage, the word sits in. This is all the AI tools
    /// are sent, never the chapter or the whole session.
    public let context: String
    public let range: Range<Int>
    public let text: String
    public let entry: DictionaryEntry?

    public init(source: WordSource, context: String, range: Range<Int>, text: String, entry: DictionaryEntry?) {
        self.source = source
        self.context = context
        self.range = range
        self.text = text
        self.entry = entry
    }

    public init(verse: VerseReference, verseText: String, range: Range<Int>, text: String, entry: DictionaryEntry?) {
        self.init(source: .verse(verse), context: verseText, range: range, text: text, entry: entry)
    }

    /// A word in one transcript passage; the text is read from the passage at `range`.
    public init(passage: TranscriptSegment, session: UUID, range: Range<Int>, entry: DictionaryEntry?) {
        let utf16 = Array(passage.text.utf16)
        let bounded = min(range.lowerBound, utf16.count)..<min(range.upperBound, utf16.count)
        self.init(source: .transcript(TranscriptPassageSource(session: session, passageID: passage.id, startMs: passage.startMs)),
                  context: passage.text, range: bounded,
                  text: String(decoding: utf16[bounded], as: UTF16.self), entry: entry)
    }

    /// The verse, for Save verse and chapter stepping. Nil for a transcript word, which
    /// has no Bible reference to save.
    public var verse: VerseReference? {
        if case .verse(let reference) = source { reference } else { nil }
    }

    public var transcriptPassage: TranscriptPassageSource? {
        if case .transcript(let passage) = source { passage } else { nil }
    }

    /// Whether the word was read in the Bible, which puts 圣经's scriptural sense first
    /// (Flutter's `hasBibleReference`).
    public var inBible: Bool { verse != nil }

    /// The heading above the context in the definition sheet. A transcript passage shows
    /// when it was spoken, as Flutter's "Transcript · m:ss" label.
    public var contextHeading: String {
        switch source {
        case .verse: "VERSE CONTEXT"
        case .transcript(let passage): "TRANSCRIPT · \(TranscriptFormatting.timestamp(milliseconds: passage.startMs))"
        }
    }
}

extension AISelection {
    /// The selected word as Flutter's `ReaderSelection` hands it to `AiService`: the
    /// dictionary reading and meanings, and the verse or transcript passage with where the
    /// word starts in it. A transcript word asks about spoken Mandarin.
    public init(_ word: WordSelection) {
        let definition = word.entry.map { WordDefinition(entry: $0, selectedText: word.text, inBible: word.inBible) }
        self.init(selectedText: word.text, reading: definition?.reading ?? "", glosses: definition?.glosses ?? [],
                  verseContext: word.context, verseContextSelectionStart: word.range.lowerBound,
                  language: .chineseCUV, isTranscript: word.transcriptPassage != nil)
    }

    /// The selection for the Images section, which plans from the first meanings and falls
    /// back to searching the first one. CC-CEDICT can put a namesake sense first: 井 leads
    /// with "Jing, one of the 28 constellations", 狮子 with "Leo (star sign)", so the well
    /// and the lion were never pictured (#96). Here ordinary senses come first. The first
    /// meaning of each namesake sense comes second, so a passage about the stars can still
    /// choose it, and nothing is dropped. The definition sheet and the AI tools keep the
    /// dictionary's order.
    public init(imagesOf word: WordSelection) {
        self.init(word)
        guard let entry = word.entry else { return }
        let senses = [glosses] + entry.alternatives.map(\.glosses)
        let ordinary = senses.filter { !$0.allSatisfy(Self.isNamesake) }
        guard !ordinary.isEmpty, ordinary.count < senses.count else { return }
        let namesakes = senses.filter { $0.allSatisfy(Self.isNamesake) }
        let leading = ordinary[0].prefix(1) + namesakes.compactMap(\.first)
        glosses = Array(leading) + ordinary[0].dropFirst() + ordinary.dropFirst().joined()
            + namesakes.flatMap { $0.dropFirst() }
    }

    /// A star, sign of the zodiac, surname or place: a namesake of the word, not its
    /// everyday meaning.
    static func isNamesake(_ gloss: String) -> Bool {
        let lowered = gloss.lowercased()
        return lowered.hasPrefix("surname ")
            || lowered.firstMatch(of: /\b(constellations?|star signs?|zodiac|astronomy|asterism|lunar mansions?|township|county)\b/) != nil
    }
}
