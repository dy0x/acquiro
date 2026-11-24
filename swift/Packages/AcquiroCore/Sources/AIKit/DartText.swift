import Foundation

typealias Units = [UInt16]

extension Units {
    init(_ string: String) { self = Array(string.utf16) }
}

extension String {
    init(units: some Collection<UInt16>) { self = String(decoding: units, as: UTF16.self) }
}

enum Dart {
    static func isTrimWhitespace(_ unit: UInt16) -> Bool {
        switch unit {
        case 0x09...0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            true
        default:
            false
        }
    }

    static func isRegexWhitespace(_ unit: UInt16) -> Bool {
        switch unit {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            true
        default:
            false
        }
    }

    static func isLineTerminator(_ unit: UInt16) -> Bool {
        unit == 0x0A || unit == 0x0D || unit == 0x2028 || unit == 0x2029
    }

    static func trim(_ units: Units) -> Units {
        var start = 0
        var end = units.count
        while start < end, isTrimWhitespace(units[start]) { start += 1 }
        while end > start, isTrimWhitespace(units[end - 1]) { end -= 1 }
        return start == 0 && end == units.count ? units : Array(units[start..<end])
    }

    static func regexWhitespaceEnd(_ units: Units, from index: Int) -> Int {
        var end = index
        while end < units.count, isRegexWhitespace(units[end]) { end += 1 }
        return end
    }

    static func canonicalized(_ unit: UInt16) -> UInt16 {
        if unit < 0x80 { return (0x61...0x7A).contains(unit) ? unit - 0x20 : unit }
        guard let scalar = Unicode.Scalar(unit) else { return unit }
        let upper = String(Character(scalar)).uppercased().utf16
        guard upper.count == 1, let first = upper.first, first >= 0x80 else { return unit }
        return first
    }

    static func hasPrefixIgnoringCase(_ units: Units, at index: Int, _ pattern: Units) -> Bool {
        guard index >= 0, index + pattern.count <= units.count else { return false }
        for offset in 0..<pattern.count {
            let a = units[index + offset]
            let b = pattern[offset]
            if a != b, canonicalized(a) != canonicalized(b) { return false }
        }
        return true
    }

    static func hasPrefix(_ units: Units, at index: Int = 0, _ pattern: Units) -> Bool {
        guard index >= 0, index + pattern.count <= units.count else { return false }
        for offset in 0..<pattern.count where units[index + offset] != pattern[offset] { return false }
        return true
    }
}
