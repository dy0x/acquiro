import SettingsKit

/// A passage a word was saved from: the verse text as the reader showed it, and its reference.
public struct SavedWordContext: Codable, Hashable, Sendable {
    public let reference: LibraryReference
    public let text: String

    public init(reference: LibraryReference, text: String) { self.reference = reference; self.text = text }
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

    /// Whether this word was already saved from the verse, whatever its text was then.
    public func contains(_ context: SavedWordContext) -> Bool {
        contexts.contains { $0.reference == context.reference }
    }
}

/// The reader's saved words, in the order they were first saved. Stored apart from saved verses.
public struct SavedWords: Codable, Equatable, Sendable {
    public private(set) var words: [SavedWord]

    public init() { words = [] }

    public func word(for entry: SavedWordEntry) -> SavedWord? { words.first { $0.id == entry.id } }

    /// A new word is appended; a saved word gains the passage after its others. Nil when the
    /// word was already saved from this verse.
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
