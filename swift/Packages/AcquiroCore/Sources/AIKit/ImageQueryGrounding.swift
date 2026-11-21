import Foundation

/// Whether a planned picture search still names the selected dictionary meaning.
///
/// The on-device model is small: it copied an example from its own prompt ("sheep" for 失,
/// "to lose") and pictured other words of the verse. A phrase must share a content word with
/// the meanings it was given, compared loosely ("praying" names "to pray", "sunlight" names
/// "light"). A phrase that names only a verb sense must show the action with an -ing form:
/// searched alone, "die" means dice, and "life lost" (for "to lose one's life") found
/// mortality charts. This checks meaning, not a particular source-language word.
enum ImageQueryGrounding {
    enum Check: Equatable {
        case grounded
        /// Names a verb meaning without showing the action: a bare verb, a past participle
        /// ("life lost", "Moses raised") or only the verb's object.
        case noAction
        /// Adds God or the Lord to a meaning that is not God ("God's affection" for "affection").
        case addsGod
        case ungrounded
    }

    struct Terms: Equatable {
        /// Content words of the meanings, as written, in order, for the retry instruction.
        let words: [String]
        fileprivate let nouns: Set<String>
        /// The verb of a "to …" meaning, and the words after it ("to lose one's life").
        fileprivate let verbs: Set<String>
        fileprivate let objects: Set<String>

        var isEmpty: Bool { words.isEmpty }
    }

