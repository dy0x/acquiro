import Foundation

/// Loads ``CharacterComponents`` on first use, off the calling thread, and keeps it.
/// Callers that arrive while the file is loading share that one load. A failed load is
/// not kept, so the next call (Flutter's Retry) tries again.
public actor CharacterComponentsStore {
    private let load: @Sendable () throws -> CharacterComponents
    private var loading: Task<CharacterComponents, any Error>?

    /// Reads the dictionary at `url` and lays `overrides` over it. The file is read as is;
    /// the corrections are the app's own data, applied in memory.
    public init(url: URL, overrides: [CharacterOverrides.Entry]) {
        load = { try CharacterComponents(contentsOf: url).applying(overrides) }
    }

    /// The app's store: the file at `url` with ``CharacterOverrides/all`` laid over it. A
    /// separate initializer, not a default argument, so `CharacterComponentsStore.init(url:)`
    /// still works as a function reference.
    public init(url: URL) { self.init(url: url, overrides: CharacterOverrides.all) }

    /// The seam tests use to count loads.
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
