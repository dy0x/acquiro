import Foundation

// The parsers here are ports of Dart code that works on UTF-16 code units, with Dart's own
// definitions of whitespace and of regular-expression `\s`, `.` and case-insensitive matching.
// Swift's `Character` and `Regex` differ in ways that change results (a CRLF is one Character,
// `\s` and case folding follow other tables), so the ports scan `[UInt16]` instead.
typealias Units = [UInt16]

extension Units {
    init(_ string: String) { self = Array(string.utf16) }
}

extension String {
    init(units: some Collection<UInt16>) { self = String(decoding: units, as: UTF16.self) }
}

enum Dart {
    /// What `String.trim()` removes: Unicode White_Space plus the byte order mark.
    static func isTrimWhitespace(_ unit: UInt16) -> Bool {
        switch unit {
        case 0x09...0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            true
        default:
            false
        }
    }

    /// What `\s` matches in a Dart `RegExp`. It is the JavaScript set, which lacks U+0085.
    static func isRegexWhitespace(_ unit: UInt16) -> Bool {
        switch unit {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            true
        default:
            false
        }
    }

    /// The characters `.` does not match without `dotAll`. `\n` is included for completeness.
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

    /// The end of the run of `\s` characters that starts at `index` (`index` itself if none).
    static func regexWhitespaceEnd(_ units: Units, from index: Int) -> Int {
        var end = index
        while end < units.count, isRegexWhitespace(units[end]) { end += 1 }
        return end
    }

    /// Canonicalisation for non-Unicode case-insensitive matching: upper-case a single code unit,
    /// unless that would give several units or turn a non-ASCII unit into ASCII.
    static func canonicalized(_ unit: UInt16) -> UInt16 {
        if unit < 0x80 { return (0x61...0x7A).contains(unit) ? unit - 0x20 : unit }
        guard let scalar = Unicode.Scalar(unit) else { return unit }
        let upper = String(Character(scalar)).uppercased().utf16
        guard upper.count == 1, let first = upper.first, first >= 0x80 else { return unit }
        return first
    }

    /// Whether `units` has `pattern` at `index`, ignoring case the way a Dart `RegExp` does.
    static func hasPrefixIgnoringCase(_ units: Units, at index: Int, _ pattern: Units) -> Bool {
        guard index >= 0, index + pattern.count <= units.count else { return false }
        for offset in 0..<pattern.count {
            let a = units[index + offset]
            let b = pattern[offset]
            if a != b, canonicalized(a) != canonicalized(b) { return false }
        }
        return true
    }

    /// `String.startsWith` for a pattern at `index`, case-sensitive.
    static func hasPrefix(_ units: Units, at index: Int = 0, _ pattern: Units) -> Bool {
        guard index >= 0, index + pattern.count <= units.count else { return false }
        for offset in 0..<pattern.count where units[index + offset] != pattern[offset] { return false }
        return true
    }
}
