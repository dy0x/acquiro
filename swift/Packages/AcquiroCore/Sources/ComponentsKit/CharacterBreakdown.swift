/// What the Characters section shows for one Han character: Flutter's
/// `CharacterComponentsView` decisions and wording, as data for a view to draw.
///
/// Nothing here claims a semantic role, a phonetic role or an origin for a part.
public struct CharacterBreakdown: Sendable, Equatable {
    /// A tappable component, or the muted `？` for a part the source does not know.
    public struct Chip: Sendable, Equatable {
        public let part: Part
        /// True when the part is the dictionary radical.
        public let isRadical: Bool

        /// "礻 · radical" for the radical, the bare part otherwise, "？" when unknown.
        public var label: String {
            isRadical ? "\(part.text) · radical" : part.text
        }
        /// Unknown parts are shown but cannot be tapped.
        public var isTappable: Bool { part != .unknown }
    }

    /// A line under the chips, in the order Flutter shows them.
    public enum Note: Sendable, Equatable {
        case dictionaryRadical(Unicode.Scalar)
        case someComponentsUnknown
        case noSmallerParts

        public var text: String {
            switch self {
            case .dictionaryRadical(let radical): ComponentsText.dictionaryRadical(radical)
            case .someComponentsUnknown: ComponentsText.someComponentsUnknown
            case .noSmallerParts: ComponentsText.noSmallerParts
            }
        }
    }

    public enum Content: Sendable, Equatable {
        /// Chips in reading order, repeats kept.
        case components([Chip])
        /// The record exists but every part is unknown.
        case breakdownUnavailable
        /// No record, or its decomposition is unknown, malformed or unsupported.
        case unavailable

        /// The sentence shown instead of chips.
        public var message: String? {
            switch self {
            case .components: nil
            case .breakdownUnavailable: ComponentsText.breakdownUnavailable
            case .unavailable: ComponentsText.unavailable
            }
        }
    }

    public let character: HanCharacter
    public let content: Content
    public let notes: [Note]

    init(character: HanCharacter, parts: CharacterParts?, radical: Unicode.Scalar?) {
        self.character = character
        guard let parts else {
            content = .unavailable
            notes = radical.map { [.dictionaryRadical($0)] } ?? []
            return
        }
        let radicalPart = Part.component(parts.radical)
        var notes: [Note] = []
        if parts.parts.allSatisfy({ $0 == .unknown }) {
            content = .breakdownUnavailable
        } else {
            content = .components(parts.parts.map { Chip(part: $0, isRadical: $0 == radicalPart) })
        }
        if !parts.parts.contains(radicalPart) { notes.append(.dictionaryRadical(parts.radical)) }
        if parts.isPartial, parts.parts.contains(where: { $0 != .unknown }) { notes.append(.someComponentsUnknown) }
        // By scalars: String == would equate a compatibility ideograph with its unified twin.
        if parts.structure.unicodeScalars.elementsEqual([character.scalar]) { notes.append(.noSmallerParts) }
        self.notes = notes
    }
}

/// Flutter's wording for the Characters section, verbatim.
public enum ComponentsText {
    public static let noSelection = "Select a Chinese character to see its components."
    public static let loadFailed = "Component data could not be loaded."
    public static let retry = "Retry"
    public static let breakdownUnavailable = "Component breakdown unavailable."
    public static let unavailable = "Components unavailable in this dataset."
    public static let someComponentsUnknown = "Some components are unknown."
    public static let noSmallerParts = "No smaller parts supplied by the source."
    public static func dictionaryRadical(_ radical: Unicode.Scalar) -> String { dictionaryRadical(String(radical)) }
    public static func dictionaryRadical(_ text: String) -> String { "Dictionary radical: \(text)" }

    // The alert a tapped component opens.
    public static let close = "Close"
    public static let dictionaryLoading = "Dictionary is loading. Please try again."
    public static let dictionaryFailed = "Dictionary could not be loaded."
    public static let noEntry = "No dictionary entry available for this component."
    /// The alert body: the caution, a blank line, then the reading and meanings (or one of
    /// the states above).
    public static func componentAlertMessage(meaning: String) -> String {
        "Standalone dictionary entry. Its meaning may not explain its role in this character.\n\n\(meaning)"
    }
}
