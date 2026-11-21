import Foundation

/// Preserve an unambiguous dictionary identity before asking a model for a depiction.
/// This is a meaning rule, not a substitution for a particular source-language character.
enum ImageQueryAnchor {
    static func query(for selection: AISelection) -> String? {
        guard !selection.isTranscript, selection.glosses == ["God"],
              let passage = selection.verseContext, passage.contains(selection.selectedText) else { return nil }
        // The dictionary's God override is not itself contextual disambiguation. Be conservative
        // when a verse explicitly discusses other gods; keep that case with the contextual planner.
        let otherGods = ["别的神", "别神", "众神", "诸神", "假神", "外邦", "別的神", "別神", "眾神", "諸神", "other gods", "false gods"]
        guard !otherGods.contains(where: { passage.localizedCaseInsensitiveContains($0) }) else { return nil }
        return "Christian God"
    }
}
