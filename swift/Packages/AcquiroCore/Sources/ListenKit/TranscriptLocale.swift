import Foundation

public struct TranscriptLocale: Hashable, Codable, Sendable {
    public let identifier: String

    public init?(identifier: String) {
        guard !identifier.isEmpty else { return nil }
        self.identifier = identifier
    }

    public static let defaultMandarin = TranscriptLocale(identifier: "zh-CN")!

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
