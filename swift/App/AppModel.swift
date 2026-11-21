import AIKit
import BibleKit
import Foundation
import LibraryKit
import ListenKit
import MigrationKit
import Observation
import SearchKit
import SettingsKit
import WordAudioKit

/// The Chinese Bible and the reader's page order, parsed once at launch. The English text
/// is loaded on its own, after the reader opens and again whenever its version changes.
struct Library: Sendable {
    let chinese: Bible
    let sequence: ReadingSequence

    enum LoadError: Error { case missingResource(String) }

    /// Parses the CUV off the main actor (about 0.3 s on a Mac).
    static func loadBundled() async throws -> Library {
        let cuv = try await Task.detached(priority: .userInitiated) { try parse("CUVS", version: .cuv, parser: CUVParser()) }.value
        return Library(chinese: cuv, sequence: ReadingSequence(cuv))
    }

    /// Parses one bundled English version off the main actor.
    static func loadEnglish(_ version: EnglishVersion) async throws -> Bible {
        try await Task.detached(priority: .userInitiated) {
            switch version {
            case .kjv: try parse("kjv", version: .kjv, parser: KJVParser())
            case .bsb: try parse("bsb", version: .bsb, parser: BSBParser())
            case .asv, .douayRheims: throw LoadError.missingResource(version.rawValue)
            }
        }.value
    }

    /// The text that fills in verses `version` leaves out (the KJV), or nil when it has none.
    /// A copy already loaded is reused, so choosing the BSB does not parse the KJV again if it
    /// was just on screen.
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

/// App state: the selected tab, the Bible tab's navigation and the reader. Views read it
/// and call its intents; persistence goes through the package stores, never UserDefaults
/// directly.
@Observable @MainActor final class AppModel {
    enum Phase {
        case loading
        case failed
        case ready(Library)
    }

    private(set) var phase = Phase.loading
    private(set) var settings: ReaderSettings
    /// The English version chosen in reader settings; KJV by default, as in Flutter.
    private(set) var englishVersion = EnglishVersion.kjv
    /// The English text the reader shows and search covers. Nil while it loads and if it
    /// cannot be read; the reader then shows Chinese alone. After a version change it holds
    /// the previous text until the new one is ready, and the line's tag names the text shown.
    private(set) var english: Bible?
    /// The KJV, held beside a chosen version that leaves verses out (the BSB), to fill them in.
    /// It changes with `english`, never alone. Search never reads it.
    private(set) var englishFallback: Bible?
    /// What the reader shows as English: `english` with `englishFallback` behind it.
    var englishBibles: EnglishBibles? { english.map { EnglishBibles(chosen: $0, fallback: englishFallback) } }
    /// The selected tab. Set it to switch tabs from anywhere, as opening a saved verse does.
    var tab = AppTab.bible {
        // A definition sheet belongs to the reader; it does not follow the reader off its tab.
        didSet { if tab != .bible { lookup.dismissIfPresented() } }
    }
    var path: [BibleRoute] = [] {
        // Leaving the reader ends a search highlight, as popping Flutter's reader route does,
        // and closes the definition sheet, which belongs to the reader. Flutter's modal panel
        // blocked the back button; the Swift sheet leaves it usable.
        didSet {
            guard !path.contains(.reader) else { return }
            searchScope = nil
            lookup.dismissIfPresented()
        }
    }
    /// The reader's visible page, bound to the pager's scroll position.
    var page: ReaderPage? {
        didSet {
            guard page != oldValue else { return }
            chromeVisible = true
            lookup.clear()
            topVerse = nil
            if case .chapter(let reference) = page { remember(reference) }
        }
    }
    /// A verse the reader should scroll to once its chapter is on screen.
    var focusVerse: VerseReference?
    /// The verse at the top of the visible chapter, so a layout switch can keep the place.
    /// Nothing draws from it, so scrolling does not redraw the reader.
    @ObservationIgnored private var topVerse: VerseReference?
    /// The search match the reader highlights: the query, in the one verse opened from the
    /// results. Opening any other passage clears it.
    private(set) var searchScope: SearchMatchScope?
    /// Whether the floating previous/next buttons show; they hide while reading downwards.
    var chromeVisible = true
    /// The More tab's navigation, so the definition sheet can open More → AI API.
    var morePath: [MoreRoute] = []
    /// Tap-to-lookup: the dictionary, segmented verses and the selected word, and the AI
    /// section's answers.
    let lookup: LookupModel
    /// The Saved Verses list in More. Read after the import, which may bring verses across.
    let savedVerses: SavedVersesModel
    /// The Search tab: its field, results and recent searches.
    let search: SearchSession
    /// Word audio: the one speaker and the chosen Mandarin voice, shared by the definition
    /// sheet's pronounce button and More → Audio.
    let wordAudio: WordAudioPlayer
    /// Listen: owned here, not by the tab, so a recording carries on when the user leaves Listen.
    let listen = ListenModel()
    /// Transcript settings and on-device translation, applied live. Read again after the
    /// import, which may bring the old app's choices across.
    let transcript: TranscriptSettingsModel
    /// More → AI API, and what the definition sheet's AI tools will read. Read again after the
    /// import, which may bring the old app's AI choices across.
    let ai: AISettingsModel

