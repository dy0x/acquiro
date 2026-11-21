import Foundation

/// Preserve an unambiguous dictionary identity before asking a model for a depiction.
/// These are meaning rules, not substitutions for particular source-language characters.
enum ImageQueryAnchor {
    static func query(for selection: AISelection) -> String? {
        guard !selection.isTranscript, let passage = selection.verseContext, passage.contains(selection.selectedText),
              let primary = selection.glosses.first else { return nil }
        if selection.glosses == ["God"] {
            // The dictionary's God override is not itself contextual disambiguation. Be conservative
            // when a verse explicitly discusses other gods; keep that case with the contextual planner.
            let otherGods = ["别的神", "别神", "众神", "诸神", "假神", "外邦", "別的神", "別神", "眾神", "諸神", "other gods", "false gods"]
            guard !otherGods.contains(where: { passage.localizedCaseInsensitiveContains($0) }) else { return nil }
            return "Christian God"
        }
        // A person or place in a verse: "(name) David", "Peter (name)", "Jerusalem". Searched alone,
        // a name finds lettering and namesakes, and the model added "name" or an unrelated detail;
        // "biblical David" finds the biblical figure. Names with any other qualifier ("Leo (star
        // sign)", "Jing, one of the 28 constellations") are left to the planner.
        let name = primary.replacing(/(?i)\(name\)/, with: "").trimmingCharacters(in: .whitespaces)
        guard name.wholeMatch(of: /[A-Z][a-z]+(?:[ -][A-Z][a-z]+)?/) != nil, name != "God" else { return nil }
        return "biblical \(name)"
    }
}
