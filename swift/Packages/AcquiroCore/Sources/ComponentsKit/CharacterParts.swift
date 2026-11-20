/// One leaf of an ideographic description sequence.
public enum Part: Hashable, Sendable {
    case component(Unicode.Scalar)
    /// The source's `？`: a part it does not know.
    case unknown

    /// The unknown marker as the source and Flutter write it (full-width question mark).
    public static let unknownText = "？"
    static let unknownScalar = Unicode.Scalar(0xFF1F)!

    public var text: String {
        switch self {
        case .component(let scalar): String(scalar)
        case .unknown: Self.unknownText
        }
    }
}

/// The parts the source gives for one character, from a validated IDS tree.
public struct CharacterParts: Hashable, Sendable {
    /// The dictionary (Unicode primary) radical. It need not be one of `parts`.
    public let radical: Unicode.Scalar
    /// The source's description sequence, kept as given.
    public let structure: String
    /// Leaves in reading order. A part can repeat.
    public let parts: [Part]
    /// True when at least one leaf is `？`.
    public let isPartial: Bool

    /// Validates the prefix tree before exposing any parts, as Flutter does: an operator
    /// takes two operands (three for ⿲ and ⿳), a leaf is a Han character, a radical or
    /// stroke, 〇 or `？`, the whole string must be consumed, and nesting stops at 32. It is
    /// never expanded recursively, because a source structure can contain the character
    /// itself. A malformed sequence, or the bare `？`, gives `nil`: no parts are invented.
    public init?(radical: Unicode.Scalar, ids: String) {
        let scalars = Array(ids.unicodeScalars)
        var cursor = 0
        var leaves: [Part] = []
        var partial = false

        func consume(depth: Int) -> Bool {
            guard cursor < scalars.count, depth <= 32 else { return false }
            let scalar = scalars[cursor]
            cursor += 1
            switch scalar.value {
            case 0x2FF0...0x2FFB:
                let arity = scalar.value == 0x2FF2 || scalar.value == 0x2FF3 ? 3 : 2
                for _ in 0..<arity {
                    if !consume(depth: depth + 1) { return false }
                }
                return true
            case 0xFF1F:
                partial = true
                leaves.append(.unknown)
            case 0x2E80...0x2FDF, 0x3007, 0x31C0...0x31EF:
                leaves.append(.component(scalar))
            default:
                guard HanCharacter.isHan(scalar) else { return false }
                leaves.append(.component(scalar))
            }
            return true
        }

        guard consume(depth: 0), cursor == scalars.count, !ids.unicodeScalars.elementsEqual([Part.unknownScalar]) else { return nil }
        self.radical = radical
        structure = ids
        parts = leaves
        isPartial = partial
    }
}
