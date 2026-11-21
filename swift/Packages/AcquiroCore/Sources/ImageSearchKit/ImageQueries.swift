import Foundation

/// Picture searches made from the dictionary meanings, for when the on-device model cannot
/// plan one. Port of Flutter's `_buildQueries` and `_englishGlossForSearch`.
public enum ImageQueries {
    /// Up to three cleaned meanings, then the selection itself if it is plain ASCII and no
    /// meaning gave anything. "sheep; goat" gives "sheep"; "to separate" gives "separate".
    public static func suggestions(glosses: [String], selectedText: String) -> [String] {
        var queries: [String] = []
        var seen: Set<String> = []
        func add(_ value: String) {
            let normalized = value.replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces)
            guard normalized.count >= 2, seen.insert(normalized.lowercased()).inserted else { return }
            queries.append(normalized)
        }
        for gloss in glosses {
            add(searchText(forGloss: gloss))
            if queries.count >= 3 { break }
        }
        let selected = selectedText.trimmingCharacters(in: .whitespacesAndNewlines)
        if queries.isEmpty, selected.wholeMatch(of: /[A-Za-z0-9\s-]+/) != nil { add(selected) }
        return Array(queries.prefix(4))
    }

    /// The dictionary search to use when planning failed, or nil when the first meaning is
    /// qualified, a proper name, a verb or not plain English. Cleaning drops qualifiers, so
    /// searching "Lot (nephew of Abraham)" would show car parks; Flutter shows nothing rather
    /// than the wrong sense. Cleaning also drops "to", which turns a verb into another noun:
    /// "to die" searched "die" and found dice. Cross-references ("see 平安區…") are not meanings.
    public static func fallback(glosses: [String], selectedText: String) -> ImageSearchQuery? {
        let first = (glosses.first ?? "")
            .replacing(/(?i)\(CL:[^)]*\)/, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = first.lowercased()
        guard !first.isEmpty, first.firstMatch(of: /[A-Z()\[\]|]/) == nil,
              first.unicodeScalars.allSatisfy(\.isASCII),
              !["to ", "see ", "variant ", "classifier "].contains(where: lowered.hasPrefix),
              let query = suggestions(glosses: glosses, selectedText: selectedText).first, !query.isEmpty else { return nil }
        return ImageSearchQuery(query, kind: .dictionary)
    }

    static func searchText(forGloss gloss: String) -> String {
        var value = gloss.lowercased()
        for separator in ["/", ";", ",", ":"] {
            if let index = value.firstIndex(of: Character(separator)) { value = String(value[..<index]) }
        }
        value = value
            .replacing(/\([^)]*\)/, with: " ")
            .replacing(/\b(figurative|abbr|archaic|variant)\b\.?/.wordBoundaryKind(.simple), with: " ")
            .replacing(/\b(to be|to|be|being|there is)\b/.wordBoundaryKind(.simple), with: " ")
            .replacing(/[^a-z0-9\s-]/, with: " ")
            .replacing(/\s+/, with: " ")
            .trimmingCharacters(in: .whitespaces)
        let tokens = value.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
            .drop { stopwords.contains($0) }
            .filter { !$0.isEmpty }
            .prefix(8)
        return tokens.joined(separator: " ")
    }

    private static let stopwords: Set<String> = [
        "the", "a", "an", "of", "in", "on", "for", "with", "and", "or", "as", "from", "by", "at", "into",
        "that", "this", "it", "he", "she", "they", "his", "her", "its", "not", "also", "etc",
    ]
}
