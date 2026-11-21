import BibleKit
import LibraryKit
import Observation
import SettingsKit

/// The Search tab's state and timing, after Flutter's `SearchScreen`, and the one owner of
/// the search history store.
///
/// Typing waits 250 ms before searching; each keystroke cancels the wait and any search
/// still running, so a slower, older search never replaces a newer one. A query joins the
/// history when it is submitted, when one of its results is opened, or when it has results
/// and stays unchanged for 1.5 seconds. Every history write starts from what the store holds
/// now. A store that cannot be read shows no history and is never written, so nothing in it
/// is lost.
@MainActor @Observable public final class SearchSession {
    public static let debounce = Duration.milliseconds(250)
    public static let dwell = Duration.milliseconds(1500)

    /// What the Search tab shows below the field.
    public enum Phase: Equatable {
        /// The field is empty, or the first search for it has not finished: recent searches.
        case recent
        /// The index is still being built.
        case preparing
        case noResults(query: String)
        case results(SearchResults)
    }

    /// The text in the search field.
    public private(set) var text = ""
    /// The latest finished search. While a newer one waits, it still shows the older query's
    /// results, as Flutter does.
    public private(set) var results: SearchResults?
    public private(set) var isReady = false
    /// Recent searches, newest first, at most 20.
    public private(set) var history: [String] = []

    public var phase: Phase {
        if text.isEmpty { return .recent }
        if !isReady { return .preparing }
        guard let results else { return .recent }
        return results.isEmpty ? .noResults(query: results.query) : .results(results)
    }

    private let store: any CodableStore<SearchHistory>
    private let sleep: @Sendable (Duration) async throws -> Void
    private let run: @Sendable (String, SearchIndex) async -> SearchResults
    private var index: SearchIndex?
    /// Counts index builds, so only the newest one is installed.
    private var builds = 0
    /// The current query's wait, search and dwell, as one task. Cancelling it is what makes
    /// an older query stale: each step checks for cancellation after it resumes.
    private(set) var work: Task<Void, Never>?

    /// `sleep` and `run` are for tests; `run` searches off the main thread by default.
    public init(history: any CodableStore<SearchHistory>,
                sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
                run: @escaping @Sendable (String, SearchIndex) async -> SearchResults = { query, index in
                    await Task.detached(priority: .userInitiated) { Search.run(query, in: index) }.value
                }) {
        store = history
        self.sleep = sleep
        self.run = run
    }

    /// Builds the index off the main thread. A query typed meanwhile runs when it is ready.
    ///
    /// Calling it again, as when the English version changes, builds a replacement while the
    /// current index keeps answering. A build that finishes after a newer one started is
    /// dropped, and the query in the field runs again on the new index, so no result from
    /// the old one replaces it. That run does not add the query to the history.
    public func prepare(_ build: @escaping @Sendable () -> SearchIndex) async {
        builds += 1
        let generation = builds
        let built = await Task.detached(priority: .utility, operation: build).value
        guard generation == builds else { return }
        // A rebuild runs the query again without recording it: the version changed, not the query.
        let rebuilt = index != nil
        index = built
        isReady = true
        if !text.isEmpty { start(text, after: nil, dwell: !rebuilt) }
    }

    /// Reads the history store again, as after the import from the old app.
    public func loadHistory() {
        history = currentHistory()?.entries ?? []
    }

    /// The field changed. An empty field shows recent searches at once.
    public func edit(_ newText: String) {
        guard newText != text else { return }
        text = newText
        guard !newText.isEmpty else { return clear() }
        start(newText, after: Self.debounce, dwell: true)
    }

    /// The keyboard's Search key: record the query and search without waiting.
    public func submit() {
        guard !text.isEmpty else { return }
        record(text)
        start(text, after: nil, dwell: false)
    }

    /// A recent search was tapped: it fills the field and runs as if submitted.
    public func search(_ query: String) {
        text = query
        submit()
    }

    public func clear() {
        text = ""
        work?.cancel()
        work = nil
        results = nil
    }

    /// A result was opened: its query joins the history.
    public func resultOpened() {
        if let query = results?.query { record(query) }
    }

    public func removeFromHistory(_ query: String) { updateHistory { $0.removing(query) } }
    public func clearHistory() { updateHistory { _ in SearchHistory([]) } }

    private func start(_ query: String, after delay: Duration?, dwell: Bool) {
        work?.cancel()
        let (sleep, run) = (sleep, run)
        work = Task { [weak self] in
            if let delay {
                do { try await sleep(delay) } catch { return }
            }
            guard !Task.isCancelled, let index = self?.index else { return }
            let found = await run(query, index)
            guard !Task.isCancelled, let self else { return }
            results = found
            guard dwell, !found.isEmpty else { return }
            do { try await sleep(Self.dwell) } catch { return }
            guard !Task.isCancelled else { return }
            record(query)
        }
    }

    private func record(_ query: String) { updateHistory { $0.adding(query) } }

    private func updateHistory(_ change: (SearchHistory) -> SearchHistory) {
        guard let current = currentHistory() else { return }
        let updated = change(current)
        do { try store.save(updated) } catch { return }
        history = updated.entries
    }

    /// The store as it is now; nil, with the history cleared, when it cannot be read.
    private func currentHistory() -> SearchHistory? {
        do {
            return try store.load() ?? SearchHistory([])
        } catch {
            history = []
            return nil
        }
    }
}

extension SearchResult {
    /// The reference as the results list shows it: the Chinese book name, as Flutter does
    /// with Chinese as the reading language ("创世记 1:1").
    public var title: String {
        "\(reference.chapter.book.metadata.chineseName) \(reference.chapter.number):\(reference.number)"
    }
}
