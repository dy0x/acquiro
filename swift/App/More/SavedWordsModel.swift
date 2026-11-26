import LibraryKit
import Observation
import SettingsKit

@Observable @MainActor final class SavedWordsModel {
    enum SaveOutcome: Equatable {
        case saved
        /// The word was already saved from this passage; nothing changed.
        case alreadySaved
        /// Nothing was saved. `unreadable` when the store could not be read.
        case failed(unreadable: Bool)
    }

    private(set) var words: [SavedWord] = []
    private(set) var isUnreadable = false
    private(set) var undo: UndoToken?

    struct UndoToken: Equatable {
        let id: Int
        fileprivate let removal: SavedWordRemoval
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    }

    private let editor: SavedWordsEditor
    private var removals = 0

    init(store: any CodableStore<SavedWords>) {
        editor = SavedWordsEditor(store: store)
        load()
    }

    /// Reads the store again. Also Try Again for an unreadable store, which is never written.
    func load() {
        undo = nil
        do {
            words = try editor.current().words
            isUnreadable = false
        } catch {
            showUnreadable()
        }
    }

    func word(for entry: SavedWordEntry) -> SavedWord? { words.first { $0.id == entry.id } }
    func word(id: SavedWord.ID) -> SavedWord? { words.first { $0.id == id } }

    func save(_ entry: SavedWordEntry, from context: SavedWordContext) -> SaveOutcome {
        do {
            words = try editor.save(entry, from: context).words
            isUnreadable = false
            return .saved
        } catch .unchanged {
            return .alreadySaved
        } catch .unreadable {
            showUnreadable()
            return .failed(unreadable: true)
        } catch {
            return .failed(unreadable: false)
        }
    }

    func remove(_ id: SavedWord.ID) {
        do {
            let (updated, removal) = try editor.remove(id: id)
            words = updated.words
            removals += 1
            undo = UndoToken(id: removals, removal: removal)
        } catch .unreadable {
            showUnreadable()
        } catch {}
    }

    func undoRemoval() {
        guard let undo else { return }
        do {
            words = try editor.restore(undo.removal).words
        } catch .unreadable {
            showUnreadable()
            return
        } catch .writeFailed {
            return
        } catch {}
        self.undo = nil
    }

    func expire(_ token: UndoToken) {
        if undo == token { undo = nil }
    }

    private func showUnreadable() {
        isUnreadable = true
        words = []
        undo = nil
    }
}
