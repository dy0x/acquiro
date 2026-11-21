import Foundation

/// Flutter's `jsonEncode`, byte for byte: no spaces, keys in insertion order, only `"`, `\`
/// and control characters escaped, everything else (including U+2028 and `/`) written as is.
/// Request bodies and the prompt's `Data:` object go through this so they match what the
/// Flutter app sends. `JSONEncoder` sorts or reorders keys and escapes `/`.
enum DartJSON: Sendable {
    case string(String)
    case int(Int)
    case bool(Bool)
    case array([DartJSON])
    case object([(key: String, value: DartJSON)])

    var encoded: String {
        var out = ""
        write(to: &out)
        return out
    }

    var data: Data { Data(encoded.utf8) }

    private func write(to out: inout String) {
        switch self {
        case .string(let value): Self.writeString(value, to: &out)
        case .int(let value): out += String(value)
        case .bool(let value): out += value ? "true" : "false"
        case .array(let items):
            out += "["
            for (index, item) in items.enumerated() {
                if index > 0 { out += "," }
                item.write(to: &out)
            }
            out += "]"
        case .object(let members):
            out += "{"
            for (index, member) in members.enumerated() {
                if index > 0 { out += "," }
                Self.writeString(member.key, to: &out)
                out += ":"
                member.value.write(to: &out)
            }
            out += "}"
        }
    }

    private static let hexDigits: [Unicode.Scalar] = Array("0123456789abcdef".unicodeScalars)

    private static func writeString(_ value: String, to out: inout String) {
        out += "\""
        for scalar in value.unicodeScalars {
            switch scalar.value {
            case 0x22: out += "\\\""
            case 0x5C: out += "\\\\"
            case 0x08: out += "\\b"
            case 0x09: out += "\\t"
            case 0x0A: out += "\\n"
            case 0x0C: out += "\\f"
            case 0x0D: out += "\\r"
            case 0..<0x20:
                out += "\\u00"
                out.unicodeScalars.append(hexDigits[Int(scalar.value >> 4)])
                out.unicodeScalars.append(hexDigits[Int(scalar.value & 0xF)])
            default: out.unicodeScalars.append(scalar)
            }
        }
        out += "\""
    }
}
