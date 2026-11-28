import AIKit
import BibleKit
import DictionaryKit
import Foundation
import LibraryKit
import ListenKit

/// A passage of a Listen transcript, as the transcript shows it (one `TranscriptChunks`
/// passage, not the whole recognized segment).
public struct TranscriptPassageSource: Hashable, Sendable {
    public let session: UUID
    /// The passage's id from `TranscriptChunks`, stable while its segment is revised.
    public let passageID: String
    public let startMs: Int
    /// The session's title, such as "Listening · 23 Nov 2026 at 10:02".
    public let sessionTitle: String
    /// The ids of shorter lines now shown at the end of this one, which words may have been saved under.
    public let formerPassageIDs: [String]

    public init(session: UUID, passageID: String, startMs: Int, sessionTitle: String, formerPassageIDs: [String] = []) {
        self.session = session
        self.passageID = passageID
        self.startMs = startMs
        self.sessionTitle = sessionTitle
        self.formerPassageIDs = formerPassageIDs
    }

    /// Where a word saved from this passage says it came from: the session and when it was spoken.
    public var label: String { "\(sessionTitle) · \(TranscriptFormatting.timestamp(milliseconds: startMs))" }
}

public enum WordSource: Hashable, Sendable {
    case verse(VerseReference)
    case transcript(TranscriptPassageSource)
}

/// A word looked up in a `LookupText`. Ranges are UTF-16 offsets into `context`.
public struct WordSelection: Equatable, Sendable {
    public let source: WordSource
    /// The verse, or the transcript passage, the word sits in. This is all the AI tools
    /// are sent, never the chapter or the whole session.
    public let context: String
    public let range: Range<Int>
    public let text: String
    public let entry: DictionaryEntry?

    /// The word at `range` in the text, read from the text itself.
    public init(_ text: LookupText, range: Range<Int>, entry: DictionaryEntry?) {
        let utf16 = Array(text.context.utf16)
        let bounded = min(range.lowerBound, utf16.count)..<min(range.upperBound, utf16.count)
        source = text.source
        context = text.context
        self.range = bounded
        self.text = String(decoding: utf16[bounded], as: UTF16.self)
        self.entry = entry
    }

    /// The verse, for Save verse and chapter stepping. Nil for a transcript word, which
    /// has no Bible reference to save.
    public var verse: VerseReference? {
        if case .verse(let reference) = source { reference } else { nil }
    }

    public var transcriptPassage: TranscriptPassageSource? {
        if case .transcript(let passage) = source { passage } else { nil }
    }

    /// Whether the word was read in the Bible, which puts 圣经's scriptural sense first.
    public var inBible: Bool { verse != nil }

    /// The dictionary definition as the sheet and the hold card show it. Nil for an unknown
    /// word, and for the single character offered while the dictionary opens.
    public var definition: WordDefinition? {
        entry.map { WordDefinition(entry: $0, selectedText: text, inBible: inBible) }
    }

    /// What Save word stores for this word. Nil without a definition to save.
    public var savedEntry: SavedWordEntry? {
        definition.map { SavedWordEntry(word: text, pinyin: $0.reading, definition: $0.glosses) }
    }

    /// The verse, or the transcript passage under its session title and time, saved with the word.
    public var savedContext: SavedWordContext {
        switch source {
        case .verse(let verse): SavedWordContext(reference: LibraryReference(verse), text: context)
        case .transcript(let passage):
            SavedWordContext(transcriptSession: passage.session, passageID: passage.passageID, label: passage.label, text: context)
        }
    }

    /// Whether the word was already saved from this verse or transcript line, including a line
    /// that is now joined onto the end of this one.
    public func isSaved(in word: SavedWord) -> Bool {
        if word.contains(savedContext) { return true }
        guard let passage = transcriptPassage else { return false }
        return passage.formerPassageIDs.contains { id in
            word.contains(SavedWordContext(transcriptSession: passage.session, passageID: id, label: passage.label, text: context))
        }
    }

    /// The heading above the context in the definition sheet. A transcript passage shows when
    /// it was spoken ("Transcript · m:ss").
    public var contextHeading: String {
        switch source {
        case .verse: "VERSE CONTEXT"
        case .transcript(let passage): "TRANSCRIPT · \(TranscriptFormatting.timestamp(milliseconds: passage.startMs))"
        }
    }
}

extension AISelection {
    /// The dictionary reading and meanings, and the verse or transcript passage with where the
    /// word starts in it. A transcript word asks about spoken Mandarin.
    public init(_ word: WordSelection) {
        let definition = word.definition
        self.init(selectedText: word.text, reading: definition?.reading ?? "", glosses: definition?.glosses ?? [],
                  verseContext: word.context, verseContextSelectionStart: word.range.lowerBound,
                  language: .chineseCUV, isTranscript: word.transcriptPassage != nil)
    }

    /// Ordinary senses come first, then the first meaning of each namesake sense, so nothing is
    /// dropped. CC-CEDICT can put a namesake sense first (井 leads with "Jing, one of the 28
    /// constellations"), which left the well unpictured (#96). The definition sheet and the AI
    /// tools keep the dictionary's order.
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

    static func isNamesake(_ gloss: String) -> Bool {
        let lowered = gloss.lowercased()
        return lowered.hasPrefix("surname ")
            || lowered.firstMatch(of: /\b(constellations?|star signs?|zodiac|astronomy|asterism|lunar mansions?|township|county)\b/) != nil
    }
}
