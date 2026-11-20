import BibleKit
import LibraryKit
import Observation
import SettingsKit

/// The one owner of the saved verses store, held by `AppModel`: the Saved Verses list's
/// rows, removal and one undo. Saving from the reader belongs here too. Every write starts
/// from what the store holds now, never a cached copy, so no write undoes another. A store
/// that cannot be read is shown as such and never written, so nothing in it is lost.
@Observable @MainActor final class SavedVersesModel {
    private(set) var rows: [SavedVerseRow] = []
    private(set) var isUnreadable = false
    /// Set while the last removal can be undone. Each removal gets a new value, which
    /// restarts the undo bar's timer.
    private(set) var undo: UndoToken?

    struct UndoToken: Equatable {
        let id: Int
        fileprivate let removal: ReferenceRemoval
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    }

    private let store: any CodableStore<ReferenceCollection>
    private var bible: Bible?
    private var removals = 0

    init(store: any CodableStore<ReferenceCollection>) { self.store = store }

    /// Reads the store and checks each reference against `bible`.
    func load(checkingAgainst bible: Bible) {
        self.bible = bible
        undo = nil
        rows = current()?.savedVerseRows ?? []
    }

    func remove(_ id: SavedVerseRow.ID) {
        guard let (updated, removal) = current()?.removing(id: id, bible: bible), save(updated) else { return }
        removals += 1
        undo = UndoToken(id: removals, removal: removal)
    }

    /// Puts back the verse the last removal took, in its old place, keeping anything
    /// saved since.
    func undoRemoval() {
        guard let undo, let restored = current()?.restoring(undo.removal, bible: bible), save(restored) else { return }
        self.undo = nil
    }

    /// Ends the chance to undo `token`, unless a later removal has replaced it.
    func expire(_ token: UndoToken) {
        if undo == token { undo = nil }
    }

    /// The store as it is now, checked against the Bible. Nil when empty or unreadable;
    /// an unreadable store is flagged and the rows cleared.
    private func current() -> ReferenceCollection? {
        do {
            let collection = try store.load()
            isUnreadable = false
            return bible.flatMap { collection?.resolving(using: $0) } ?? collection
        } catch {
            isUnreadable = true
            rows = []
            return nil
        }
    }

    private func save(_ updated: ReferenceCollection) -> Bool {
        do { try store.save(updated) } catch { return false }
        rows = updated.savedVerseRows
        return true
    }
}
