import BibleKit
import Foundation
import LibraryKit
import SearchKit
import SettingsKit
import Testing
@testable import ReaderKit

private let assets: URL = {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("assets/data")
}()

private let texts = DirectoryBibleTexts(directory: assets)

/// The bundled texts, except that the first `failures` loads fail as an unreadable bundle would.
private final class FlakyTexts: BibleTexts, @unchecked Sendable {
    private let lock = NSLock()
    private var failures: Int
    private(set) var loads = 0

    init(failures: Int) { self.failures = failures }

    func url(named name: String) -> URL? {
        lock.withLock {
            guard name == "CUVS" else { return texts.url(named: name) }
            loads += 1
            guard failures == 0 else { failures -= 1; return nil }
            return texts.url(named: name)
        }
    }
}

/// Counts writes so a test can show that recovering from a failed read wrote nothing.
@MainActor private final class CountingStudyTabsStore: CodableStore {
    private var value: StudyTabs?
    private(set) var saves = 0
    init(_ value: StudyTabs?) { self.value = value }
    func load() throws -> StudyTabs? { value }
    func save(_ value: StudyTabs) throws { saves += 1; self.value = value }
}

/// Counts writes to the search history.
@MainActor private final class CountingSearchHistoryStore: CodableStore {
    private var value: SearchHistory?
    private(set) var saves = 0
    init(_ value: SearchHistory?) { self.value = value }
    func load() throws -> SearchHistory? { value }
    func save(_ value: SearchHistory) throws { saves += 1; self.value = value }
}

/// A load of `texts` whose reader reads its places from `studyTabs`.
@MainActor private struct Harness {
    let load: ReaderLoad
    let texts: FlakyTexts
    let studyTabs: CountingStudyTabsStore
    let preferences = Preferences(storage: InMemoryPreferencesStorage(PreferenceChoices()))
    let history: CountingSearchHistoryStore
    let search: SearchSession

    init(texts: FlakyTexts, studyTabs: CountingStudyTabsStore = CountingStudyTabsStore(nil),
         history: CountingSearchHistoryStore = CountingSearchHistoryStore(nil)) {
        self.texts = texts
        self.studyTabs = studyTabs
        self.history = history
        search = SearchSession(history: history)
        load = ReaderLoad(texts: texts)
    }

    @discardableResult func tryLoading() async -> Reader? {
        await load.loadIfNeeded { [search] library in
            search.loadHistory()
            return Reader(library: library, texts: texts, preferences: preferences, search: search,
                   studyTabs: studyTabs, didChangePage: {})
        }
    }
}

@MainActor @Suite struct ReaderLoadTests {
    @Test func tryAgainAfterAFailedLoadShowsTheBibleAtTheStoredPlace() async throws {
        let flaky = FlakyTexts(failures: 1)
        let stored = StudyTabs(reading: ReaderPlace(bookAbbr: "JHN", chapter: 3, verse: 16))
        let harness = Harness(texts: flaky, studyTabs: CountingStudyTabsStore(stored))

        #expect(await harness.tryLoading() == nil)
        guard case .failed = harness.load.phase else { Issue.record("expected failed, got \(harness.load.phase)"); return }
        #expect(harness.studyTabs.saves == 0)

        let reader = try #require(await harness.tryLoading())
        guard case .ready(let shown) = harness.load.phase, shown === reader else {
            Issue.record("expected ready, got \(harness.load.phase)"); return
        }
        #expect(await harness.tryLoading() == nil, "a loaded Bible is not loaded again")
        #expect(reader.contexts.currentPlace == ReaderPlace(bookAbbr: "JHN", chapter: 3, verse: 16))
        #expect(try harness.studyTabs.load() == stored)
        #expect(flaky.loads == 2)
    }

    @Test func tryAgainWhileLoadingDoesNotStartASecondLoad() async {
        let flaky = FlakyTexts(failures: 0)
        let harness = Harness(texts: flaky)
        async let first = harness.tryLoading()
        async let second = harness.tryLoading()
        let opened = await [first, second].compactMap { $0 }
        #expect(opened.count == 1, "only the load that ran returns the reader")
        #expect(flaky.loads == 1)
    }

    @Test func aRetryThatFailsAgainStaysFailed() async {
        let flaky = FlakyTexts(failures: 2)
        let harness = Harness(texts: flaky)
        await harness.tryLoading()
        await harness.tryLoading()
        guard case .failed = harness.load.phase else { Issue.record("expected failed, got \(harness.load.phase)"); return }
        #expect(flaky.loads == 2)
    }

    @Test func searchIsUnavailableUntilTryAgainLoadsTheBibleThenSearchesWithTheSameHistory() async throws {
        let flaky = FlakyTexts(failures: 1)
        let harness = Harness(texts: flaky, history: CountingSearchHistoryStore(SearchHistory(["光"])))

        await harness.tryLoading()
        guard case .failed = harness.load.phase else { Issue.record("expected failed, got \(harness.load.phase)"); return }
        harness.search.edit("神爱世人")
        #expect(harness.search.phase == .preparing, "no index while the Bible could not be read")

        try #require(await harness.tryLoading())
        #expect(harness.search.history == ["光"])
        #expect(harness.history.saves == 0, "recovering never wrote the search history")
        for _ in 0..<3000 where harness.search.results?.query != "神爱世人" { try? await Task.sleep(for: .milliseconds(10)) }
        guard case .results(let results) = harness.search.phase, results.query == "神爱世人" else {
            Issue.record("expected results for the typed query, got \(harness.search.phase)"); return
        }
    }
}
