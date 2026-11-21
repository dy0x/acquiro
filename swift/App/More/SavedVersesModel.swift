import BibleKit
import LibraryKit
import Observation
import SettingsKit

/// The one owner of the saved verses store, held by `AppModel`: the Saved Verses list's
/// rows, removal and one undo, and the reader's save toggle. Every write starts
/// from what the store holds now, never a cached copy, so no write undoes another. A store
/// that cannot be read is shown as such and never written, so nothing in it is lost.
@Observable @MainActor final class SavedVersesModel {
    private(set) var rows: [SavedVerseRow] = [] {
        didSet { savedIDs = Set(rows.map(\.id)) }
    }
    /// The references saved now, so the reader can mark them without a store read per verse.
    private var savedIDs: Set<String> = []
    private(set) var isUnreadable = false
    /// Set while the last removal can be undone. Each removal gets a new value, which
    /// restarts the undo bar's timer.
    private(set) var undo: UndoToken?

    struct UndoToken: Equatable {
        let id: Int
        fileprivate let removal: ReferenceRemoval
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    }

    private let editor: SavedVersesEditor
    private var bible: Bible?
    private var removals = 0

    init(store: any CodableStore<ReferenceCollection>) { editor = SavedVersesEditor(store: store) }

    /// Reads the store and checks each reference against `bible`.
    func load(checkingAgainst bible: Bible) {
        self.bible = bible
        undo = nil
        do {
            rows = try editor.current(bible: bible)?.savedVerseRows ?? []
            isUnreadable = false
        } catch {
            showUnreadable()
        }
    }

    func isSaved(_ reference: LibraryReference) -> Bool { savedIDs.contains(reference.id) }

    /// Saves the verse with the text the reader shows, or removes it if it is saved with any
    /// text. Nil when the store cannot be read or written; nothing is changed then.
    func toggle(_ verse: ReaderVerse) -> SavedVerseChange? {
        run { [editor, bible] () throws(SavedVersesEditor.Failure) in try editor.toggle(verse, bible: bible) }
    }

    func remove(_ id: SavedVerseRow.ID) {
        guard let removal = apply({ [bible] in $0?.removing(id: id, bible: bible) }) else { return }
        removals += 1
        undo = UndoToken(id: removals, removal: removal)
    }

    /// Puts back the verse the last removal took, in its old place, keeping anything
    /// saved since.
    func undoRemoval() {
        guard let undo, apply({ [bible] in $0.map { ($0.restoring(undo.removal, bible: bible), ()) } }) != nil else { return }
        self.undo = nil
    }

    /// Ends the chance to undo `token`, unless a later removal has replaced it.
    func expire(_ token: UndoToken) {
        if undo == token { undo = nil }
    }

    /// Runs an edit on the store as it is now and shows the result. An unreadable store is
    /// flagged and the rows cleared; a failed edit changes nothing.
    private func apply<Result>(_ change: (ReferenceCollection?) -> (ReferenceCollection, Result)?) -> Result? {
        run { [editor, bible] () throws(SavedVersesEditor.Failure) in try editor.edit(bible: bible, change) }
    }

    private func run<Result>(_ operation: () throws(SavedVersesEditor.Failure) -> (ReferenceCollection, Result)) -> Result? {
        do {
            let (updated, result) = try operation()
            isUnreadable = false
            rows = updated.savedVerseRows
            return result
        } catch .unreadable {
            showUnreadable()
        } catch {
            isUnreadable = false
        }
        return nil
    }

    private func showUnreadable() {
        isUnreadable = true
        rows = []
    }
}
