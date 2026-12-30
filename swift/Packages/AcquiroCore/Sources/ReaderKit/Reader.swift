import BibleKit
import Foundation
import LibraryKit
import Observation
import SearchKit
import SettingsKit

/// The reader once the Bible is loaded: its reading contexts, the English shown beside the
/// Chinese, the search match it highlights, the layout a chapter is shown in, and whether the
/// reader's toolbar is showing.
@Observable @MainActor public final class Reader {
    /// Where the reader can be sent from outside it.
    public enum Destination: Equatable, Sendable {
        /// A chapter chosen in the passage grids, in the active reading context.
        case chapter(ChapterReference, verse: Int)
        /// A saved verse, in Reading.
        case savedVerse(SavedVerseRow.Location)
        /// A search result, in Reading, with the match highlighted until the reader moves on.
        case searchResult(VerseReference, query: String)
        /// The Go to result of a search for a passage reference, in Reading, at the verse or
        /// the top of the chapter.
        case passage(PassageTarget)
    }

    public let library: Library
    public let contexts: ReadingContexts
    /// The English the reader shows. It follows the stored choice, except that a version that
    /// fails to load leaves the one already showing.
    public private(set) var englishVersion: EnglishVersion
    public private(set) var english: Bible?
    /// The KJV, which fills in verses the chosen version lacks. Nil while the KJV is chosen.
    public private(set) var englishFallback: Bible?
    public private(set) var searchScope: SearchMatchScope?
    public private(set) var toolbarVisible = true

    public var englishBibles: EnglishBibles? { english.map { EnglishBibles(chosen: $0, fallback: englishFallback) } }

    @ObservationIgnored private let texts: any BibleTexts
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let search: SearchSession
    @ObservationIgnored private let didChangePage: @MainActor () -> Void
    @ObservationIgnored private var shownPage: ReaderPage?
    @ObservationIgnored private var requested: EnglishVersion
    @ObservationIgnored private var englishLoad: Task<Void, Never>?

    /// `didChangePage` runs when the reader shows a different page, however it got there.
    public init(library: Library, texts: any BibleTexts, preferences: Preferences, search: SearchSession,
                studyTabs: any CodableStore<StudyTabs>, didChangePage: @escaping @MainActor () -> Void = {}) {
        final class Relay { weak var reader: Reader? }
        let relay = Relay()
        self.library = library
        self.texts = texts
        self.preferences = preferences
        self.search = search
        self.didChangePage = didChangePage
        contexts = ReadingContexts(bible: library.chinese, store: studyTabs, didMove: { relay.reader?.readerMoved($0) })
        shownPage = contexts.page
        let version = preferences.choices.readerEnglish
        englishVersion = version
        requested = version
        relay.reader = self
        loadEnglish(version)
        observe({ preferences.choices.readerEnglish }) { reader, version in
            if version != reader.requested { reader.show(version) }
        }
        var indexedShowsDeuterocanon = preferences.choices.reader.showDeuterocanon
        observe({ preferences.choices.reader.showDeuterocanon }) { reader, shows in
            guard shows != indexedShowsDeuterocanon else { return }
            indexedShowsDeuterocanon = shows
            await reader.prepareSearch()
        }
    }

    /// Runs `changed` with each value `value` takes, for as long as the reader lives.
    private func observe<Value: Sendable>(_ value: @escaping @MainActor @Sendable () -> Value,
                                          _ changed: @escaping @MainActor (Reader, Value) async -> Void) {
        Task { [weak self] in
            for await next in Observations(value) {
                guard let self else { return }
                await changed(self, next)
            }
        }
    }

    /// Saves `version` as the reader's English and loads it. Choosing a version that failed
    /// to load tries it again.
    public func chooseEnglish(_ version: EnglishVersion) {
        guard version != englishVersion, version.bibleVersion != nil else { return }
        guard (try? preferences.update({ $0.chooseEnglish(version) })) != nil else { return }
        show(version)
    }

    @discardableResult
    public func open(_ destination: Destination) -> Bool {
        switch destination {
        case .chapter(let chapter, let verse):
            contexts.open(chapter, verse: verse)
        case .savedVerse(let location):
            guard let chapter = library.chinese.chapterReference(book: location.book, number: location.chapter) else { return false }
            contexts.open(chapter, verse: location.verse, inReading: true)
        case .searchResult(let verse, let query):
            guard let chapter = library.chinese.chapterReference(book: verse.chapter.book, number: verse.chapter.number) else { return false }
            search.resultOpened()
            contexts.open(chapter, verse: verse.number, inReading: true)
            searchScope = SearchMatchScope(query: query, verse: verse)
        case .passage(let target):
            search.resultOpened()
            contexts.open(target.chapter, verse: target.verse, inReading: true)
        }
        return true
    }

    /// The reader was closed, so the search match it showed is done with.
    public func leftReader() { searchScope = nil }

    /// The layout `chapter` is shown in. A search result whose match is only in the English
    /// opens in the verse layout, where the English is shown.
    public func layout(for chapter: Chapter, preferred: ReadingMode) -> ReadingMode {
        guard preferred == .paragraph, let scope = searchScope, scope.verse.chapter == chapter.reference,
              let verse = chapter.verses.first(where: { $0.reference == scope.verse }),
              scope.ranges(in: verse.text, of: verse.reference).isEmpty else { return preferred }
        return .verse
    }

    /// The toolbar shows at the top of a page and while scrolling up, and hides while scrolling
    /// down. Movements of 4 points or less change nothing.
    public func scrolled(by delta: Double, offset: Double) {
        let visible = offset <= 0 || delta < -4 ? true : delta > 4 ? false : toolbarVisible
        if visible != toolbarVisible { toolbarVisible = visible }
    }

    private func readerMoved(_ move: ReadingContexts.Move) {
        if move != .pageTurn { searchScope = nil }
        guard let page = contexts.page, page != shownPage else { return }
        shownPage = page
        toolbarVisible = true
        didChangePage()
    }

    private func show(_ version: EnglishVersion) {
        requested = version
        englishVersion = version
        loadEnglish(version)
    }

    private func loadEnglish(_ version: EnglishVersion) {
        englishLoad?.cancel()
        let reusable = [english, englishFallback].compactMap { $0 }
        let texts = texts
        englishLoad = Task { [weak self] in
            async let chosen = try? Library.loadEnglish(version, from: texts)
            async let fallback = Self.fallback(for: version, reusing: reusable, texts: texts)
            let (loaded, filler) = await (chosen, fallback)
            guard !Task.isCancelled, let self else { return }
            guard let bible = loaded else {
                if let shown = english.flatMap({ EnglishVersion($0.version) }) {
                    englishVersion = shown
                } else {
                    await prepareSearch()
                }
                return
            }
            english = bible
            englishFallback = filler
            await prepareSearch()
        }
    }

    /// Builds the search index with the Deuterocanon shown or hidden as it is now chosen.
    private func prepareSearch() async {
        let chinese = library.chinese, english = englishBibles, shows = preferences.choices.reader.showDeuterocanon
        await search.prepare { SearchIndex(reading: chinese, english: english, showingDeuterocanon: shows) }
    }

    private nonisolated static func fallback(for version: EnglishVersion, reusing loaded: [Bible], texts: some BibleTexts) async -> Bible? {
        guard let fallback = version.fallback, let text = fallback.bibleVersion else { return nil }
        if let have = loaded.first(where: { $0.version == text }) { return have }
        return try? await Library.loadEnglish(fallback, from: texts)
    }
}
