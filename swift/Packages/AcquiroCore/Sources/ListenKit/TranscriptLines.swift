import Foundation

/// The transcript's lines, shared by reading, following, lookup and the Live Activity.
public struct TranscriptLines: Equatable, Sendable {
    public private(set) var lines: [TranscriptChunks.Line] = []
    public private(set) var finalCount = 0
    public private(set) var latestFinalLine: String?
    private var segments: [TranscriptSegment] = []

    public init(_ segments: [TranscriptSegment] = []) { update(segments) }

    public func lineID(containing id: String) -> String? {
        lines.first { $0.segment.id == id || $0.formerIDs.contains(id) }?.segment.id
    }

    public mutating func update(_ next: [TranscriptSegment]) {
        guard next != segments else { return }
        // Keep the source segment of the last final line, and the line before it: new
        // punctuation or a final short piece can still join that preceding line.
        let finalSegments = segments.prefix(while: \.isFinal)
        let boundary = max(0, finalSegments.count - 1)
        var restart = boundary
        var prefix: [TranscriptChunks.Line] = []
        if boundary > 0, next.count >= boundary,
           next.prefix(boundary) == segments.prefix(boundary) {
            let affected = lines.firstIndex { line in
                let ids = [line.segment.id] + line.formerIDs
                return segments[boundary...].contains { segment in
                    ids.contains { $0 == segment.id || $0.hasPrefix(segment.id + "/") }
                }
            } ?? lines.count
            let keep = max(0, affected - 1)
            if keep < lines.count {
                let id = lines[keep].segment.id
                restart = segments.firstIndex { id == $0.id || id.hasPrefix($0.id + "/") } ?? 0
                prefix = Array(lines.prefix(keep))
                // A source segment may have produced several lines. Rebuild all of them.
                while let last = prefix.last,
                      last.segment.id == segments[restart].id || last.segment.id.hasPrefix(segments[restart].id + "/") {
                    prefix.removeLast()
                }
            }
        } else { restart = 0 }
        lines = TranscriptChunks.lines(Array(next.dropFirst(restart)), continuing: prefix)
        segments = next
        finalCount = lines.filter(\.segment.isFinal).count
        latestFinalLine = lines.last(where: \.segment.isFinal)?.segment.text
    }
}
