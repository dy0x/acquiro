import Foundation

public struct TranscriptSegment: Equatable, Codable, Sendable {
    public let id: String
    public let text: String
    public let startMs: Int
    public let endMs: Int
    public let isFinal: Bool

    public init?(id: String, text: String, startMs: Int, endMs: Int, isFinal: Bool) {
        guard startMs >= 0, endMs >= startMs else { return nil }
        self.id = id
        self.text = text
        self.startMs = startMs
        self.endMs = endMs
        self.isFinal = isFinal
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)
        let text = try container.decode(String.self, forKey: .text)
        let startMs = try container.decode(Int.self, forKey: .startMs)
        let endMs = try container.decode(Int.self, forKey: .endMs)
        let isFinal = try container.decode(Bool.self, forKey: .isFinal)
        guard let segment = Self(id: id, text: text, startMs: startMs, endMs: endMs, isFinal: isFinal) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Segment range \(startMs)–\(endMs) ms is not valid."))
        }
        self = segment
    }
}

public struct TranscriptSession: Equatable, Codable, Sendable {
    public let id: UUID
    public let title: String
    public let locale: TranscriptLocale
    public let startedAt: Date
    public private(set) var endedAt: Date?
    public private(set) var segments: [TranscriptSegment]
    public private(set) var interrupted: Bool

    public init(id: UUID, title: String, locale: TranscriptLocale, startedAt: Date,
                endedAt: Date? = nil, segments: [TranscriptSegment] = [], interrupted: Bool = false) {
        self.id = id
        self.title = title
        self.locale = locale
        self.startedAt = Self.wholeSeconds(startedAt)
        self.endedAt = endedAt.map(Self.wholeSeconds)
        self.segments = segments
        self.interrupted = interrupted
    }

    public var plainText: String {
        segments.filter(\.isFinal).map(\.text).joined(separator: "\n")
    }

    public var finalSegments: [TranscriptSegment] { segments.filter(\.isFinal) }

    public func keepingOnlyFinalSegments() -> TranscriptSession {
        var result = self
        result.segments = finalSegments
        return result
    }

    public func ending(at date: Date, interrupted: Bool = false) -> TranscriptSession {
        var result = self
        result.endedAt = Self.wholeSeconds(date)
        result.interrupted = self.interrupted || interrupted
        return result
    }

    public func markingInterrupted() -> TranscriptSession {
        var result = self
        result.interrupted = true
        return result
    }

    public func withSegment(_ segment: TranscriptSegment) -> TranscriptSession {
        var updated = segments
        if let index = updated.firstIndex(where: { $0.id == segment.id }) {
            if updated[index].isFinal { return self }
            updated[index] = segment
        } else {
            updated.append(segment)
        }
        updated.sort { $0.startMs < $1.startMs }
        var result = self
        result.segments = updated
        return result
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, locale, startedAt, endedAt, segments, interrupted
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawID = try container.decode(String.self, forKey: .id)
        guard let id = UUID(uuidString: rawID) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Session id is not a UUID.")
        }
        self.id = id
        title = try container.decode(String.self, forKey: .title)
        locale = try container.decode(TranscriptLocale.self, forKey: .locale)
        startedAt = Self.wholeSeconds(try Self.date(container, .startedAt, try container.decode(String.self, forKey: .startedAt)))
        endedAt = try container.decodeIfPresent(String.self, forKey: .endedAt)
            .map { Self.wholeSeconds(try Self.date(container, .endedAt, $0)) }
        segments = try container.decodeIfPresent([TranscriptSegment].self, forKey: .segments) ?? []
        interrupted = try container.decodeIfPresent(Bool.self, forKey: .interrupted) ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(locale, forKey: .locale)
        try container.encode(startedAt.formatted(Self.writeStyle), forKey: .startedAt)
        try container.encodeIfPresent(endedAt.map { $0.formatted(Self.writeStyle) }, forKey: .endedAt)
        try container.encode(segments, forKey: .segments)
        try container.encode(interrupted, forKey: .interrupted)
    }

    private static func wholeSeconds(_ date: Date) -> Date {
        Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
    }

    private static let writeStyle = Date.ISO8601FormatStyle()
    private static let readStyles = [
        Date.ISO8601FormatStyle(),
        Date.ISO8601FormatStyle(includingFractionalSeconds: true),
    ]

    private static func date(_ container: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys, _ text: String) throws -> Date {
        for style in readStyles {
            if let date = try? Date(text, strategy: style) { return date }
        }
        throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "Not an ISO 8601 date: \(text)")
    }
}

extension TranscriptSession {
    func applying(_ result: SpeechResult) -> TranscriptSession? {
        let id = "\(self.id.uuidString):\(result.startMs)"
        guard let segment = TranscriptSegment(id: id, text: result.text, startMs: result.startMs,
                                              endMs: result.endMs, isFinal: result.isFinal) else { return nil }
        if segments.contains(segment) { return nil }
        var merged = segments.filter { existing in
            existing.isFinal || !((existing.startMs < result.endMs && existing.endMs > result.startMs)
                                  || existing.startMs == result.startMs)
        }
        if !result.text.isEmpty, !merged.contains(where: { $0.isFinal && $0.id == id }) {
            merged.append(segment)
        }
        merged.sort { $0.startMs < $1.startMs }
        guard merged != segments else { return nil }
        var updated = self
        updated.segments = merged
        return updated
    }
}
