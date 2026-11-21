/// Where the components file is: still loading, failed, or ready.
public enum ComponentsLoadState: Sendable {
    case loading
    case failed
    case loaded(CharacterComponents)
}

/// What the Characters section shows for a selected word, in the order Flutter's
/// `CharacterComponentsView` decides it: a selection with no Han says so before anything
/// loads, then the file's loading or failure state, then one breakdown per character.
public enum CharactersContent: Sendable {
    /// No Han in the selection: ``ComponentsText/noSelection``.
    case noSelection
    case loading
    /// ``ComponentsText/loadFailed`` with a Retry button.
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

    /// Whether the components file is needed at all. Flutter never loads it for a
    /// selection with no Han.
    public static func needsComponents(selection text: String) -> Bool {
        !HanCharacter.selected(in: text).isEmpty
    }
}

/// What the dictionary says about a tapped component, for its alert.
public enum ComponentEntry: Sendable, Equatable {
    case dictionaryLoading
    case dictionaryFailed
    case noEntry
    /// The entry's reading and meanings, one per line.
    case entry(lines: [String])

    /// The alert body: Flutter's caution, a blank line, then this.
    public var alertMessage: String {
        let meaning = switch self {
        case .dictionaryLoading: ComponentsText.dictionaryLoading
        case .dictionaryFailed: ComponentsText.dictionaryFailed
        case .noEntry: ComponentsText.noEntry
        case .entry(let lines): lines.joined(separator: "\n")
        }
        return ComponentsText.componentAlertMessage(meaning: meaning)
    }
}

extension CharacterBreakdown.Chip {
    /// ``label`` with the part drawn as `glyph`, for a part the font cannot draw.
    public func label(showing glyph: String) -> String {
        isRadical ? "\(glyph) · radical" : glyph
    }
}

extension CharacterBreakdown.Note {
    /// ``text`` with the radical drawn as `glyph`, for a radical the font cannot draw.
    public func text(showingRadical glyph: (Unicode.Scalar) -> String) -> String {
        switch self {
        case .dictionaryRadical(let radical): ComponentsText.dictionaryRadical(glyph(radical))
        default: text
        }
    }
}
