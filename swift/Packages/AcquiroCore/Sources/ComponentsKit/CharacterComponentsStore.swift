import Foundation

/// Loads ``CharacterComponents`` on first use, off the calling thread, and keeps it.
/// Callers that arrive while the file is loading share that one load. A failed load is
/// not kept, so the next call tries again.
public actor CharacterComponentsStore {
    private let load: @Sendable () throws -> CharacterComponents
    private var loading: Task<CharacterComponents, any Error>?

    public init(url: URL, overrides: [CharacterOverrides.Entry]) {
        load = { try CharacterComponents(contentsOf: url).applying(overrides) }
    }

    /// A separate initializer, not a default argument, so `CharacterComponentsStore.init(url:)`
    /// still works as a function reference.
    public init(url: URL) { self.init(url: url, overrides: CharacterOverrides.all) }

    init(load: @escaping @Sendable () throws -> CharacterComponents) { self.load = load }

    public func components() async throws -> CharacterComponents {
        if let loading { return try await loading.value }
        let load = load
        let task = Task.detached(priority: .userInitiated) { try load() }
        loading = task
        do {
            return try await task.value
        } catch {
            if loading == task { loading = nil }
            throw error
        }
    }
}
