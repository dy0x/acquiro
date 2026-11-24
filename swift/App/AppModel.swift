import AIKit
import BibleKit
import Foundation
import ImageSearchKit
import LibraryKit
import ListenKit
import ReaderKit
import MigrationKit
import Observation
import SearchKit
import SettingsKit
import WordAudioKit

enum BibleRoute: Hashable {
    case book(BookID)
    case verses(ChapterReference)
    case reader
}

@Observable @MainActor final class AppModel {
    enum Phase {
        case loading
        case failed
        case ready(Reader)
    }

    private(set) var phase = Phase.loading
    let preferences: Preferences
    var settings: ReaderSettings { preferences.choices.reader }
    var tab = AppTab.bible {
        didSet { if tab != .bible { lookup.dismissIfPresented() } }
    }
    var path: [BibleRoute] = [] {
        didSet {
            guard !path.contains(.reader) else { return }
            reader?.leftReader()
            lookup.dismissIfPresented()
        }
    }
    var reader: Reader? {
        guard case .ready(let reader) = phase else { return nil }
        return reader
    }
    var contexts: ReadingContexts? { reader?.contexts }
    var readerFaded = false
    var morePath: [MoreRoute] = []
    let lookup: LookupModel
    let savedVerses: SavedVersesModel
    let search: SearchSession
    let wordAudio: WordAudioPlayer
    let listen = ListenModel()
    let transcript: TranscriptSettingsModel
    let ai: AISettingsModel

    private(set) var migration: MigrationStatusSummary
    private(set) var rehearsalChecks: [RehearsalKeyCheck]?

    private let makeMigration: @MainActor (Bible, Preferences) -> MigrationRunner
    private let makeStudyTabsStore: @MainActor (Bible) -> any CodableStore<StudyTabs>
    private var migrationRunner: MigrationRunner?
    private var isLoading = false
    private var migrationStatusSeen = false

    var showsMigrationBadge: Bool { migration.needsAttention && !migrationStatusSeen }

    private let texts: any BibleTexts

    init(preferences: PreferencesStorage = UserDefaultsPreferencesStorage(),
         texts: any BibleTexts = BundleBibleTexts(),
         savedVerses: any CodableStore<ReferenceCollection> = UserDefaultsReferenceStore(key: SwiftStoreKeys.savedVerses),
         searchHistory: any CodableStore<SearchHistory> = UserDefaultsSearchHistoryStore(key: SwiftStoreKeys.searchHistory),
         speaker: any WordSpeaker = AVSpeechWordSpeaker(),
         studyTabs: @escaping @MainActor (Bible) -> any CodableStore<StudyTabs> = { SeededStudyTabsStore.userDefaults(bible: $0) },
         migration: @escaping @MainActor (Bible, Preferences) -> MigrationRunner = MigrationRunner.live(bible:preferences:)) {
        let preferences = Preferences(storage: preferences)
        self.preferences = preferences
        self.texts = texts
        self.migration = MigrationStatusSummary(report: nil, preferences: preferences.choices,
                                           preferencesSetAside: preferences.setAsideUnreadable)
        makeStudyTabsStore = studyTabs
        self.savedVerses = SavedVersesModel(store: savedVerses)
        search = SearchSession(history: searchHistory)
        wordAudio = WordAudioPlayer(speaker: speaker, preferences: preferences)
        transcript = TranscriptSettingsModel(preferences: preferences, translator: AppleTranslator())
        ai = AISettingsModel(preferences: preferences, onDeviceStatus: { AppleOnDeviceGenerator.availability })
        let onDevice = AppleOnDeviceGenerator()
        let service = AIService(transport: URLSessionTransport(), keys: CredentialStoreKeys(), onDevice: onDevice)
        let images = ImageLookup(planner: ImageQueryPlanner(onDevice: onDevice), service: ImageSearchService())
        lookup = LookupModel(ai: ai, answers: AIAnswerLoader(service: service), images: ImageLookupLoader(lookup: images))
        makeMigration = migration
    }

    func loadIfNeeded() async {
        if case .ready = phase { return }
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        lookup.openDictionary()
        phase = .loading
        do {
            let library = try await Library.load(from: texts)
            let runner = makeMigration(library.chinese, preferences)
            migrationRunner = runner
            showMigration(runner.run())
            savedVerses.load(checkingAgainst: library.chinese)
            search.loadHistory()
            let reader = Reader(library: library, texts: texts, preferences: preferences, search: search,
                                        studyTabs: makeStudyTabsStore(library.chinese),
                                        didChangePage: { [weak self] in self?.lookup.clear() })
            phase = .ready(reader)
            if reader.contexts.page != nil { path = [.reader] }
        } catch {
            phase = .failed
        }
    }

    func sceneLeftForeground() {
        contexts?.flush()
    }

    func sceneBecameActive() {
        Task { await listen.load() }
        ai.reload()
        ai.refreshOnDevice()
    }

    func openAISettings() {
        lookup.dismiss { [weak self] in
            guard let self else { return }
            morePath = [.aiAPI]
            tab = .more
        }
    }

    func retryMigration() {
        guard let migrationRunner else { return }
        showMigration(migrationRunner.run())
        if let reader { savedVerses.load(checkingAgainst: reader.library.chinese) }
        search.loadHistory()
    }

    func resolveMigration(_ step: MigrationStep) {
        guard let migrationRunner else { return }
        showMigration(migrationRunner.resolve(step) ?? migrationRunner.currentReport())
    }

    func migrationStatusOpened() { migrationStatusSeen = true }

    func checkRehearsalKeys() {
        rehearsalChecks = RehearsalKeyCheck.run()
    }

    private func showMigration(_ report: MigrationReport?) {
        migration = MigrationStatusSummary(report: report, preferences: preferences.choices,
                                           preferencesSetAside: preferences.setAsideUnreadable)
    }

    func read(_ chapter: ChapterReference, verse: Int) {
        guard reader?.open(.chapter(chapter, verse: verse)) == true else { return }
        path.append(.reader)
    }

    func show(_ location: SavedVerseRow.Location) {
        guard reader?.open(.savedVerse(location)) == true else { return }
        path = [.reader]
        tab = .bible
    }

    func show(_ result: SearchResult, query: String) {
        guard reader?.open(.searchResult(result.reference, query: query)) == true else { return }
        path = [.reader]
        tab = .bible
    }

    func updateSettings(_ change: (inout ReaderSettings) -> Void) {
        var edited = settings
        change(&edited)
        guard edited != settings else { return }
        if edited.readingMode != settings.readingMode { contexts?.layoutChanged() }
        try? preferences.update { $0.reader = edited }
    }
}
