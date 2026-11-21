import Foundation

/// What `ListenSession` needs from the saved transcripts, as `async` calls so that none of it runs
/// on the main actor. `TranscriptStore` is synchronous and reads or rewrites a whole file per call;
/// `TranscriptStoreHandle` is the production conformance and the only place that crosses over.
/// Tests supply fakes (a store that fails, a store that records the order of its writes).
public protocol TranscriptStoring: Sendable {
    func save(_ session: TranscriptSession) async throws
    func read(_ id: UUID) async throws -> TranscriptSession?
    func list() async throws -> [TranscriptSession]
    func delete(_ id: UUID) async throws
}

/// A `TranscriptStore` behind an actor. The store's file I/O runs on the actor's executor, never
/// on the main actor, and the actor runs one call at a time. It does **not** promise that two
/// calls made from different tasks run in the order they were made: actors queue by task
/// priority. Whoever needs an order (`ListenSession` does, for a session's saves) must wait for
/// one call to return before it makes the next.
///
/// Open it with `open(directory:)`, which also constructs the store off the main actor: opening
/// reads and decodes every saved session to close the ones the app never got to end.
public actor TranscriptStoreHandle: TranscriptStoring {
    private let store: TranscriptStore

    public init(store: TranscriptStore) {
        self.store = store
    }

    /// Creates the folder if needed, closes unfinished sessions as interrupted (see
    /// `TranscriptStore.init`), and returns the handle. Call it once, at launch. A second store
    /// opened on the same folder during a recording would close the live session.
    public static func open(directory: URL, now: Date = Date()) async throws -> TranscriptStoreHandle {
        let store = try await Task.detached(priority: .userInitiated) {
            try TranscriptStore(directory: directory, now: now)
        }.value
        return TranscriptStoreHandle(store: store)
    }

    public func save(_ session: TranscriptSession) throws { try store.save(session) }
    public func read(_ id: UUID) throws -> TranscriptSession? { try store.read(id) }
    public func list() throws -> [TranscriptSession] { try store.list() }
    public func delete(_ id: UUID) throws { try store.delete(id) }
}
