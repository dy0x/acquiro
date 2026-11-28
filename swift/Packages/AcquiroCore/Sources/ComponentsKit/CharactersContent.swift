public enum ComponentsLoadState: Sendable {
    case loading
    case failed
    case loaded(CharacterComponents)
}

public enum CharactersContent: Sendable {
    case noSelection
    case loading
    case failed
    /// `showsCharacterSummaries` is true when the word has more than one Han character:
    /// only then does each character get its reading and first meaning beneath it.
    case breakdowns([CharacterBreakdown], showsCharacterSummaries: Bool)

    public init(selection text: String, components: ComponentsLoadState) {
        let characters = HanCharacter.selected(in: text)
        guard !characters.isEmpty else { self = .noSelection; return }
        switch components {
        case .loading: self = .loading
        case .failed: self = .failed
        case .loaded(let components):
            self = .breakdowns(characters.map(components.breakdown(of:)), showsCharacterSummaries: characters.count > 1)
        }
    }

    public static func needsComponents(selection text: String) -> Bool {
        !HanCharacter.selected(in: text).isEmpty
    }
}