    /// What the "Data from the old app" screen shows. Set at every launch.
    private(set) var migration = MigrationStatusSummary(report: nil, extended: nil)
    /// The rehearsal key check's last result; nil until the owner runs it. Rehearsal only.
    private(set) var rehearsalChecks: [RehearsalKeyCheck]?

    private let store: SettingsStore
    private let extendedSettings: any CodableStore<ExtendedSettings>
    private let makeMigration: @MainActor (Bible?) -> MigrationRunner
    private var migrationRunner: MigrationRunner?
    private var englishLoad: Task<Void, Never>?
    private var isLoading = false
    /// Set once the status screen has been opened this launch, which clears the dot.
    private var migrationStatusSeen = false

    /// The dot on the settings button: the import waits on a retry or on the owner.
    var showsMigrationBadge: Bool { migration.needsAttention && !migrationStatusSeen }

    init(store: SettingsStore = UserDefaultsSettingsStore(),
         extendedSettings: any CodableStore<ExtendedSettings> = UserDefaultsExtendedSettingsStore(key: SwiftStoreKeys.extendedSettings),
         savedVerses: any CodableStore<ReferenceCollection> = UserDefaultsReferenceStore(key: SwiftStoreKeys.savedVerses),
         searchHistory: any CodableStore<SearchHistory> = UserDefaultsSearchHistoryStore(key: SwiftStoreKeys.searchHistory),
         speaker: any WordSpeaker = AVSpeechWordSpeaker(),
         migration: @escaping @MainActor (Bible?) -> MigrationRunner = MigrationRunner.live(bible:)) {
        self.store = store
        self.savedVerses = SavedVersesModel(store: savedVerses)
        search = SearchSession(history: searchHistory)
        self.extendedSettings = extendedSettings
        // Read again after the import, which may bring the old app's voice across.
        wordAudio = WordAudioPlayer(speaker: speaker, store: extendedSettings)
        transcript = TranscriptSettingsModel(store: extendedSettings, translator: AppleTranslator())
        ai = AISettingsModel(settings: extendedSettings, onDeviceStatus: { AppleOnDeviceGenerator.availability })
        // The app's one AI service, so its answer cache and shared requests cover every word.
        let service = AIService(transport: URLSessionTransport(), keys: CredentialStoreKeys(), onDevice: AppleOnDeviceGenerator())
        lookup = LookupModel(ai: ai, answers: AIAnswerLoader(service: service))
        makeMigration = migration
        // These settings only theme the loading screen. While the import from the Flutter app
        // could still change them, start from defaults; `loadIfNeeded` reads them after it.
        settings = migration(nil).mayStillImportReaderSettings() ? ReaderSettings() : store.load()
    }

    /// Launch order: the Bibles, then the import from the Flutter app, then the reader
    /// settings, then the reader. Nothing reads or writes reader settings before the import,
    /// and a failed import never holds the reader back: its status shows in settings.
    func loadIfNeeded() async {
        if case .ready = phase { return }
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        // Opens alongside the Bibles; the reader shows without it if it fails.
        lookup.openDictionary()
        phase = .loading
        do {
            let library = try await Library.loadBundled()
            // Runs at every launch: cheap once complete, and it retries a locked Keychain.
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
            phase = .ready(library)
            // The reader opens with Chinese; the English and the search index follow.
            loadEnglish(englishVersion, chinese: library.chinese)
            // Reopen where the reader left off, with the book list one step back. A clean
            // install starts on the book list; choosing a chapter sets the page.
            if let chapter = library.chinese.resumeChapter(for: settings.readingPosition) {
                page = .chapter(chapter)
                path = [.reader]
            }
        } catch {
            phase = .failed
        }
    }

    /// The app came to the foreground. Reads the AI keys again: a launch while the phone was
    /// locked can leave them unreadable, and Apple Intelligence may have been turned on.
    func sceneBecameActive() {
        Task { await listen.load() }
        ai.reload()
        ai.refreshOnDevice()
    }

    /// The definition sheet's way to More → AI API: the sheet closes, then More opens on
    /// that screen. The sheet belongs to the reader and cannot push onto More's stack.
    func openAISettings() {
        lookup.dismiss { [weak self] in
            guard let self else { return }
            morePath = [.aiAPI]
            tab = .more
        }
    }

    /// Runs the import again, then rereads the settings in case it has now brought them across.
    func retryMigration() {
        guard let migrationRunner else { return }
        showMigration(migrationRunner.run())
        settings = store.load()
        wordAudio.reloadSavedVoice()
        ai.reload()
        if case .ready(let library) = phase {
            savedVerses.load(checkingAgainst: library.chinese)
            let version = storedEnglishVersion()
            if version != englishVersion {
                englishVersion = version
                loadEnglish(version, chinese: library.chinese)
            }
        }
        search.loadHistory()
    }

