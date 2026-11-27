import BibleKit
import Foundation
import Observation
import SettingsKit

@Observable @MainActor public final class ReadingContexts {
    public struct Target: Equatable, Sendable {
        public let verse: VerseReference
        public let fraction: Double
        fileprivate let id: Int
    }
    public enum Move: Equatable, Sendable { case pageTurn, contextChange, openedPassage }
    /// Every change to the study tabs. Pinning a chapter a tab already has goes to that tab.
    public enum Request: Equatable, Sendable {
        case select(StudyTab.ID?)
        case pin(ReaderPlace)
        case replace(StudyTab.ID, with: ReaderPlace)
        case close(StudyTab.ID)
        case closeAll
        case undo(UndoNotice)
        case expire(UndoNotice)
        case move(StudyTab.ID, by: Int)
        /// The tab takes the target's slot and the tabs between shift.
        case moveOnto(StudyTab.ID, target: StudyTab.ID)
    }
    /// What a request did that the app shows: whether the reader moved to another context or
    /// place, and a passing notice. Undo notices show through `undo`.
    public struct Outcome: Equatable, Sendable {
        public let movedReader: Bool
        public let notice: String?
    }
    public struct UndoNotice: Equatable, Sendable {
        public let id: Int
        public let text: String
        fileprivate let token: StudyTabs.ClosedTabs
    }
    public struct Replacement: Equatable, Sendable {
        public let tab: StudyTab
        public let available: Bool
    }
    public enum PinChoices: Equatable, Sendable {
        case pin
        case goTo(StudyTab.ID, isActive: Bool)
        case replace([Replacement])
    }
    public private(set) var state = StudyTabs()
    public private(set) var page: ReaderPage?
    public private(set) var target: Target?
    public private(set) var undo: UndoNotice?
    public var currentPlace: ReaderPlace? { live ?? state.activePlace }
    public var readingPlace: ReaderPlace? { state.active == nil ? currentPlace : state.reading }
    public var showsStrip: Bool { !state.tabs.isEmpty || undo != nil }
    private let bible: Bible
    private let store: any CodableStore<StudyTabs>
    private let wait: @MainActor (Duration) async throws -> Void
    private let didMove: @MainActor (Move) -> Void
    @ObservationIgnored private var unreadable = false
    @ObservationIgnored private var held = false
    @ObservationIgnored private var live: ReaderPlace?
    @ObservationIgnored private var unsaved = false
    @ObservationIgnored private var settle: Task<Void, Never>?
    @ObservationIgnored private var throttle: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var reports = 0
    private var notices = 0

    public init(bible: Bible, store: any CodableStore<StudyTabs>,
                wait: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
                didMove: @escaping @MainActor (Move) -> Void = { _ in }) {
        self.bible = bible
        self.store = store
        self.wait = wait
        self.didMove = didMove
        do { state = try store.load() ?? StudyTabs() } catch { unreadable = true }
        guard !unreadable else { return }
        if state.activePlace != nil { showActive() }
    }

    /// Whether `perform` would move the reader now. The app asks before a request, to fade
    /// the reader around it.
    public func movesReader(_ request: Request) -> Bool {
        switch request {
        case .select(let id): return id != state.active && (id == nil || state.tabs.contains { $0.id == id })
        case .pin(let place): return state.tabs.first { $0.place.sameChapter(as: place) }.map { $0.id != state.active } ?? false
        case .close(let id): return state.active == id
        case .closeAll: return state.active != nil
        case .undo(let notice):
            guard undo?.id == notice.id else { return false }
            var now = state
            if let live, !held { now.updateActivePlace(live) }
            var restored = now
            restored.restore(notice.token)
            return restored.active != now.active || restored.activePlace != now.activePlace
        case .replace, .expire, .move, .moveOnto: return false
        }
    }

    @discardableResult public func perform(_ request: Request) -> Outcome {
        flushLive()
        let before = state
        var shown: String?
        switch request {
        case .select(let id):
            state.select(id)
        case .pin(let place):
            switch state.pin(place) {
            case .pinned: undo = nil; shown = "Pinned as a tab"
            case .alreadyPinned(let id): state.select(id)
            case .full: shown = "Eight tabs are pinned"
            }
        case .replace(let id, let place):
            if let old = state.tabs.first(where: { $0.id == id }), let token = state.replace(id, with: place) {
                notice("Replaced \(old.place.chineseTitle)", token)
            }
        case .close(let id):
            if let tab = state.tabs.first(where: { $0.id == id }), let token = state.close(id) {
                notice("Closed \(tab.place.chineseTitle)", token)
            }
        case .closeAll:
            if !state.tabs.isEmpty {
                let token = state.closeAll()
                notice(token.tabs.count == 1 ? "Closed \(token.tabs[0].place.chineseTitle)" : "Closed \(token.tabs.count) tabs", token)
            }
        case .undo(let notice):
            if undo?.id == notice.id { state.restore(notice.token); undo = nil }
        case .expire(let notice):
            if undo?.id == notice.id { undo = nil }
        case .move(let id, let distance):
            state.move(id, by: distance)
            if state != before { undo = nil }
        case .moveOnto(let id, let target):
            if let from = state.tabs.firstIndex(where: { $0.id == id }), let to = state.tabs.firstIndex(where: { $0.id == target }) {
                state.move(id, by: to - from)
            }
            if state != before { undo = nil }
        }
        let moved = state.active != before.active || state.activePlace != before.activePlace
        if moved { showActive(); didMove(.contextChange) }
        if state != before || unsaved { save() }
        return Outcome(movedReader: moved, notice: shown)
    }

