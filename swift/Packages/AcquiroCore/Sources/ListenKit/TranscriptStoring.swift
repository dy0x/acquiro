import Foundation

public protocol TranscriptStoring: Sendable {
    func save(_ session: TranscriptSession) async throws
    func read(_ id: UUID) async throws -> TranscriptSession?
    func list() async throws -> [TranscriptSession]
    func delete(_ id: UUID) async throws
}

/// The actor does **not** promise that two calls made from different tasks run in the order
/// they were made: actors queue by task priority. Whoever needs an order must wait for one
/// call to return before it makes the next.
public actor TranscriptStoreHandle: TranscriptStoring {
    private let store: TranscriptStore

    public init(store: TranscriptStore) {
        self.store = store
    }

    /// Call it once, at launch. A second store opened on the same folder during a recording
    /// would close the live session, or delete it while it has no finished text yet.
    public static func open(directory: URL, now: Date = Date()) async throws -> TranscriptStoreHandle {
        let store = try await Task.detached(priority: .userInitiated) {
            let store = try TranscriptStore(directory: directory, now: now)
            _ = try? store.deleteEmptySessions()
            return store
        }.value
        return TranscriptStoreHandle(store: store)
    }

    public func save(_ session: TranscriptSession) throws { try store.save(session) }
    public func read(_ id: UUID) throws -> TranscriptSession? { try store.read(id) }
    public func list() throws -> [TranscriptSession] { try store.list() }
    public func delete(_ id: UUID) throws { try store.delete(id) }
}
