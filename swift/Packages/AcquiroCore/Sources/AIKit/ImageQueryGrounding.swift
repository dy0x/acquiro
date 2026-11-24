import Foundation

enum ImageQueryGrounding {
    enum Check: Equatable {
        case grounded
        case noAction
        case addsGod
        case ungrounded
    }

    struct Terms: Equatable {
        let words: [String]
        fileprivate let nouns: Set<String>
        fileprivate let verbs: Set<String>
        fileprivate let objects: Set<String>

        var isEmpty: Bool { words.isEmpty }
    }

    static func terms(for glosses: [String]) -> Terms {
        var words: [String] = []
        var nouns: Set<String> = []
        var verbs: Set<String> = []
        var objects: Set<String> = []
        for gloss in glosses.prefix(3) {
            for sense in cleaned(gloss).split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces).lowercased() }) {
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
        let isPast = (content[0].hasSuffix("ed") && stem(content[0]) != content[0]) || irregular[content[0]] != nil
        let leadingVerb = verb == 0 && !isPast
        let showsAction = words.contains { $0.count > 4 && $0.hasSuffix("ing") } || leadingVerb
        return tokens.count >= 2 && showsAction ? .grounded : .noAction
    }

    static func isGrounded(_ query: String, in terms: Terms) -> Bool { check(query, in: terms) == .grounded }

    private static func matches(_ token: String, _ term: String) -> Bool {
        if token == term { return true }
        if term.count >= 3, token.hasPrefix(term), derivations.contains(String(token.dropFirst(term.count))) { return true }
        guard min(token.count, term.count) >= 4 else { return false }
        return token.contains(term) || term.contains(token)
    }

    static func stem(_ word: String) -> String {
        var value = word.hasSuffix("'s") ? String(word.dropLast(2)) : word
        if value.count == 5, value.hasSuffix("ying") { return String(value.prefix(1)) + "ie" }
        if let base = irregular[value] { value = base }
        if value.hasSuffix("ence") || value.hasSuffix("ance") { value = String(value.dropLast(2)) + "t" }
        for suffix in ["ing", "ed", "es", "s"] where value.hasSuffix(suffix) && value.count - suffix.count >= 3 {
            if suffix == "s", value.hasSuffix("ss") { break }
            value = String(value.dropLast(suffix.count))
            break
        }
        if value.count > 3, value.hasSuffix("e") { value = String(value.dropLast()) }
        return value
    }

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

    private static let ignored: Set<String> = [
        "to", "be", "is", "are", "being", "the", "a", "an", "of", "in", "on", "for", "with", "and", "or", "as",
        "from", "by", "at", "into", "that", "this", "it", "its", "not", "also", "etc", "sth", "sb", "one",
        "one's", "oneself", "someone", "something", "has", "have", "do", "make", "get", "used", "see",
        "variant", "abbr", "archaic", "figurative", "fig", "coll", "lit", "old", "classifier", "very", "who", "which",
    ]
}
