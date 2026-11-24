public enum DefinitionSection: Hashable, Sendable, CaseIterable {
    case meaning
    case characters
    case images
    case ai

    public var title: String {
        switch self {
        case .meaning: "Meaning"
        case .characters: "Characters"
        case .images: "Images"
        case .ai: "AI"
        }
    }

    /// The sections a selection offers, in the strip's order. `aiEnabled` is the AI Powered
    /// switch alone: a missing key or model still offers AI and Images, and each section says
    /// what is missing.
    public static func available(isChinese: Bool, aiEnabled: Bool) -> [DefinitionSection] {
        (isChinese ? [.meaning, .characters] : [.meaning]) + (aiEnabled ? [.images, .ai] : [])
    }
}

/// Opening the sheet goes back to the first section. While the sheet stays open, moving to
/// another word keeps the reader's choice. If the chosen section is not offered for the new
/// word, the first one shows, and the choice comes back when a word offers it again.
public struct SectionState<Section: Hashable & Sendable>: Equatable, Sendable {
    /// The sections offered for the current word, never empty. The first is the default.
    public private(set) var available: [Section]
    private var chosen: Section

    /// `available` must not be empty; its first section is shown.
    public init(available: [Section]) {
        precondition(!available.isEmpty, "A definition sheet always has a section")
        self.available = available
        chosen = available[0]
    }

    public var active: Section { available.contains(chosen) ? chosen : available[0] }

    public var showsPicker: Bool { available.count > 1 }

    public mutating func opened(offering sections: [Section]) {
        replaceAvailable(with: sections)
        chosen = available[0]
    }

    public mutating func moved(offering sections: [Section]) {
        replaceAvailable(with: sections)
    }

    /// The reader picked a section. A section the word does not offer is ignored.
    public mutating func select(_ section: Section) {
        guard available.contains(section) else { return }
        chosen = section
    }

    private mutating func replaceAvailable(with sections: [Section]) {
        precondition(!sections.isEmpty, "A definition sheet always has a section")
        available = sections
    }
}
