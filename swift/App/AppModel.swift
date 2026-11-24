import AIKit
import BibleKit
import Foundation
import ImageSearchKit
import LibraryKit
import ListenKit
import MigrationKit
import Observation
import SearchKit
import SettingsKit
import WordAudioKit

struct Library: Sendable {
    let chinese: Bible
    let sequence: ReadingSequence

    enum LoadError: Error { case missingResource(String) }

    static func loadBundled() async throws -> Library {
        let cuv = try await Task.detached(priority: .userInitiated) { try parse("CUVS", version: .cuv, parser: CUVParser()) }.value
        return Library(chinese: cuv, sequence: ReadingSequence(cuv))
    }

    static func loadEnglish(_ version: EnglishVersion) async throws -> Bible {
        try await Task.detached(priority: .userInitiated) {
            switch version {
            case .kjv: try parse("kjv", version: .kjv, parser: KJVParser())
            case .bsb: try parse("bsb", version: .bsb, parser: BSBParser())
            case .asv, .douayRheims: throw LoadError.missingResource(version.rawValue)
            }
        }.value
    }

    static func loadFallback(for version: EnglishVersion, reusing loaded: [Bible]) async -> Bible? {
        guard let fallback = version.fallback, let text = fallback.bibleVersion else { return nil }
        if let have = loaded.first(where: { $0.version == text }) { return have }
        return try? await loadEnglish(fallback)
    }

    private static func parse(_ name: String, version: BibleVersion, parser: some BibleParser) throws -> Bible {
        guard let url = Bundle.main.url(forResource: name, withExtension: "txt") else {
            throw LoadError.missingResource(name)
        }
        return try Bible(contentsOf: url, version: version, parser: parser)
    }
}

enum BibleRoute: Hashable {
    case book(BookID)
    case verses(ChapterReference)
    case reader
}

@Observable @MainActor final class AppModel {
    enum Phase {
        case loading
        case failed
        case ready(Library, ReadingContexts)
    }

    private(set) var phase = Phase.loading
    private(set) var settings: ReaderSettings
    private(set) var englishVersion = EnglishVersion.kjv
    private(set) var english: Bible?
    private(set) var englishFallback: Bible?
    var englishBibles: EnglishBibles? { english.map { EnglishBibles(chosen: $0, fallback: englishFallback) } }
    var tab = AppTab.bible {
        didSet { if tab != .bible { lookup.dismissIfPresented() } }
    }
    var path: [BibleRoute] = [] {
        didSet {
            guard !path.contains(.reader) else { return }
            searchScope = nil
            lookup.dismissIfPresented()
        }
    }
    var contexts: ReadingContexts? {
        guard case .ready(_, let contexts) = phase else { return nil }
        return contexts
    }
    var readerFaded = false
    private(set) var searchScope: SearchMatchScope?
    var chromeVisible = true
    var morePath: [MoreRoute] = []
    let lookup: LookupModel
    let savedVerses: SavedVersesModel
    let search: SearchSession
    let wordAudio: WordAudioPlayer
    let listen = ListenModel()
    let transcript: TranscriptSettingsModel
    let ai: AISettingsModel

    private(set) var migration = MigrationStatusSummary(report: nil, extended: nil)
    private(set) var rehearsalChecks: [RehearsalKeyCheck]?

    private let store: SettingsStore
    private let extendedSettings: any CodableStore<ExtendedSettings>
    private let makeMigration: @MainActor (Bible?) -> MigrationRunner
    private let makeStudyTabsStore: @MainActor (Bible) -> any CodableStore<StudyTabs>
    @ObservationIgnored private var shownPage: ReaderPage?
    private var migrationRunner: MigrationRunner?
    private var englishLoad: Task<Void, Never>?
    private var isLoading = false
    private var migrationStatusSeen = false

    var showsMigrationBadge: Bool { migration.needsAttention && !migrationStatusSeen }

    init(store: SettingsStore = UserDefaultsSettingsStore(),
         extendedSettings: any CodableStore<ExtendedSettings> = UserDefaultsExtendedSettingsStore(key: SwiftStoreKeys.extendedSettings),
         savedVerses: any CodableStore<ReferenceCollection> = UserDefaultsReferenceStore(key: SwiftStoreKeys.savedVerses),
         searchHistory: any CodableStore<SearchHistory> = UserDefaultsSearchHistoryStore(key: SwiftStoreKeys.searchHistory),
         speaker: any WordSpeaker = AVSpeechWordSpeaker(),
         studyTabs: @escaping @MainActor (Bible) -> any CodableStore<StudyTabs> = { SeededStudyTabsStore.userDefaults(bible: $0) },
         migration: @escaping @MainActor (Bible?) -> MigrationRunner = MigrationRunner.live(bible:)) {
        self.store = store
        makeStudyTabsStore = studyTabs
        self.savedVerses = SavedVersesModel(store: savedVerses)
        search = SearchSession(history: searchHistory)
        self.extendedSettings = extendedSettings
        wordAudio = WordAudioPlayer(speaker: speaker, store: extendedSettings)
        transcript = TranscriptSettingsModel(store: extendedSettings, translator: AppleTranslator())
        ai = AISettingsModel(settings: extendedSettings, onDeviceStatus: { AppleOnDeviceGenerator.availability })
        let onDevice = AppleOnDeviceGenerator()
        let service = AIService(transport: URLSessionTransport(), keys: CredentialStoreKeys(), onDevice: onDevice)
        let images = ImageLookup(planner: ImageQueryPlanner(onDevice: onDevice), service: ImageSearchService())
        lookup = LookupModel(ai: ai, answers: AIAnswerLoader(service: service), images: ImageLookupLoader(lookup: images))
        makeMigration = migration
        settings = migration(nil).mayStillImportReaderSettings() ? ReaderSettings() : store.load()
    }