    public func turnPage(to page: ReaderPage) {
        guard self.page != page else { return }
        flushLive()
        dropScrollWork()
        self.page = page
        state.updateActivePlace(ReaderPlace(page))
        save()
        didMove(.pageTurn)
    }

    /// External jumps select Reading atomically, without overwriting the departing tab.
    public func open(_ chapter: ChapterReference, verse: Int? = nil, inReading: Bool = false) {
        if inReading, state.active != nil { flushLive(); state.select(nil) }
        flushLive()
        var place = ReaderPlace(.chapter(chapter))
        if let verse, bible.verseReference(book: chapter.book, chapter: chapter.number, number: verse) != nil { place.verse = verse }
        state.updateActivePlace(place)
        showActive()
        save()
        didMove(.openedPassage)
    }

    /// Nil for a title page, and for a place this Bible lacks (an unavailable place is kept
    /// where it is, never copied).
    public func pinChoices(for place: ReaderPlace) -> PinChoices? {
        guard let chapter = place.chapter else { return nil }
        if let tab = state.tabs.first(where: { $0.place.sameChapter(as: place) }) {
            return .goTo(tab.id, isActive: tab.id == state.active)
        }
        guard let book = place.book, bible.verseReference(book: book, chapter: chapter, number: place.verse) != nil else { return nil }
        return state.tabs.count < StudyTabs.limit ? .pin : .replace(state.tabs.map { Replacement(tab: $0, available: $0.id != state.active) })
    }

    /// Reports where the reader has scrolled to, from the rows the page has laid out. The top
    /// row is the first whose bottom is below `top`, or the last row when all are above it. A
    /// row of one verse also records how far into it `top` is, rounded to hundredths and kept
    /// below 1; a row of several verses (a paragraph block) records none. Within the top row
    /// the current verse stays current while it is in it.
    public func reportScroll(_ rows: [ReaderRow], top: Double) {
        guard let row = rows.first(where: { $0.maxY > top + 0.5 }) ?? rows.last, !row.verses.isEmpty else { return }
        var fraction = 0.0
        if row.verses.count == 1 {
            let height = max(row.maxY - row.minY, 1)
            fraction = (min(0.99, max(0, (top - row.minY) / height)) * 100).rounded() / 100
        }
        reportScroll(topRow: row.verses, fraction: fraction)
    }

    private func reportScroll(topRow: [VerseReference], fraction: Double) {
        guard !held, target == nil, let first = topRow.first,
              page == .chapter(first.chapter) else { return }
        let current = currentPlace
        let verse = topRow.first { $0.number == current?.verse } ?? first
        live = ReaderPlace(bookAbbr: first.chapter.book.rawValue, chapter: first.chapter.number,
                           verse: verse.number, verseOffset: fraction)
        reports += 1
        let report = reports, context = generation
        settle?.cancel()
        settle = Task { [weak self, wait] in
            do { try await wait(.milliseconds(500)) } catch { return }
            guard let self, !Task.isCancelled, generation == context, reports == report else { return }
            saveScroll()
        }
        if throttle == nil {
            throttle = Task { [weak self, wait] in
                do { try await wait(.seconds(2)) } catch { return }
                guard let self, !Task.isCancelled, generation == context else { return }
                throttle = nil
                saveScroll()
            }
        }
    }
    public func arrived(at target: Target) { if self.target == target { self.target = nil } }
    public func layoutChanged() {
        guard !held, var place = currentPlace else { return }
        flushLive()
        place.verseOffset = 0
        state.updateActivePlace(place)
        showActive()
        save()
    }
    public func flush() { flushLive(); save() }

    private func dropScrollWork() {
        generation += 1
        settle?.cancel(); settle = nil
        throttle?.cancel(); throttle = nil
        target = nil
        held = false
    }
    private func showActive() {
        dropScrollWork()
        if let place = state.activePlace, let book = BookID(rawValue: place.bookAbbr), bible.books.contains(where: { $0.id == book }) {
            guard let number = place.chapter else { page = .title(book); return }
            guard let chapter = bible.chapterReference(book: book, number: number) else {
                page = .title(book); held = true; return
            }
            page = .chapter(chapter)
            let verse = bible.verseReference(book: book, chapter: number, number: place.verse)
            held = verse == nil
            target = (verse ?? bible.verseReference(book: book, chapter: number, number: 1)).map {
                Target(verse: $0, fraction: verse == nil ? 0 : place.verseOffset, id: generation)
            }
        } else {
            let chapter = bible.chapterReference(book: .gen, number: 1)!
            page = .chapter(chapter)
            held = true
            target = bible.verseReference(book: chapter.book, chapter: chapter.number, number: 1).map { Target(verse: $0, fraction: 0, id: generation) }
        }
    }
    private func flushLive() {
        defer { live = nil }
        guard let live, !held, state.activePlace != live else { return }
        state.updateActivePlace(live)
        unsaved = true
    }
    private func saveScroll() {
        flushLive()
        if unsaved { save() }
    }
    private func save() {
        unsaved = false
        if !unreadable { try? store.save(state) }
    }
    private func notice(_ text: String, _ token: StudyTabs.ClosedTabs) {
        notices += 1
        undo = UndoNotice(id: notices, text: text, token: token)
    }
}

/// One laid-out row of a chapter page: a verse, or a paragraph block of several, with its top
/// and bottom in the page's scroll coordinates.
public struct ReaderRow: Equatable, Sendable {
    public let verses: [VerseReference]
    public let minY: Double
    public let maxY: Double
    public init(verses: [VerseReference], minY: Double, maxY: Double) {
        self.verses = verses; self.minY = minY; self.maxY = maxY
    }
}
