import Foundation

/// Whether a planned picture search still names the selected dictionary meaning.
///
/// The on-device model is small: it copied an example from its own prompt ("sheep" for 失,
/// "to lose") and pictured other words of the verse. A phrase must share a content word with
/// the meanings it was given, compared loosely ("praying" names "to pray", "sunlight" names
/// "light"). A one-word phrase that only names a verb sense is not enough either: searched
/// alone, "die" means dice. This checks meaning, not a particular source-language word.
enum ImageQueryGrounding {
    struct Terms: Equatable {
        /// Content words of the meanings, as written, in order, for the retry instruction.
        let words: [String]
        fileprivate let nouns: Set<String>
        fileprivate let verbs: Set<String>

        var isEmpty: Bool { words.isEmpty }
    }

    /// The content words of up to three meanings, the ones the prompt shows the model.
    static func terms(for glosses: [String]) -> Terms {
        var words: [String] = []
        var nouns: Set<String> = []
        var verbs: Set<String> = []
        for gloss in glosses.prefix(3) {
            let cleaned = gloss
                .replacing(/(?i)CL:[^)\]]*/, with: " ")
                .replacing(/\[[^\]]*\]/, with: " ")
            for sense in cleaned.split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces).lowercased() }) {
                // "to host (guests, visitors or clients)": the verb, then the things it acts on.
                let isVerb = sense.hasPrefix("to ")
                var depth = 0
                var word = ""
                func take() {
                    defer { word = "" }
                    guard word.count >= 2, !ignored.contains(word) else { return }
                    if !words.contains(word) { words.append(word) }
                    if isVerb && depth == 0 { verbs.insert(stem(word)) } else { nouns.insert(stem(word)) }
                }
                for character in sense + " " {
                    if character.isASCII, character.isLetter || (character == "'" && !word.isEmpty) {
                        word.append(character)
                        continue
                    }
                    take()
                    if character == "(" { depth += 1 } else if character == ")" { depth = max(0, depth - 1) }
                }
            }
        }
        return Terms(words: words, nouns: nouns, verbs: verbs)
    }

    /// True when `query` names one of the meanings. Meanings with no English content word
    /// cannot be checked, so they do not block a plan.
    static func isGrounded(_ query: String, in terms: Terms) -> Bool {
        if terms.isEmpty { return true }
        let tokens = query.lowercased().matches(of: /[a-z]+(?:'[a-z]+)?/).map(\.output).map(String.init)
            .filter { !ignored.contains($0) }.map(stem)
        let namesNoun = tokens.contains { token in terms.nouns.contains { matches(token, $0) } }
        let namesVerb = tokens.contains { token in terms.verbs.contains { matches(token, $0) } }
        if namesNoun { return true }
        // A bare verb is a different English noun more often than not (die, fire, lose), and
        // "to love" is a quotation search, so grammar words do not count as a second word.
        return namesVerb && tokens.count >= 2
    }

    private static func matches(_ token: String, _ term: String) -> Bool {
        if token == term { return true }
        guard min(token.count, term.count) >= 4 else { return false }
        return token.contains(term) || term.contains(token)
    }

    /// A light English stem: enough that "guests", "praying" and "losing" meet "guest",
    /// "pray" and "lose", without a dictionary.
    static func stem(_ word: String) -> String {
        var value = word.hasSuffix("'s") ? String(word.dropLast(2)) : word
        for suffix in ["ing", "ed", "es", "s"] where value.hasSuffix(suffix) && value.count - suffix.count >= 3 {
            if suffix == "s", value.hasSuffix("ss") { break }
            value = String(value.dropLast(suffix.count))
            break
        }
        if value.count > 3, value.hasSuffix("e") { value = String(value.dropLast()) }
        return value
    }

    /// Grammar and dictionary-format words that name nothing to picture.
    private static let ignored: Set<String> = [
        "to", "be", "is", "are", "being", "the", "a", "an", "of", "in", "on", "for", "with", "and", "or", "as",
        "from", "by", "at", "into", "that", "this", "it", "its", "not", "also", "etc", "sth", "sb", "one",
        "one's", "oneself", "someone", "something", "has", "have", "do", "make", "get", "used", "see",
        "variant", "abbr", "archaic", "figurative", "fig", "coll", "lit", "old", "classifier", "very", "who", "which",
    ]
}