    func loadIfNeeded() async {
        if case .ready = phase { return }
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        lookup.openDictionary()
        phase = .loading
        do {
            let library = try await Library.loadBundled()
            let runner = makeMigration(library.chinese)
            migrationRunner = runner
            showMigration(runner.run())
            settings = store.load()
            wordAudio.reloadSavedVoice()
            ai.reload()
            await transcript.reload()
            englishVersion = storedEnglishVersion()
            savedVerses.load(checkingAgainst: library.chinese)
            search.loadHistory()
            let contexts = ReadingContexts(bible: library.chinese, store: makeStudyTabsStore(library.chinese),
                                           readingPosition: store.readingPositionSeed(),
                                           didMove: { [weak self] in self?.readerMoved($0) })
            shownPage = contexts.page
            phase = .ready(library, contexts)
            loadEnglish(englishVersion, chinese: library.chinese)
            if contexts.page != nil { path = [.reader] }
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
        settings = store.load()
        wordAudio.reloadSavedVoice()
        ai.reload()
        if case .ready(let library, _) = phase {
            savedVerses.load(checkingAgainst: library.chinese)
            let version = storedEnglishVersion()
            if version != englishVersion {
                englishVersion = version
                loadEnglish(version, chinese: library.chinese)
            }
        }
        search.loadHistory()
    }

    func chooseEnglish(_ version: EnglishVersion) {
        guard version != englishVersion, version.bibleVersion != nil, case .ready(let library, _) = phase else { return }
        try? EnglishVersionEditor(store: extendedSettings).choose(version)
        englishVersion = version
        loadEnglish(version, chinese: library.chinese)
    }

    private func storedEnglishVersion() -> EnglishVersion {
        (try? EnglishVersionEditor(store: extendedSettings).current()) ?? .kjv
    }

    private func loadEnglish(_ version: EnglishVersion, chinese: Bible) {
        englishLoad?.cancel()
        let reusable = [english, englishFallback].compactMap { $0 }
        englishLoad = Task { [weak self] in
            async let chosen = try? Library.loadEnglish(version)
            async let fallback = Library.loadFallback(for: version, reusing: reusable)
            let (loaded, filler) = await (chosen, fallback)
            guard !Task.isCancelled, let self else { return }
            guard let bible = loaded else {
                if let shown = english.flatMap({ EnglishVersion($0.version) }) {
                    englishVersion = shown
                } else {
                    await search.prepare { SearchIndex(reading: chinese, english: nil) }
                }
                return
            }
            english = bible
            englishFallback = filler
            await search.prepare { SearchIndex(reading: chinese, english: bible) }
        }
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
        migration = MigrationStatusSummary(report: report, extended: (try? extendedSettings.load()) ?? nil)
    }

    func read(_ chapter: ChapterReference, verse: Int) {
        contexts?.open(chapter, verse: verse)
        path.append(.reader)
    }

    func show(_ location: SavedVerseRow.Location) {
        guard case .ready(let library, let contexts) = phase,
              let chapter = library.chinese.chapterReference(book: location.book, number: location.chapter) else { return }
        contexts.open(chapter, verse: location.verse, inReading: true)
        path = [.reader]
        tab = .bible
    }

    func show(_ result: SearchResult, query: String) {
        guard case .ready(let library, let contexts) = phase,
              let chapter = library.chinese.chapterReference(book: result.reference.chapter.book, number: result.reference.chapter.number)
        else { return }
        search.resultOpened()
        contexts.open(chapter, verse: result.reference.number, inReading: true)
        path = [.reader]
        searchScope = SearchMatchScope(query: query, verse: result.reference)
        tab = .bible
    }

    func readerScrolled(by delta: CGFloat, offset: CGFloat) {
        let visible = offset <= 0 || delta < -4 ? true : delta > 4 ? false : chromeVisible
        if visible != chromeVisible { chromeVisible = visible }
    }

    func updateSettings(_ change: (inout ReaderSettings) -> Void) {
        var edited = settings
        change(&edited)
        guard edited != settings else { return }
        if edited.readingMode != settings.readingMode { contexts?.layoutChanged() }
        settings = edited
        store.save(edited)
    }

    private func readerMoved(_ move: ReadingContexts.Move) {
        if move != .pageTurn { searchScope = nil }
        guard let page = contexts?.page, page != shownPage else { return }
        shownPage = page
        chromeVisible = true
        lookup.clear()
    }
}