    /// The content words of up to three meanings, the ones the prompt shows the model.
    static func terms(for glosses: [String]) -> Terms {
        var words: [String] = []
        var nouns: Set<String> = []
        var verbs: Set<String> = []
        var objects: Set<String> = []
        for gloss in glosses.prefix(3) {
            for sense in cleaned(gloss).split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces).lowercased() }) {
                // "to host (guests, visitors or clients)": the verb, then the things it acts on.
                // "to be afraid" describes a state, so it is read as an adjective.
                let isVerb = sense.hasPrefix("to ") && !sense.hasPrefix("to be ")
                var depth = 0
                var word = ""
                var sawVerb = false
                func take() {
                    defer { word = "" }
                    guard word.count >= 2, !ignored.contains(word) else { return }
                    if !words.contains(word) { words.append(word) }
                    if isVerb && depth == 0 {
                        if sawVerb { objects.insert(stem(word)) } else { verbs.insert(stem(word)) }
                        sawVerb = true
                    } else {
                        nouns.insert(stem(word))
                    }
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
        return Terms(words: words, nouns: nouns, verbs: verbs, objects: objects)
    }

    /// A meaning as the model should read it: no classifier note ("CL:頭|头[tóu]"), pinyin,
    /// Chinese cross-reference or "(name)" label, which it pictured as "head" and "David name".
    static func cleaned(_ gloss: String) -> String {
        gloss
            .replacing(/(?i)\(?CL:[^)]*\)?/, with: " ")
            .replacing(/\[[^\]]*\]/, with: " ")
            .replacing(/(?i)\(name\)/, with: " ")
            .replacing(/[^\x00-\x7F]+(?:\|[^\x00-\x7F]+)?/, with: " ")
            .replacing(/\(\s*\)/, with: " ")
            .replacing(/\s+([,;)])/) { String($0.output.1) }
            .replacing(/\s+/, with: " ")
            .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ",;")))
    }

    /// Whether `query` names one of the meanings. Meanings with no English content word
    /// cannot be checked, so they do not block a plan.
    static func check(_ query: String, in terms: Terms) -> Check {
        if terms.isEmpty { return .grounded }
        let words = query.lowercased().matches(of: /[a-z]+(?:'[a-z]+)?/).map(\.output).map(String.init)
        let content = words.filter { !ignored.contains($0) }
        let tokens = content.map(stem)
        if words.contains(where: { $0 == "god" || $0 == "god's" || $0 == "lord" || $0 == "lord's" }),
           !terms.nouns.contains("god"), !terms.nouns.contains("lord") { return .addsGod }
        if tokens.contains(where: { token in terms.nouns.contains { matches(token, $0) } }) { return .grounded }
        let verb = tokens.firstIndex { token in terms.verbs.contains { matches(token, $0) } }
        let object = tokens.contains { token in terms.objects.contains { matches(token, $0) } }
        guard verb != nil || object else { return .ungrounded }
        // A bare verb is a different English noun more often than not (die, fire, lose), and
        // "to love" is a quotation search, so grammar words do not count as a second word.
        // The action shows as an -ing form ("person praying") or a leading verb with its object
        // ("feed lambs"); a past form ("life lost", "Moses raised") shows a result, not the action.
        let isPast = (content[0].hasSuffix("ed") && stem(content[0]) != content[0]) || irregular[content[0]] != nil
        let leadingVerb = verb == 0 && !isPast
        let showsAction = words.contains { $0.count > 4 && $0.hasSuffix("ing") } || leadingVerb
        return tokens.count >= 2 && showsAction ? .grounded : .noAction
    }

    static func isGrounded(_ query: String, in terms: Terms) -> Bool { check(query, in: terms) == .grounded }

    private static func matches(_ token: String, _ term: String) -> Bool {
        if token == term { return true }
        // "joyful" and "pitying" name "joy" and "pity", which are too short to compare loosely.
        if term.count >= 3, token.hasPrefix(term), derivations.contains(String(token.dropFirst(term.count))) { return true }
        guard min(token.count, term.count) >= 4 else { return false }
        return token.contains(term) || term.contains(token)
    }

    /// A light English stem: enough that "guests", "praying" and "losing" meet "guest",
    /// "pray" and "lose", without a dictionary.
    static func stem(_ word: String) -> String {
        var value = word.hasSuffix("'s") ? String(word.dropLast(2)) : word
        // "dying", "lying" and "tying" are the -ing forms of "die", "lie" and "tie".
        if value.count == 5, value.hasSuffix("ying") { return String(value.prefix(1)) + "ie" }
        if let base = irregular[value] { value = base }
        // "patience" and "confidence" meet "patient" and "confident".
        if value.hasSuffix("ence") || value.hasSuffix("ance") { value = String(value.dropLast(2)) + "t" }
        for suffix in ["ing", "ed", "es", "s"] where value.hasSuffix(suffix) && value.count - suffix.count >= 3 {
            if suffix == "s", value.hasSuffix("ss") { break }
            value = String(value.dropLast(suffix.count))
            break
        }
        if value.count > 3, value.hasSuffix("e") { value = String(value.dropLast()) }
        return value
    }

    /// Common irregular past forms, so "life lost" is read as "lose" without its action.
    private static let irregular: [String: String] = [
        "lost": "lose", "dead": "die", "fallen": "fall", "given": "give", "gave": "give",
        "taken": "take", "took": "take", "seen": "see", "risen": "rise",
        "eaten": "eat", "ate": "eat", "born": "bear", "borne": "bear", "sown": "sow",
        "built": "build", "fed": "feed", "kept": "keep", "slain": "slay", "slew": "slay",
        "forgiven": "forgive", "forgave": "forgive", "sung": "sing", "sang": "sing", "wept": "weep",
        "spoken": "speak", "spoke": "speak", "written": "write", "wrote": "write", "broken": "break",
        "struck": "strike", "thrown": "throw", "threw": "throw", "drunk": "drink", "drank": "drink",
    ]

    private static let derivations: Set<String> = ["ful", "fully", "ous", "ly", "y", "ness", "er", "ish", "ive"]

    /// Grammar and dictionary-format words that name nothing to picture.
    private static let ignored: Set<String> = [
        "to", "be", "is", "are", "being", "the", "a", "an", "of", "in", "on", "for", "with", "and", "or", "as",
        "from", "by", "at", "into", "that", "this", "it", "its", "not", "also", "etc", "sth", "sb", "one",
        "one's", "oneself", "someone", "something", "has", "have", "do", "make", "get", "used", "see",
        "variant", "abbr", "archaic", "figurative", "fig", "coll", "lit", "old", "classifier", "very", "who", "which",
    ]
}
