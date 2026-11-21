/// A Unicode scalar in one of the Han blocks Flutter's `isHan` accepts: Extension A,
/// the unified ideographs, the compatibility ideographs and Extensions B to G.
///
/// It is a scalar, not a `Character` or `String`: a supplementary-plane ideograph is one
/// scalar and two UTF-16 units, and Swift `String` equality treats a compatibility
/// ideograph as equal to its unified twin, which Dart's does not.
public struct HanCharacter: Hashable, Sendable {
    public let scalar: Unicode.Scalar

    public init?(_ scalar: Unicode.Scalar) {
        guard Self.isHan(scalar) else { return nil }
        self.scalar = scalar
    }

    public var text: String { String(scalar) }

    public static func isHan(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x323AF: true
        default: false
        }
    }

    /// The Han characters of a selected word, in order, repeats kept. Everything else
    /// (punctuation, Latin, digits) is dropped.
    public static func selected(in text: String) -> [HanCharacter] {
        text.unicodeScalars.compactMap(HanCharacter.init)
    }
}
