import Foundation

enum ImageQueryAnchor {
    static func query(for selection: AISelection) -> String? {
        guard !selection.isTranscript, let passage = selection.verseContext, passage.contains(selection.selectedText),
              let primary = selection.glosses.first else { return nil }
        if selection.glosses == ["God"] {
            let otherGods = ["别的神", "别神", "众神", "诸神", "假神", "外邦", "別的神", "別神", "眾神", "諸神", "other gods", "false gods"]
            guard !otherGods.contains(where: { passage.localizedCaseInsensitiveContains($0) }) else { return nil }
            return "Christian God"
        }
        let name = primary.replacing(/(?i)\(name\)/, with: "").trimmingCharacters(in: .whitespaces)
        guard name.wholeMatch(of: /[A-Z][a-z]+(?:[ -][A-Z][a-z]+)?/) != nil, name != "God" else { return nil }
        return "biblical \(name)"
    }
}
