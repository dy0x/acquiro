import BibleKit
import Foundation
import LibraryKit
import Observation
import SettingsKit

/// The one owner of the study tabs store, held by `AppModel`: the tabs, the active context,
/// every context's place, and one undo. See docs/swift-study-tabs-design.md.
///
/// Places are saved on every switch, pin, close, replace, undo, move and page change, when
/// the scene leaves the foreground (`flush`), and while scrolling at most every 2 s. Scroll
/// reports arrive every frame; they are held aside (not observed) and folded into `state`
/// 0.5 s after scrolling stops, so the strip does not redraw while reading.
///
/// A store that cannot be read is never written, as with saved verses: tabs then work for
/// this launch only, and what is stored stays as it was.
@Observable @MainActor final class StudyTabsModel {
    /// "Closed 罗马书 8" with Undo. Each close or replace gets a new id, which restarts the
    /// undo bar's timer.
    struct UndoNotice: Equatable {
        let id: Int
        let text: String
        fileprivate let token: StudyTabs.ClosedTabs
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    }

    private(set) var state = StudyTabs()
    private(set) var undo: UndoNotice?

    @ObservationIgnored private var store: (any CodableStore<StudyTabs>)?
    @ObservationIgnored private var isUnreadable = false
    /// The active context's latest scroll anchor, not yet folded into `state`.
    @ObservationIgnored private var live: ReaderPlace?
    @ObservationIgnored private var settle: Task<Void, Never>?
    @ObservationIgnored private var throttle: Task<Void, Never>?
    /// Set while the active place could not be shown as stored (a chapter this Bible lacks).
    /// Its stored place is kept until the reader actually moves.
    @ObservationIgnored private var held = false
    @ObservationIgnored private var notices = 0

    var tabs: [StudyTab] { state.tabs }
    var active: StudyTab.ID? { state.active }
    var isFull: Bool { state.tabs.count >= StudyTabs.limit }
    /// The strip shows while any tab is pinned, and stays through the undo window after the
    /// last one closes, so Undo has something to land in.
    var showsStrip: Bool { !state.tabs.isEmpty || undo != nil }

    func load(from store: any CodableStore<StudyTabs>) {
        self.store = store
        do {
            state = try store.load() ?? StudyTabs()
            isUnreadable = false
        } catch {
            state = StudyTabs()
            isUnreadable = true
        }
    }

    /// The tab already in that book and chapter, for the verse menu's Go to Pinned Tab.
    func tab(book: String, chapter: Int) -> StudyTab? {
        state.tabs.first { $0.place.bookAbbr == book && $0.place.chapter == chapter }
    }

    /// Reading's place, reconciled with the remembered reader position.
    func readingPlace(remembered position: ReadingPosition?) -> ReaderPlace? {
        state.readingPlace(remembered: position)
    }

    /// The active context's place as the reader shows it now: the latest scroll anchor when it
    /// is on `page`, else the stored place when that is on `page`, else `page` at verse 1.
    func currentPlace(on page: ReaderPlace, readingFallback position: ReadingPosition?) -> ReaderPlace {
        if let live, live.sameChapter(as: page) { return live }
        let stored = state.active == nil ? readingPlace(remembered: position) : state.activePlace
        if let stored, stored.sameChapter(as: page) { return stored }
        return page
    }

    @discardableResult func pin(_ place: ReaderPlace) -> StudyTabs.PinResult {
        let result = state.pin(place)
        if case .pinned = result {
            undo = nil
            save()
        }
        return result
    }

    func replace(_ id: StudyTab.ID, with place: ReaderPlace) {
        guard let old = state.tabs.first(where: { $0.id == id }), let token = state.replace(id, with: place) else { return }
        showUndo("Replaced \(old.place.chineseTitle)", token)
        save()
    }

    /// Saves `current` into the context being left, then makes `id` active (nil: Reading).
    func select(_ id: StudyTab.ID?, saving current: ReaderPlace?) {
        dropLive()
        // A held (unavailable) place shows a fallback; leaving must not save that fallback over it.
        state.select(id, saving: held ? nil : current)
        held = false
        save()
    }

    /// Closes one tab. `current` is the active context's place now, kept so Undo brings it
    /// back exactly. Returns whether the closed tab was the active one.
    @discardableResult func close(_ id: StudyTab.ID, saving current: ReaderPlace?) -> Bool {
        guard let tab = state.tabs.first(where: { $0.id == id }) else { return false }
        commit(current)
        let wasActive = state.active == id
        guard let token = state.close(id) else { return false }
        showUndo("Closed \(tab.place.chineseTitle)", token)
        save()
        return wasActive
    }

