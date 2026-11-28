/// A reading and short meaning from the bundled components file, shown beside a part or
/// radical. Either can be missing, never both.
public struct Gloss: Sendable, Equatable {
    /// Every reading the source gives, "lè, yuè".
    public let reading: String?
    public let meaning: String?

    public init?(reading: String?, meaning: String?) {
        let reading = reading.flatMap { $0.isEmpty ? nil : $0 }
        let meaning = meaning.flatMap { $0.isEmpty ? nil : $0 }
        guard reading != nil || meaning != nil else { return nil }
        self.reading = reading
        self.meaning = meaning
    }
}

public struct CharacterBreakdown: Sendable, Equatable {
    public struct Component: Sendable, Equatable {
        public let part: Part
        public let isRadical: Bool
        /// Nil for an unknown part, or a part the source gives no reading or meaning for.
        public let gloss: Gloss?
    }

    /// The dictionary (Unicode primary) radical, which need not be one of the parts.
    public struct Radical: Sendable, Equatable {
        public let scalar: Unicode.Scalar
        public let gloss: Gloss?

        public init(scalar: Unicode.Scalar, gloss: Gloss?) {
            self.scalar = scalar
            self.gloss = gloss
        }
    }

    public enum Note: Sendable, Equatable {
        case someComponentsUnknown
        case noSmallerParts

        public var text: String {
            switch self {
            case .someComponentsUnknown: ComponentsText.someComponentsUnknown
            case .noSmallerParts: ComponentsText.noSmallerParts
            }
        }
    }

    public enum Content: Sendable, Equatable {
        /// Components in reading order, repeats kept.
        case components([Component])
        /// The record exists but every part is unknown.
        case breakdownUnavailable
        /// No record, or its decomposition is unknown, malformed or unsupported.
        case unavailable

        public var message: String? {
            switch self {
            case .components: nil
            case .breakdownUnavailable: ComponentsText.breakdownUnavailable
            case .unavailable: ComponentsText.unavailable
            }
        }
    }

    public let character: HanCharacter
    /// Nil only when the character has no record at all.
    public let radical: Radical?
    public let content: Content
    public let notes: [Note]

    init(character: HanCharacter, parts: CharacterParts?, radical: Unicode.Scalar?, gloss: (Unicode.Scalar) -> Gloss?) {
        self.character = character
        self.radical = radical.map { Radical(scalar: $0, gloss: gloss($0)) }
        guard let parts else {
            content = .unavailable
            notes = []
            return
        }
        let radicalPart = Part.component(parts.radical)
        var notes: [Note] = []
        if parts.parts.allSatisfy({ $0 == .unknown }) {
            content = .breakdownUnavailable
        } else {
            content = .components(parts.parts.map { part in
                let gloss: Gloss? = switch part {
                case .component(let scalar): gloss(scalar)
                case .unknown: nil
                }
                return Component(part: part, isRadical: part == radicalPart, gloss: gloss)
            })
        }
        if parts.isPartial, parts.parts.contains(where: { $0 != .unknown }) { notes.append(.someComponentsUnknown) }
        // By scalars: String == would equate a compatibility ideograph with its unified twin.
        if parts.structure.unicodeScalars.elementsEqual([character.scalar]) { notes.append(.noSmallerParts) }
        self.notes = notes
    }
}

public enum ComponentsText {
    public static let noSelection = "Select a Chinese character to see its components."
    public static let loadFailed = "Component data could not be loaded."
    public static let retry = "Retry"
    public static let breakdownUnavailable = "Component breakdown unavailable."
    public static let unavailable = "Components unavailable in this dataset."
    public static let someComponentsUnknown = "Some parts are not in the dictionary's data."
    public static let noSmallerParts = "No smaller parts supplied by the source."
    public static let radical = "Radical"
    public static let components = "Components"
    /// Beside a ？ part.
    public static let unknownPart = "Not in the dictionary's data."
    /// Beside a part the source has no reading or meaning for.
    public static let noGloss = "No reading or meaning in the dictionary's data."
}
