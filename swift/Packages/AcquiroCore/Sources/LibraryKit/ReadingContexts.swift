import BibleKit
import Foundation
import Observation
import SettingsKit

/// Owns all reading places; UI adapters supply animation and scroll geometry.
@Observable @MainActor public final class ReadingContexts {
    public struct Target: Equatable, Sendable {
        public let verse: VerseReference
        public let fraction: Double
    }
    public enum Move: Equatable, Sendable { case pageTurn, contextChange, openedPassage }
    public enum Request: Equatable, Sendable { case select(StudyTab.ID?), close(StudyTab.ID), closeAll, undo }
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
    @ObservationIgnored private var settle: Task<Void, Never>?
    @ObservationIgnored private var throttle: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var reports = 0
    private var notices = 0
    // Change this one line when undoing a replacement should also move an active reader.
    private let followsRestoredActivePlaceOnUndo = false

    public init(bible: Bible, store: any CodableStore<StudyTabs>, readingPosition: ReadingPosition? = nil,
                wait: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
                didMove: @escaping @MainActor (Move) -> Void = { _ in }) {
        self.bible = bible
        self.store = store
        self.wait = wait
        self.didMove = didMove
        do { state = try store.load() ?? StudyTabs() } catch { unreadable = true }
        guard !unreadable else { return }
        if state.reading == nil, let readingPosition {
            let active = state.active
            state.select(nil)
            state.updateActivePlace(ReaderPlace(bookAbbr: readingPosition.bookAbbr, chapter: readingPosition.chapter))
            state.select(active)
            save()
        }
        if state.activePlace != nil { showActive() }
    }

    /// Re-evaluated by perform: an animation may delay the actual request.
    public func movesReader(_ request: Request) -> Bool {
        switch request {
        case .select(let id): return id != state.active && (id == nil || state.tabs.contains { $0.id == id })
        case .close(let id): return state.active == id
        case .closeAll: return state.active != nil
        case .undo:
            guard let token = undo?.token else { return false }
            var restored = state
            restored.restore(token)
            return restored.active != state.active
                || (followsRestoredActivePlaceOnUndo && restored.activePlace != state.activePlace)
        }
    }

    public func perform(_ request: Request) {
        let moves = movesReader(request)
        flushLive()
        switch request {
        case .select(let id):
            guard moves else { return }
            state.select(id)
        case .close(let id):
            guard let tab = state.tabs.first(where: { $0.id == id }), let token = state.close(id) else { return }
            notice("Closed \(title(tab.place))", token)
        case .closeAll:
            guard !state.tabs.isEmpty else { return }
            let token = state.closeAll()
            notice(token.entries.count == 1 ? "Closed \(title(token.entries[0].tab.place))" : "Closed \(token.entries.count) tabs", token)
        case .undo:
            guard let undo else { return }
            state.restore(undo.token)
            self.undo = nil
        }
        if moves { showActive(); didMove(.contextChange) }
        save()
    }

    public func turnPage(to page: ReaderPage) {
        guard self.page != page else { return }
        move(to: page, verse: nil, reason: .pageTurn)
    }

    /// External jumps select Reading atomically, without overwriting the departing tab.
    public func open(_ chapter: ChapterReference, verse: Int? = nil, inReading: Bool = false) {
        if inReading, state.active != nil { flushLive(); state.select(nil) }
        move(to: .chapter(chapter), verse: verse, reason: .openedPassage)
    }

    public func pinChoices(for place: ReaderPlace) -> PinChoices {
        if let tab = state.tabs.first(where: { $0.place.bookAbbr == place.bookAbbr && $0.place.chapter == place.chapter }) {
            return .goTo(tab.id, isActive: tab.id == state.active)
        }
        return state.tabs.count < StudyTabs.limit ? .pin : .replace(state.tabs.map { Replacement(tab: $0, available: $0.id != state.active) })
    }

    @discardableResult public func pin(_ place: ReaderPlace) -> StudyTabs.PinResult {
        flushLive()
        let result = state.pin(place)
        if case .pinned = result { undo = nil; save() }
        return result
    }
    public func replace(_ id: StudyTab.ID, with place: ReaderPlace) {
        flushLive()
        guard let old = state.tabs.first(where: { $0.id == id }), let token = state.replace(id, with: place) else { return }
        notice("Replaced \(title(old.place))", token)
        save()
    }
    public func move(_ id: StudyTab.ID, by distance: Int) {
        flushLive()
        let before = state
        state.move(id, by: distance)
        if before != state { undo = nil; save() }
    }
    public func expire(_ notice: UndoNotice) { if undo?.id == notice.id { undo = nil } }

    public func reportScroll(topRow: [VerseReference], fraction: Double) {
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
            flushLive(); save()
        }
        if throttle == nil {
            throttle = Task { [weak self, wait] in
                do { try await wait(.seconds(2)) } catch { return }
                guard let self, !Task.isCancelled, generation == context else { return }
                throttle = nil
                flushLive(); save()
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
    }
    public func flush() { flushLive(); save() }

    private func move(to page: ReaderPage, verse: Int?, reason: Move) {
        flushLive()
        held = false
        self.page = page
        let place: ReaderPlace
        switch page {
        case .title(let book): place = ReaderPlace(bookAbbr: book.rawValue, chapter: nil)
        case .chapter(let chapter): place = ReaderPlace(bookAbbr: chapter.book.rawValue, chapter: chapter.number, verse: verse ?? 1)
        }
        state.updateActivePlace(place)
        showActive()
        save()
        didMove(reason)
    }
    private func showActive() {
        generation += 1
        settle?.cancel(); settle = nil
        throttle?.cancel(); throttle = nil
        target = nil
        held = false
        guard let place = state.activePlace else { page = nil; return }
        if let book = BookID(rawValue: place.bookAbbr), bible.books.contains(where: { $0.id == book }) {
            guard let number = place.chapter else { page = .title(book); return }
            guard let chapter = bible.chapterReference(book: book, number: number) else {
                page = .title(book); held = true; return
            }
            page = .chapter(chapter)
            let verse = bible.verseReference(book: book, chapter: number, number: place.verse)
            held = verse == nil
            target = (verse ?? bible.verseReference(book: book, chapter: number, number: 1)).map {
                Target(verse: $0, fraction: verse == nil ? 0 : place.verseOffset)
            }
        } else {
            let chapter = bible.openingChapter(for: nil)
            page = .chapter(chapter)
            held = true
            target = bible.verseReference(book: chapter.book, chapter: chapter.number, number: 1).map { Target(verse: $0, fraction: 0) }
        }
    }
    private func flushLive() {
        if let live, !held { state.updateActivePlace(live) }
        live = nil
    }
    private func save() { if !unreadable { try? store.save(state) } }
    private func notice(_ text: String, _ token: StudyTabs.ClosedTabs) {
        notices += 1
        undo = UndoNotice(id: notices, text: text, token: token)
    }
    private func title(_ place: ReaderPlace) -> String {
        let name = BookID(rawValue: place.bookAbbr)?.metadata.chineseName ?? place.bookAbbr
        return place.chapter.map { "\(name) \($0)" } ?? name
    }
}
