import Foundation

/// Loads ``CharacterComponents`` on first use, off the calling thread, and keeps it.
/// Callers that arrive while the file is loading share that one load. A failed load is
/// not kept, so the next call (Flutter's Retry) tries again.
public actor CharacterComponentsStore {
    private let url: URL
    private var loading: Task<CharacterComponents, any Error>?

    public init(url: URL) { self.url = url }

    public func components() async throws -> CharacterComponents {
        if let loading { return try await loading.value }
        let url = url
        let task = Task.detached(priority: .userInitiated) { try CharacterComponents(contentsOf: url) }
        loading = task
        do {
            return try await task.value
        } catch {
            if loading == task { loading = nil }
            throw error
        }
    }
}