    /// Returns whether a tab was active, so the reader goes back to Reading.
    @discardableResult func closeAll(saving current: ReaderPlace?) -> Bool {
        guard !state.tabs.isEmpty else { return false }
        commit(current)
        let wasActive = state.active != nil
        let count = state.tabs.count
        let token = state.closeAll()
        showUndo(count == 1 ? "Closed \(token.entries[0].tab.place.chineseTitle)" : "Closed \(count) tabs", token)
        save()
        return wasActive
    }

    /// Puts back what the last close or replace took. Returns whether the active context changed.
    @discardableResult func undoLast(saving current: ReaderPlace?) -> Bool {
        guard let undo else { return false }
        commit(current)
        let before = state.active
        state.restore(undo.token)
        self.undo = nil
        save()
        return state.active != before
    }

    /// Whether Undo would make a closed tab active again, so the reader must move.
    var undoChangesActive: Bool {
        guard let token = undo?.token, let previous = token.previousActive else { return false }
        return previous != state.active && token.entries.contains { $0.tab.id == previous }
    }

    func expire(_ notice: UndoNotice) {
        if undo == notice { undo = nil }
    }

    func move(_ id: StudyTab.ID, by distance: Int) {
        let before = state
        state.move(id, by: distance)
        guard state != before else { return }
        undo = nil
        save()
    }

    /// The reader moved to another page inside the active context: swipes, the chevrons, the
    /// passage picker, the book list.
    func pageChanged(to place: ReaderPlace) {
        dropLive()
        held = false
        guard state.activePlace != place else { return }
        state.updateActivePlace(place)
        save()
    }

    /// The active page reported its scroll anchor. `byUser` is false for the report a page
    /// makes when it becomes current, which must not overwrite a held place.
    func scrolled(to place: ReaderPlace, byUser: Bool) {
        if held && !byUser { return }
        held = false
        live = place
        settle?.cancel()
        settle = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            self?.commitLive()
        }
        if throttle == nil {
            throttle = Task { [weak self] in
                try? await Task.sleep(for: .seconds(2))
                self?.throttle = nil
                self?.commitLive()
            }
        }
    }

    /// The active place could not be shown as stored; keep it until the reader moves.
    func holdActivePlace() { held = true }

    /// Folds the latest scroll anchor in and saves; the scene is leaving the foreground.
    func flush() {
        commitLive()
        save()
    }

    private func commit(_ current: ReaderPlace?) {
        dropLive()
        if let current, !held, state.activePlace != current { state.updateActivePlace(current) }
    }

    private func commitLive() {
        guard let place = live else { return }
        live = nil
        guard state.activePlace != place else { return }
        state.updateActivePlace(place)
        save()
    }

    private func dropLive() {
        live = nil
        settle?.cancel()
        settle = nil
        throttle?.cancel()
        throttle = nil
    }

    private func showUndo(_ text: String, _ token: StudyTabs.ClosedTabs) {
        notices += 1
        undo = UndoNotice(id: notices, text: text, token: token)
    }

    private func save() {
        guard let store, !isUnreadable else { return }
        try? store.save(state)
    }
}

extension ReaderPlace {
    init(_ page: ReaderPage) {
        switch page {
        case .title(let book): self.init(bookAbbr: book.rawValue, chapter: nil)
        case .chapter(let reference): self.init(bookAbbr: reference.book.rawValue, chapter: reference.number)
        }
    }

    var book: BookID? { BookID(rawValue: bookAbbr) }

    func sameChapter(as other: ReaderPlace) -> Bool { bookAbbr == other.bookAbbr && chapter == other.chapter }

    /// "罗马书 8", or the book name alone on a title page.
    var chineseTitle: String {
        let name = book?.metadata.chineseName ?? bookAbbr
        return chapter.map { "\(name) \($0)" } ?? name
    }

    /// "Romans 8", for accessibility labels and menu subtitles.
    var englishTitle: String {
        let name = book?.metadata.englishName ?? bookAbbr
        return chapter.map { "\(name) \($0)" } ?? name
    }

    /// The chip's book part: the CUV short name ("罗"), or the full name on a title page.
    var chipBook: String {
        guard let book else { return bookAbbr }
        return chapter == nil ? book.metadata.chineseName : book.metadata.chineseShortName
    }
}
