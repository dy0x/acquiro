import Foundation

/// The language a session was transcribed in, as the speech recognizer names it (`zh_CN`,
/// `zh-CN`). The identifier is kept exactly as stored so a saved session writes back the way
/// it was read; an empty identifier is not a locale, so one cannot be made.
public struct TranscriptLocale: Hashable, Codable, Sendable {
    public let identifier: String

    public init?(identifier: String) {
        guard !identifier.isEmpty else { return nil }
        self.identifier = identifier
    }

    /// Flutter's default for a session that has not chosen yet.
    public static let defaultMandarin = TranscriptLocale(identifier: "zh-CN")!

    /// Flutter: `id.replaceAll('_', '-').toLowerCase().startsWith('zh')`. Any `zh` language
    /// counts, including Cantonese and Traditional, as the locale menu does.
    public var isMandarin: Bool {
        identifier.replacingOccurrences(of: "_", with: "-").lowercased().hasPrefix("zh")
    }

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let locale = Self(identifier: raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Empty locale identifier."))
        }
        self = locale
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(identifier)
    }
}
