/// A top-level section of the definition sheet, as a chip in Flutter's section strip.
///
/// External sources are not a section: Flutter lists them at the bottom of Meaning. A new
/// section is a case here, its place in `available(isChinese:aiEnabled:)`, and its view in the
/// sheet's content switch; the picker appears by itself once two are available.
public enum DefinitionSection: Hashable, Sendable, CaseIterable {
    case meaning
    case characters
    /// Pictures for the word, from Bing or Wikimedia, with the on-device model choosing the search.
    case images
    /// Explain, Examples, Sentence breakdown and Translate, behind one chip as in Flutter.
    case ai

    /// The chip label, as Flutter's `_SectionChip`.
    public var title: String {
        switch self {
        case .meaning: "Meaning"
        case .characters: "Characters"
        case .images: "Images"
        case .ai: "AI"
        }
    }

    /// The sections a selection offers, in the strip's order. Flutter's `_visibleSections`
    /// is Meaning, then Characters for any Chinese selection (even one with no Han, which
    /// then says so), then Images and AI when AI features are on.
    ///
    /// `aiEnabled` is the AI Powered switch alone, as in Flutter: a missing key or model
    /// still offers AI and Images, and each section says what is missing.
    public static func available(isChinese: Bool, aiEnabled: Bool) -> [DefinitionSection] {
        (isChinese ? [.meaning, .characters] : [.meaning]) + (aiEnabled ? [.images, .ai] : [])
    }
}

/// Which section the sheet shows, following Flutter's `DefinitionPanelController`.
///
/// Opening the sheet goes back to the first section (`openPanel` defaults to the
/// dictionary). While the sheet stays open, moving to another word keeps the reader's
/// choice; in Flutter that is previous and next. Here the reader stays live behind the
/// sheet, so tapping another word while it is open counts as moving too. If the chosen
/// section is not offered for the new word, the first one shows, and the choice comes
/// back when a word offers it again.
///
/// Generic so the rules can be tested with more than the one section built so far.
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

    /// The section to show.
    public var active: Section { available.contains(chosen) ? chosen : available[0] }

    /// Flutter shows the strip only when there is more than one section.
    public var showsPicker: Bool { available.count > 1 }

    /// The sheet opened on a word: back to the first section.
    public mutating func opened(offering sections: [Section]) {
        replaceAvailable(with: sections)
        chosen = available[0]
    }

    /// Another word while the sheet stays open: the choice is kept.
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
