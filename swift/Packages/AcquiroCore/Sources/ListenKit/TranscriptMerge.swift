import Foundation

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
