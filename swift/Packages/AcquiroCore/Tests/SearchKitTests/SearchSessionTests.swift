import Foundation
import Synchronization
import Testing
import LibraryKit
import SettingsKit
@testable import SearchKit

private final class ManualSleeper: Sendable {
    private struct Pending { let id: Int; let duration: Duration; let continuation: CheckedContinuation<Void, any Error> }
    private struct State { var pending: [Pending] = []; var cancelled: Set<Int> = []; var next = 0 }
    private let state = Mutex(State())

    var pending: [Duration] { state.withLock { $0.pending.map(\.duration) } }

    func sleep(_ duration: Duration) async throws {
        let id = state.withLock { $0.next += 1; return $0.next }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let cancelled = state.withLock { state in
                    if state.cancelled.contains(id) { return true }
                    state.pending.append(Pending(id: id, duration: duration, continuation: continuation))
                    return false
                }
                if cancelled { continuation.resume(throwing: CancellationError()) }
            }
        } onCancel: {
            let pending = state.withLock { state -> Pending? in
                guard let index = state.pending.firstIndex(where: { $0.id == id }) else {
                    state.cancelled.insert(id)
                    return nil
                }
                return state.pending.remove(at: index)
            }
            pending?.continuation.resume(throwing: CancellationError())
        }
    }

    func wake(expecting duration: Duration, sourceLocation: SourceLocation = #_sourceLocation) async {
        await until(sourceLocation: sourceLocation) { !self.pending.isEmpty }
        let next = state.withLock { $0.pending.isEmpty ? nil : $0.pending.removeFirst() }
        #expect(next?.duration == duration, sourceLocation: sourceLocation)
        next?.continuation.resume()
    }
}

private final class SearchGate: Sendable {
    private let waiting = Mutex<[String: CheckedContinuation<Void, Never>]>([:])

    func isWaiting(_ query: String) -> Bool { waiting.withLock { $0[query] != nil } }

    func run(_ query: String, in index: SearchIndex) async -> SearchResults {
        await withCheckedContinuation { continuation in waiting.withLock { $0[query] = continuation } }
        return Search.run(query, in: index)
    }

    func release(_ query: String) { waiting.withLock { $0.removeValue(forKey: query) }?.resume() }
}

private final class UnreadableStore: CodableStore {
    private(set) var saves = 0
    func load() throws -> SearchHistory? { throw CocoaError(.coderReadCorrupt) }
    func save(_ value: SearchHistory) throws { saves += 1 }
}

private func until(sourceLocation: SourceLocation = #_sourceLocation, _ condition: @escaping @Sendable () async -> Bool) async {
    for _ in 0..<2000 {
        if await condition() { return }
        try? await Task.sleep(for: .milliseconds(1))
    }
    Issue.record("Timed out", sourceLocation: sourceLocation)
}

@MainActor private func readySession(store: any CodableStore<SearchHistory> = InMemorySearchHistoryStore()) async -> (SearchSession, ManualSleeper) {
    let sleeper = ManualSleeper()
    let session = SearchSession(history: store, sleep: { try await sleeper.sleep($0) })
    await session.prepare { bundledIndex }
    return (session, sleeper)
}

@MainActor @Test func typingSearchesOnlyTheSettledTextAndRecordsItAfterDwelling() async {
    let (session, sleeper) = await readySession()
    session.edit("g")
    session.edit("go")
    session.edit("God")
    await until { await MainActor.run { sleeper.pending.count == 1 } }
    await sleeper.wake(expecting: SearchSession.debounce)
    await until { await MainActor.run { session.results != nil } }
    #expect(session.results?.query == "God")
    #expect(session.history.isEmpty)
    await sleeper.wake(expecting: SearchSession.dwell)
    await session.work?.value
    #expect(session.history == ["God"])
}

@MainActor @Test func aQueryThatChangesBeforeItsSearchLandsIsNeverShown() async {
    let (session, sleeper) = await readySession()
    session.edit("God")
    await sleeper.wake(expecting: SearchSession.debounce)
    session.edit("light")
    await until { await MainActor.run { sleeper.pending.count == 1 } }
    #expect(session.results == nil)
    #expect(session.phase == .recent)
    await sleeper.wake(expecting: SearchSession.debounce)
    await until { await MainActor.run { session.results != nil } }
    #expect(session.results?.query == "light")
}

@MainActor @Test func aSearchThatFinishesAfterANewerOneIsDiscarded() async {
    let sleeper = ManualSleeper()
    let gate = SearchGate()
    let session = SearchSession(history: InMemorySearchHistoryStore(), sleep: { try await sleeper.sleep($0) },
                                run: { await gate.run($0, in: $1) })
    await session.prepare { bundledIndex }
    session.edit("God")
    let older = session.work
    await sleeper.wake(expecting: SearchSession.debounce)
    await until { gate.isWaiting("God") }
    session.edit("light")
    await sleeper.wake(expecting: SearchSession.debounce)
    await until { gate.isWaiting("light") }
    gate.release("light")
    await until { await MainActor.run { session.results != nil } }
    gate.release("God")
    await older?.value
    #expect(session.results?.query == "light")
}

