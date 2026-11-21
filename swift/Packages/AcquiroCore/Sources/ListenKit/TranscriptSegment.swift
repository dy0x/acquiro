import Foundation

/// One piece of recognized speech. The JSON keys are the ones the Flutter app's native plugin
/// wrote (`id`, `text`, `startMs`, `endMs`, `isFinal`), so saved files read both ways.
///
/// The recognizer only reports a range that starts at or after zero and ends no earlier than
/// it starts, and the plugin rejects anything else, so a segment cannot hold one.
public struct TranscriptSegment: Equatable, Codable, Sendable {
    /// Opaque. The plugin writes `<session UUID>:<startMs>`; chunks derived from a segment
    /// append `/<offset>` (see `TranscriptChunks`).
    public let id: String
    public let text: String
    public let startMs: Int
    public let endMs: Int
    /// Provisional text may still change and is never saved.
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

/// A listening session. Codable in exactly the shape the Flutter app saved: `startedAt` and
/// `endedAt` are ISO 8601 strings in UTC (`2026-10-03T10:00:00Z`, whole seconds), and an
/// unfinished session has no `endedAt` key.
///
/// Reading is as forgiving as Dart's `TranscriptSession.fromMap`: a missing `segments` is
/// empty and a missing `interrupted` is false. Dates with fractional seconds or an offset
/// also read. Writing is as strict as the plugin's encoder.
///
/// Both dates are whole seconds, because that is all the file holds: the initializer and the
/// decoder drop the fraction, so a session made with `Date()` equals the one read back.
public struct TranscriptSession: Equatable, Codable, Sendable {
    /// The file name of a saved session is this UUID, so an id that is not one cannot exist.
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

    /// Final segments' text, one per line, as Copy puts it on the clipboard.
    public var plainText: String {
        segments.filter(\.isFinal).map(\.text).joined(separator: "\n")
    }

    /// The final segments, which are the ones that count as passages and the only ones saved.
    public var finalSegments: [TranscriptSegment] { segments.filter(\.isFinal) }

    /// What the store saves: the same session with only its final segments.
    public func keepingOnlyFinalSegments() -> TranscriptSession {
        var result = self
        result.segments = finalSegments
        return result
    }

    /// The session closed at `date`. `interrupted` can only be turned on, so a session that
    /// was already marked stays marked. This is how the store closes a session the app never
    /// got to stop (Flutter: `interrupted = true`, `endedAt = now`).
    public func ending(at date: Date, interrupted: Bool = false) -> TranscriptSession {
        var result = self
        result.endedAt = Self.wholeSeconds(date)
        result.interrupted = self.interrupted || interrupted
        return result
    }

    /// The session marked interrupted, still open. `ending(at:interrupted:)` closes it.
    public func markingInterrupted() -> TranscriptSession {
        var result = self
        result.interrupted = true
        return result
    }

    /// Adds a segment, or replaces the provisional one with the same id. A final segment is
    /// never replaced: the session comes back unchanged. Segments stay in start order, and
    /// equal starts keep the order they arrived in (Dart's sort has no such guarantee).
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

    /// The ISO 8601 writer drops the fraction, so this is what a save followed by a read gives.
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

// MARK: Merging recognizer results

extension TranscriptSession {
    /// The session with a recognizer result merged in, or nil when the result changes nothing (the
    /// same segment again, or an empty result with no provisional text to clear). It is the Flutter
    /// plugin's `accept`, in the same order:
    ///
    /// 1. A result's segment id is `<session UUID>:<startMs>`, so a revision of the same phrase has
    ///    the same id as the one it revises.
    /// 2. Every provisional segment the result overlaps, or starts where it starts, is removed. The
    ///    recognizer's later hypothesis is the whole truth for that stretch of audio.
    /// 3. The result is added, unless it is empty or a final segment with that id is already here.
    ///    A final segment is never replaced or duplicated.
    /// 4. Segments stay in start order; equal starts keep the order they arrived in.
    ///
    /// Final segments that overlap each other are kept. The recognizer finalizes consecutive
    /// phrases, and a final result is what it will not revise.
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
