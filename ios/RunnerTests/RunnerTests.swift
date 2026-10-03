import XCTest
@testable import Runner

class RunnerTests: XCTestCase {
  private func directory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  }

  func testSavedTranscriptExcludesProvisionalResultsAndRecoversInterruptedSession() throws {
    let path = directory()
    defer { try? FileManager.default.removeItem(at: path) }
    let store = try TranscriptStore(directory: path)
    let session = TranscriptSession(id: UUID().uuidString, title: "Lecture", locale: "zh-CN",
      startedAt: "2026-10-03T10:00:00Z", endedAt: nil, segments: [
        TranscriptSegment(id: "final", text: "你好", startMs: 0, endMs: 1000, isFinal: true),
        TranscriptSegment(id: "live", text: "今天", startMs: 1000, endMs: 2000, isFinal: false)
      ], interrupted: false)
    try store.save(session)
    XCTAssertEqual(try store.read(session.id)?.segments.map(\.text), ["你好"])
    let recovered = try TranscriptStore(directory: path).read(session.id)
    XCTAssertEqual(recovered?.interrupted, true)
    XCTAssertNotNil(recovered?.endedAt)
    XCTAssertEqual(recovered?.segments.count, 1)
  }

  func testStoreRejectsPathsAndDeletesOnlyRequestedSession() throws {
    let path = directory()
    defer { try? FileManager.default.removeItem(at: path) }
    let store = try TranscriptStore(directory: path)
    XCTAssertThrowsError(try store.read("../other"))
    XCTAssertThrowsError(try store.delete("../other"))
    let first = TranscriptSession(id: UUID().uuidString, title: "First", locale: "zh-CN",
      startedAt: "2026-10-03T10:00:00Z", endedAt: "2026-10-03T11:00:00Z", segments: [], interrupted: false)
    let second = TranscriptSession(id: UUID().uuidString, title: "Second", locale: "zh-CN",
      startedAt: "2026-10-03T12:00:00Z", endedAt: "2026-10-03T13:00:00Z", segments: [], interrupted: false)
    try store.save(first)
    try store.save(second)
    XCTAssertEqual(try store.list().map(\.id), [second.id, first.id])
    try store.delete(first.id)
    XCTAssertNil(try store.read(first.id))
    XCTAssertNotNil(try store.read(second.id))
  }
}