    /// Shows `version` as the English and saves the choice. The reader and search switch
    /// without a relaunch. If the settings store cannot be read, the choice holds for this
    /// launch only: an unreadable store is never written.
    func chooseEnglish(_ version: EnglishVersion) {
        guard version != englishVersion, version.bibleVersion != nil, case .ready(let library) = phase else { return }
        try? EnglishVersionEditor(store: extendedSettings).choose(version)
        englishVersion = version
        loadEnglish(version, chinese: library.chinese)
    }

    private func storedEnglishVersion() -> EnglishVersion {
        (try? EnglishVersionEditor(store: extendedSettings).current()) ?? .kjv
    }

    /// Parses `version` in the background, then rebuilds the search index with it, once.
    /// A newer choice cancels an older load, so a slow parse never replaces a newer text.
    /// If the text cannot be read, the previous text stays, and the picker goes back to it
    /// (the saved choice is left, so the next launch tries again). At launch, with no
    /// previous text, search covers the Chinese alone.
    private func loadEnglish(_ version: EnglishVersion, chinese: Bible) {
        englishLoad?.cancel()
        let reusable = [english, englishFallback].compactMap { $0 }
        englishLoad = Task { [weak self] in
            // Both texts are read together and shown together, so a verse the chosen version
            // lacks never shows "unavailable" for a moment before the fallback arrives.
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
            // The Search tab shows a short wait if it is opened before the first index is ready.
            await search.prepare { SearchIndex(reading: chinese, english: bible) }
        }
    }

    /// Accepts a failed or stuck store as it is. The old app's data is never deleted.
    func resolveMigration(_ step: MigrationStep) {
        guard let migrationRunner else { return }
        showMigration(migrationRunner.resolve(step) ?? migrationRunner.currentReport())
    }

    func migrationStatusOpened() { migrationStatusSeen = true }

    /// Rehearsal only; removed with the Advanced section once the Dev rehearsal has passed.
    func checkRehearsalKeys() {
        rehearsalChecks = RehearsalKeyCheck.run()
    }

    private func showMigration(_ report: MigrationReport?) {
        migration = MigrationStatusSummary(report: report, extended: (try? extendedSettings.load()) ?? nil)
    }

    /// Opens a chapter in the reader that is already showing.
    func open(_ chapter: ChapterReference, verse: Int? = nil) {
        searchScope = nil
        page = .chapter(chapter)
        if let verse, case .ready(let library) = phase {
            focusVerse = library.chinese.verseReference(book: chapter.book, chapter: chapter.number, number: verse)
        }
    }

    /// Opens a chapter from the book list and pushes the reader.
    func read(_ chapter: ChapterReference, verse: Int) {
        open(chapter, verse: verse)
        path.append(.reader)
    }

    /// Shows a verse in the reader on the Bible tab, with the book list one step back, as
    /// a relaunch does. Nothing happens if the verse is not in the Chinese Bible.
    func show(_ location: SavedVerseRow.Location) {
        guard case .ready(let library) = phase,
              let chapter = library.chinese.chapterReference(book: location.book, number: location.chapter) else { return }
        open(chapter, verse: location.verse)
        path = [.reader]
        tab = .bible
    }

    /// Opens a search result in the reader on the Bible tab, with only that verse's matches
    /// highlighted, and records the query in recent searches.
    func show(_ result: SearchResult, query: String) {
        guard case .ready(let library) = phase,
              let chapter = library.chinese.chapterReference(book: result.reference.chapter.book, number: result.reference.chapter.number)
        else { return }
        search.resultOpened()
        open(chapter, verse: result.reference.number)
        path = [.reader]
        searchScope = SearchMatchScope(query: query, verse: result.reference)
        tab = .bible
    }

    /// Follows the reader's vertical scrolling, as the Flutter shell does: hide on a
    /// downward move, show again on an upward move or at the top.
    func readerScrolled(by delta: CGFloat, offset: CGFloat) {
        let visible = offset <= 0 || delta < -4 ? true : delta > 4 ? false : chromeVisible
        if visible != chromeVisible { chromeVisible = visible }
    }

    /// Records the verses of the top row of a chapter page: one verse, or a paragraph
    /// block. A verse already recorded inside that block is kept, so switching layouts
    /// back and forth does not drift to the block's start. Pages beside the visible one in
    /// the pager are ignored.
    func readerScrolled(toRow verses: [VerseReference]) {
        guard let first = verses.first, case .chapter(first.chapter) = page else { return }
        if let topVerse, verses.contains(topVerse) { return }
        topVerse = first
    }

    /// Changes reader settings and saves the changed fields; the reader and every open
    /// sheet update at once. A layout switch rebuilds the chapter's scroll view, so it is
    /// sent back to the verse that was at the top.
    func updateSettings(_ change: (inout ReaderSettings) -> Void) {
        var edited = settings
        change(&edited)
        guard edited != settings else { return }
        if edited.readingMode != settings.readingMode, let topVerse, case .chapter(topVerse.chapter) = page {
            focusVerse = topVerse
        }
        settings = edited
        store.save(edited)
    }

    private func remember(_ reference: ChapterReference) {
        let position = ReadingPosition(reference)
        guard settings.readingPosition != position else { return }
        settings.readingPosition = position
        // The position alone: saving every field would mark them all as set by this app.
        store.savePosition(position)
    }
}
