import AIKit
import BibleKit
import Foundation
import ImageSearchKit
import LibraryKit
import ListenKit
import LookupKit
import ReaderKit
import MigrationKit
import Observation
import SearchKit
import SettingsKit
import SwiftUI
import WordAudioKit

enum BibleRoute: Hashable {
    case book(BookID)
    case verses(ChapterReference)
    case reader
}

@Observable @MainActor final class AppModel {
    private let readerLoad: ReaderLoad
    var phase: ReaderLoad.Phase { readerLoad.phase }
    let preferences: Preferences
    var settings: ReaderSettings { preferences.choices.reader }
    var tab = AppTab.bible
    var path: [BibleRoute] = [] {
        didSet { if !path.contains(.reader) { reader?.leftReader() } }
    }
    var reader: Reader? { readerLoad.reader }
    var contexts: ReadingContexts? { reader?.contexts }
    var readerFaded = false
    let readerNotice = ReaderNotice()
    var listenPath: [ListenRoute] = []
    var savedTranscript: TranscriptSession?
    var savedTranscriptLines = TranscriptLines()
    var morePath: [MoreRoute] = []
    let lookup: LookupModel
    let savedVerses: SavedVersesModel
    let savedWords: SavedWordsModel
    let search: SearchSession
    let wordAudio: WordAudioPlayer
    let listen: Listen
    let liveActivity = ListenLiveActivityController()
    let transcript: TranscriptSettingsModel
    let ai: AISettingsModel

    private(set) var migration: MigrationStatusSummary
    private(set) var rehearsalChecks: [RehearsalKeyCheck]?

    private let makeMigration: @MainActor (Bible, Preferences) -> MigrationRunner
    private let makeStudyTabsStore: @MainActor (Bible) -> any CodableStore<StudyTabs>
    private var migrationRunner: MigrationRunner?
    private var migrationStatusSeen = false
    private let texts: any BibleTexts

    var showsMigrationBadge: Bool { migration.needsAttention && !migrationStatusSeen }

    init(preferences: PreferencesStorage = UserDefaultsPreferencesStorage(),
         texts: any BibleTexts = BundleBibleTexts(),
         savedVerses: any CodableStore<ReferenceCollection> = UserDefaultsReferenceStore(key: SwiftStoreKeys.savedVerses),
         savedWords: any CodableStore<SavedWords> = UserDefaultsSavedWordsStore(key: SwiftStoreKeys.savedWords),
         searchHistory: any CodableStore<SearchHistory> = UserDefaultsSearchHistoryStore(key: SwiftStoreKeys.searchHistory),
         speaker: any WordSpeaker = AVSpeechWordSpeaker(),
         studyTabs: @escaping @MainActor (Bible) -> any CodableStore<StudyTabs> = { SeededStudyTabsStore.userDefaults(bible: $0) },
         migration: @escaping @MainActor (Bible, Preferences) -> MigrationRunner = MigrationRunner.live(bible:preferences:)) {
        let preferences = Preferences(storage: preferences)
        self.preferences = preferences
        self.migration = MigrationStatusSummary(report: nil, preferences: preferences.choices,
                                           preferencesSetAside: preferences.setAsideUnreadable)
        makeStudyTabsStore = studyTabs
        self.savedVerses = SavedVersesModel(store: savedVerses)
        self.savedWords = SavedWordsModel(store: savedWords)
        search = SearchSession(history: searchHistory)
        wordAudio = WordAudioPlayer(speaker: speaker, preferences: preferences)
        transcript = TranscriptSettingsModel(preferences: preferences, translator: AppleTranslator())
        listen = Listen.onDevice(preferences: preferences)
        ListenActivityRoute.listen = listen
        ai = AISettingsModel(preferences: preferences, onDeviceStatus: { AppleOnDeviceGenerator.availability })
        let onDevice = AppleOnDeviceGenerator()
        let service = AIService(transport: URLSessionTransport(), keys: CredentialStoreKeys(), onDevice: onDevice)
        let images = ImageLookup(planner: ImageQueryPlanner(onDevice: onDevice), service: ImageSearchService())
        lookup = LookupModel(ai: ai, answers: AIAnswerLoader(service: service), images: ImageLookupLoader(lookup: images))
        makeMigration = migration
        self.texts = texts
        readerLoad = ReaderLoad(texts: texts)
        lookup.followNavigation { [weak self] in self?.lookupScreen ?? LookupScreen() }
    }

