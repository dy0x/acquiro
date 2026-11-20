import BibleKit
import LibraryKit
import Observation
import SettingsKit

/// The saved verses store as the Saved Verses list uses it: rows, removal and one undo.
/// A store that cannot be read is shown as such and never written, so nothing in it is lost.
@Observable @MainActor final class SavedVersesModel {
    private(set) var rows: [SavedVerseRow] = []
    private(set) var isUnreadable = false
    /// Set while the last removal can be undone. Each removal gets a new value, which
    /// restarts the undo bar's timer.
    private(set) var undo: UndoToken?

    struct UndoToken: Equatable {
        let id: Int
        fileprivate let previous: ReferenceCollection
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    }

    private let store: any CodableStore<ReferenceCollection>
    private var collection: ReferenceCollection?
    private var bible: Bible?
    private var removals = 0

    init(store: any CodableStore<ReferenceCollection>) { self.store = store }

    /// Reads the store and checks each reference against `bible`.
    func load(checkingAgainst bible: Bible) {
        self.bible = bible
        undo = nil
        do {
            collection = try store.load()?.resolving(using: bible)
            isUnreadable = false
        } catch {
            collection = nil
            isUnreadable = true
        }
        rows = collection?.savedVerseRows ?? []
    }

    func remove(_ id: SavedVerseRow.ID) {
        guard !isUnreadable, let collection, let updated = collection.removing(id: id, bible: bible),
              save(updated) else { return }
        removals += 1
        undo = UndoToken(id: removals, previous: collection)
    }

    /// Puts back the verse the last removal took, in its old place.
    func undoRemoval() {
        guard let undo, save(undo.previous) else { return }
        self.undo = nil
    }

    /// Ends the chance to undo `token`, unless a later removal has replaced it.
    func expire(_ token: UndoToken) {
        if undo == token { undo = nil }
    }

    private func save(_ updated: ReferenceCollection) -> Bool {
        do { try store.save(updated) } catch { return false }
        collection = updated
        rows = updated.savedVerseRows
        return true
    }
}
