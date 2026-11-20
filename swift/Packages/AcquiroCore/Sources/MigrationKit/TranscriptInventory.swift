import Foundation

/// The Flutter TranscriptSession format (ios/Runner/TranscriptionPlugin.swift), for validation only.
private struct LegacyTranscriptSession: Decodable {
    struct Segment: Decodable {
        let id: String, text: String, startMs: Int, endMs: Int, isFinal: Bool
    }
    let id: String, title: String, locale: String, startedAt: String
    let endedAt: String?
    let segments: [Segment]
    let interrupted: Bool
}

extension TranscriptInventory {
    /// Reads files in place and never writes, moves or deletes them. A missing directory is empty.
    /// A file that cannot be read (for example before first unlock) throws, so the step retries.
    static func count(in directory: URL?) throws -> TranscriptInventory {
        var result = TranscriptInventory()
        guard let directory, FileManager.default.fileExists(atPath: directory.path) else { return result }
        for url in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            guard url.pathExtension == "json", UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil else {
                result.otherFiles += 1; continue
            }
            let data = try Data(contentsOf: url)
            if let session = try? JSONDecoder().decode(LegacyTranscriptSession.self, from: data) {
                result.readable += 1
                if session.endedAt == nil { result.unfinished += 1 }
            } else {
                result.malformed += 1
            }
        }
        return result
    }

    static func hasFiles(in directory: URL?) -> Bool {
        guard let directory, FileManager.default.fileExists(atPath: directory.path) else { return false }
        // An unreadable directory exists, so it is treated as legacy data and inventoried later.
        return (try? FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty == false) ?? true
    }
}
