import Foundation
import SettingsKit

/// Where a word was saved from, with its text as it was shown: a verse with its reference,
/// or a Listen transcript line with the label it was shown under.
public struct SavedWordContext: Codable, Hashable, Sendable {
    public enum Source: Hashable, Sendable {
        case verse(LibraryReference)
        /// A transcript passage, by session and passage id. The label is how it was shown
        /// when saved, such as "Listening · 23 Nov 2026 at 10:02 · 1:05".
        case transcript(session: UUID, passageID: String, label: String)
    }

    public let source: Source
    public let text: String

    public init(reference: LibraryReference, text: String) { source = .verse(reference); self.text = text }

    public init(transcriptSession session: UUID, passageID: String, label: String, text: String) {
        source = .transcript(session: session, passageID: passageID, label: label)
        self.text = text
    }

    /// The verse, which Reading can open. Nil for a transcript passage.
    public var reference: LibraryReference? {
        if case .verse(let reference) = source { reference } else { nil }
    }

    /// The label a transcript passage was saved with. Nil for a verse.
    public var transcriptLabel: String? {
        if case .transcript(_, _, let label) = source { label } else { nil }
    }

    /// Whether both are the same verse, or the same transcript passage, whatever the text or
    /// label was when each was saved.
    func isSamePassage(as other: Self) -> Bool {
        switch (source, other.source) {
        case let (.verse(lhs), .verse(rhs)): lhs == rhs
        case let (.transcript(lhsSession, lhsPassage, _), .transcript(rhsSession, rhsPassage, _)):
            lhsSession == rhsSession && lhsPassage == rhsPassage
        default: false
        }
    }

    private enum CodingKeys: String, CodingKey { case reference, transcript, text }
    private struct Transcript: Codable { let session: UUID; let passageID: String; let label: String }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decode(String.self, forKey: .text)
        if let transcript = try container.decodeIfPresent(Transcript.self, forKey: .transcript) {
            source = .transcript(session: transcript.session, passageID: transcript.passageID, label: transcript.label)
        } else {
            source = .verse(try container.decode(LibraryReference.self, forKey: .reference))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .text)
        switch source {
        case .verse(let reference): try container.encode(reference, forKey: .reference)
        case let .transcript(session, passageID, label):
            try container.encode(Transcript(session: session, passageID: passageID, label: label), forKey: .transcript)
        }
    }
}

/// What lookup shows for a word when it is saved: the word, its pinyin and its meanings.
public struct SavedWordEntry: Equatable, Sendable {
    public let word: String
    public let pinyin: String
    public let definition: [String]

    public init(word: String, pinyin: String, definition: [String]) {
        self.word = word; self.pinyin = pinyin; self.definition = definition
    }

    /// Saved words are keyed by word plus pronunciation, so 行 xíng and 行 háng stay apart.
    public var id: String { "\(word)|\(pinyin)" }
}

/// A saved word: the definition as it was when first saved, and every passage it was saved
/// from, oldest first.
public struct SavedWord: Codable, Equatable, Sendable, Identifiable {
    public let word: String
    public let pinyin: String
    public let definition: [String]
    public internal(set) var contexts: [SavedWordContext]

    public var id: String { SavedWordEntry(word: word, pinyin: pinyin, definition: definition).id }

    /// Where it was saved from: "2 verses", "1 line", or "2 verses and 1 line" when it was
    /// saved from both, since a transcript line is not a verse.
    public var contextCount: String {
        let verses = contexts.count { $0.reference != nil }
        let lines = contexts.count - verses
        func count(_ number: Int, _ noun: String) -> String { "\(number) \(noun)\(number == 1 ? "" : "s")" }
        switch (verses, lines) {
        case (_, 0): return count(verses, "verse")
        case (0, _): return count(lines, "line")
        default: return "\(count(verses, "verse")) and \(count(lines, "line"))"
        }
    }

    /// Whether this word was already saved from the passage, whatever its text was then.
    public func contains(_ context: SavedWordContext) -> Bool {
        contexts.contains { $0.isSamePassage(as: context) }
    }
}

/// The reader's saved words, in the order they were first saved. Stored apart from saved verses.
public struct SavedWords: Codable, Equatable, Sendable {
    public private(set) var words: [SavedWord]

    public init() { words = [] }

    public func word(for entry: SavedWordEntry) -> SavedWord? { words.first { $0.id == entry.id } }

    /// A new word is appended; a saved word gains the passage after its others. Nil when the
    /// word was already saved from this passage.
    public func saving(_ entry: SavedWordEntry, from context: SavedWordContext) -> Self? {
        var result = self
        if let index = words.firstIndex(where: { $0.id == entry.id }) {
            guard !words[index].contains(context) else { return nil }
            result.words[index].contexts.append(context)
        } else {
            result.words.append(SavedWord(word: entry.word, pinyin: entry.pinyin, definition: entry.definition, contexts: [context]))
        }
        return result
    }

    /// The words without `id`, and what `restoring` needs to put it back; nil if not saved.
    public func removing(id: String) -> (words: Self, removal: SavedWordRemoval)? {
        guard let position = words.firstIndex(where: { $0.id == id }) else { return nil }
        var result = self
        let word = result.words.remove(at: position)
        return (result, SavedWordRemoval(word: word, position: position))
    }

    /// Puts a removed word back at its old place. Nil if the word has been saved again since.
    public func restoring(_ removal: SavedWordRemoval) -> Self? {
        guard !words.contains(where: { $0.id == removal.word.id }) else { return nil }
        var result = self
        result.words.insert(removal.word, at: min(removal.position, words.count))
        return result
    }
}

public struct SavedWordRemoval: Equatable, Sendable {
    let word: SavedWord
    let position: Int
}

public typealias UserDefaultsSavedWordsStore = UserDefaultsCodableStore<SavedWords>
public typealias InMemorySavedWordsStore = InMemoryCodableStore<SavedWords>

/// Every edit starts from what the store holds now, never a cached copy, so no write undoes
/// another. A store that cannot be read is never written.
@MainActor public struct SavedWordsEditor {
    public enum Failure: Error, Equatable {
        /// The store holds data that does not decode. It was not written.
        case unreadable
        /// The edit did not apply: the passage was already saved, or the word is not there.
        case unchanged
        case writeFailed
    }

    private let store: any CodableStore<SavedWords>

    public init(store: any CodableStore<SavedWords>) { self.store = store }

    /// The store as it is now; empty when never written.
    public func current() throws(Failure) -> SavedWords {
        do { return try store.load() ?? SavedWords() } catch { throw .unreadable }
    }

    public func save(_ entry: SavedWordEntry, from context: SavedWordContext) throws(Failure) -> SavedWords {
        try edit { $0.saving(entry, from: context).map { ($0, ()) } }.words
    }

    public func remove(id: String) throws(Failure) -> (words: SavedWords, removal: SavedWordRemoval) {
        let (words, removal) = try edit { $0.removing(id: id) }
        return (words, removal)
    }

    public func restore(_ removal: SavedWordRemoval) throws(Failure) -> SavedWords {
        try edit { $0.restoring(removal).map { ($0, ()) } }.words
    }

    private func edit<Result>(_ change: (SavedWords) -> (SavedWords, Result)?) throws(Failure) -> (words: SavedWords, result: Result) {
        guard let (updated, result) = change(try current()) else { throw .unchanged }
        do { try store.save(updated) } catch { throw .writeFailed }
        return (updated, result)
    }
}