@MainActor @Test func typingOnBeforeTheDwellEndsRecordsNothing() async {
    let (session, sleeper) = await readySession()
    session.edit("God")
    await sleeper.wake(expecting: SearchSession.debounce)
    await until { await MainActor.run { sleeper.pending == [SearchSession.dwell] } }
    session.edit("God s")
    await until { await MainActor.run { sleeper.pending == [SearchSession.debounce] } }
    #expect(session.history.isEmpty)
}

@MainActor @Test func aQueryWithNoResultsIsNotRecordedByDwelling() async {
    let (session, sleeper) = await readySession()
    session.edit("qqqzzz")
    await sleeper.wake(expecting: SearchSession.debounce)
    await session.work?.value
    #expect(session.phase == .noResults(query: "qqqzzz"))
    #expect(sleeper.pending.isEmpty)
    #expect(session.history.isEmpty)
}

@MainActor @Test func submittingOrOpeningAResultRecordsAtOnceOnTopOfWhatTheStoreHoldsNow() async throws {
    let store = InMemorySearchHistoryStore()
    let (session, _) = await readySession(store: store)
    try store.save(SearchHistory(["光"]))
    session.edit("love")
    session.submit()
    #expect(session.history == ["love", "光"])
    await session.work?.value
    #expect(session.results?.query == "love")
    session.edit("grace")
    session.clear()
    session.search("light")
    await session.work?.value
    session.resultOpened()
    #expect(session.history == ["light", "love", "光"])
    session.removeFromHistory("LOVE")
    #expect(try store.load()?.entries == ["light", "光"])
    session.clearHistory()
    #expect(session.history.isEmpty)
}

@MainActor @Test func emptyingTheFieldShowsRecentSearchesAtOnce() async {
    let (session, sleeper) = await readySession()
    session.search("God")
    await session.work?.value
    session.edit("")
    #expect(session.phase == .recent)
    #expect(session.results == nil)
    #expect(sleeper.pending.isEmpty)
}

@MainActor @Test func aQueryTypedWhileTheIndexBuildsRunsWhenItIsReady() async {
    let sleeper = ManualSleeper()
    let session = SearchSession(history: InMemorySearchHistoryStore(), sleep: { try await sleeper.sleep($0) })
    session.edit("God")
    #expect(session.phase == .preparing)
    await session.prepare { bundledIndex }
    await until { await MainActor.run { session.results != nil } }
    #expect(session.results?.query == "God")
}

@MainActor @Test func anUnreadableHistoryIsNeverOverwritten() async {
    let store = UnreadableStore()
    let (session, _) = await readySession(store: store)
    session.loadHistory()
    session.search("God")
    session.clearHistory()
    #expect(store.saves == 0)
    #expect(session.history.isEmpty)
}

@MainActor @Test func aNewEnglishVersionRunsTheQueryAgainOnTheNewIndexWithoutRecordingIt() async {
    let (session, sleeper) = await readySession()
    session.search("only begotten Son")
    await until { await MainActor.run { session.results != nil } }
    #expect(session.results?.isEmpty == true)
    session.clearHistory()
    await session.prepare { bundledKJVIndex }
    await until { await MainActor.run { session.results?.isEmpty == false } }
    #expect(session.results?.results.allSatisfy { $0.english?.version == .kjv } == true)
    await session.work?.value
    #expect(sleeper.pending.isEmpty)
    #expect(session.history.isEmpty)
}

@MainActor @Test func anIndexBuildThatFinishesAfterANewerOneIsDropped() async {
    let (session, _) = await readySession()
    let started = Mutex(false)
    let release = DispatchSemaphore(value: 0)
    let older = Task { await session.prepare { started.withLock { $0 = true }; release.wait(); return bundledIndex } }
    await until { started.withLock { $0 } }
    await session.prepare { bundledKJVIndex }
    release.signal()
    await older.value
    session.search("only begotten Son")
    await until { await MainActor.run { session.results != nil } }
    #expect(session.results?.results.contains { $0.english?.version == .kjv } == true)
}

@MainActor @Test func aReferenceWithNoTextMatchesShowsResultsAndIsRecordedWhenOpened() async {
    let (session, _) = await readySession()
    session.edit("Jn 3:16")
    session.submit()
    await session.work?.value
    guard case .results(let results) = session.phase else {
        Issue.record("Expected results, got \(session.phase)")
        return
    }
    #expect(results.results.isEmpty)
    #expect(results.goTo?.title == "约翰福音 3:16")

    session.clearHistory()
    session.resultOpened()
    #expect(session.history == ["Jn 3:16"])
}