    /// Which host Word lookup is on screen in, and the transcript shown there. A word whose host
    /// is no longer shown closes, so switching tabs or leaving the reader or a transcript closes it.
    private var lookupScreen: LookupScreen {
        switch tab {
        case .bible:
            guard path.contains(.reader) else { return LookupScreen() }
            guard recordingPlacement == .transcriptColumn, let session = listen.panel?.transcript?.session else {
                return LookupScreen(host: .reader)
            }
            return LookupScreen(host: .reader,
                                transcript: lookup.transcript(lines: listen.transcriptLines, session: session.id, title: session.title),
                                besideReader: true)
        case .listen:
            if case .transcript(let id)? = listenPath.last {
                guard let savedTranscript, savedTranscript.id == id else { return LookupScreen(host: .transcript) }
                return LookupScreen(host: .transcript,
                                    transcript: lookup.transcript(lines: savedTranscriptLines, session: id, title: savedTranscript.title))
            }
            guard listenPath.isEmpty else { return LookupScreen() }
            guard let session = listen.panel?.transcript?.session else { return LookupScreen(host: .transcript) }
            return LookupScreen(host: .transcript,
                                transcript: lookup.transcript(lines: listen.transcriptLines, session: session.id, title: session.title))
        case .search, .more:
            return LookupScreen()
        }
    }

    /// The window as the shell measures it: its size class, its width and the Dynamic Type scale
    /// on the reader's text.
    var window = ShellWindow()
    /// Whether the live transcript shows beside the reader at regular width while recording. Hiding
    /// it leaves the floating island; the choice lasts until the app quits.
    var transcriptBesideBible = true

    /// Where the recording controls show, nil while nothing records (`ReaderLayout.recording`).
    var recordingPlacement: ReaderLayout.Recording? {
        guard listen.recordingBar(onListenTab: false) != nil else { return nil }
        return ReaderLayout.recording(width: window.width, windowWidth: window.points,
                                      onReader: tab == .bible && path.last == .reader,
                                      columnWanted: transcriptBesideBible,
                                      textSize: settings.textSize, fontScale: window.fontScale)
    }

    func loadIfNeeded() async {
        lookup.openDictionary()
        let opened = await readerLoad.loadIfNeeded(openReader)
        if opened?.contexts.page != nil { path = [.reader] }
    }

    private func openReader(_ library: Library) -> Reader {
        let runner = makeMigration(library.chinese, preferences)
        migrationRunner = runner
        showMigration(runner.run())
        savedVerses.load(checkingAgainst: library.chinese)
        search.loadHistory()
        return Reader(library: library, texts: texts, preferences: preferences, search: search,
                      studyTabs: makeStudyTabsStore(library.chinese),
                      didChangePage: { [weak self] in self?.lookup.pageChanged(to: self?.contexts?.page) })
    }

    /// The one way the app changes the study tabs. A request that moves the reader closes the
    /// definition first and fades the reader around it.
    func perform(_ request: ReadingContexts.Request) {
        guard let contexts else { return }
        guard contexts.movesReader(request) else { return show(contexts.perform(request)) }
        lookup.session.dismiss { [weak self] in
            guard let self else { return }
            withAnimation(.easeOut(duration: 0.1)) { readerFaded = true } completion: { [weak self] in
                self?.show(contexts.perform(request))
                withAnimation(.easeIn(duration: 0.1).delay(0.08)) { self?.readerFaded = false }
            }
        }
    }

    private func show(_ outcome: ReadingContexts.Outcome) {
        if let notice = outcome.notice { readerNotice.show(notice) }
    }

    func sceneLeftForeground() {
        contexts?.flush()
    }

    func sceneBecameActive() {
        Task { await listen.load() }
        ai.reload()
        ai.refreshOnDevice()
    }

    /// The Live Activity's link opens Listen.
    func open(_ url: URL) {
        guard ListenLink.opensListen(url) else { return }
        tab = .listen
    }

    func openAISettings() {
        lookup.session.dismiss { [weak self] in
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

    func show(_ location: SavedVerseRow.Location) { showInReading(.savedVerse(location)) }
    func show(_ result: SearchResult, query: String) { showInReading(.searchResult(result.reference, query: query)) }
    func show(_ target: PassageTarget) { showInReading(.passage(target)) }

    private func showInReading(_ destination: Reader.Destination) {
        guard reader?.open(destination) == true else { return }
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

struct ShellWindow: Equatable {
    var width = WidthClass.compact
    /// Nil until the shell is first measured.
    var points: Double?
    var fontScale = 1.0
}
