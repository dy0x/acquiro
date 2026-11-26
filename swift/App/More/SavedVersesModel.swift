import BibleKit
import LibraryKit
import Observation
import SettingsKit

@Observable @MainActor final class SavedVersesModel {
    private(set) var rows: [SavedVerseRow] = [] {
        didSet { savedIDs = Set(rows.map(\.id)) }
    }
    private var savedIDs: Set<String> = []
    private(set) var isUnreadable = false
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

    /// Try Again for an unreadable store: reads it again and never writes it.
    func reload() {
        guard let bible else { return }
        load(checkingAgainst: bible)
    }

    func isSaved(_ reference: LibraryReference) -> Bool { savedIDs.contains(reference.id) }

    func toggle(_ verse: ReaderVerse) -> SavedVerseChange? {
        run { [editor, bible] () throws(SavedVersesEditor.Failure) in try editor.toggle(verse, bible: bible) }
    }

    func remove(_ id: SavedVerseRow.ID) {
        guard let removal = apply({ [bible] in $0?.removing(id: id, bible: bible) }) else { return }
        removals += 1
        undo = UndoToken(id: removals, removal: removal)
    }

    func undoRemoval() {
        guard let undo, apply({ [bible] in $0.map { ($0.restoring(undo.removal, bible: bible), ()) } }) != nil else { return }
        self.undo = nil
    }

    func expire(_ token: UndoToken) {
        if undo == token { undo = nil }
    }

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
