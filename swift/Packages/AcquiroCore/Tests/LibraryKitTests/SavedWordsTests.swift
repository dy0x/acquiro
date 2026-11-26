import Foundation
import Testing
import SettingsKit
import LibraryKit

private let john316 = SavedWordContext(reference: LibraryReference(bookAbbr: "John", chapter: 3, verse: 16),
                                       text: "神爱世人，甚至将他的独生子赐给他们")
private let rom323 = SavedWordContext(reference: LibraryReference(bookAbbr: "Rom", chapter: 3, verse: 23),
                                      text: "因为世人都犯了罪，亏缺了神的荣耀")
private let world = SavedWordEntry(word: "世人", pinyin: "shì rén", definition: ["people of the world", "mankind"])

@MainActor private struct BrokenStore: CodableStore {
    func load() throws -> SavedWords? { nil }
    func save(_ value: SavedWords) throws { throw CocoaError(.fileWriteUnknown) }
}

@MainActor @Test func savingAWordStoresItsDefinitionAndPassage() throws {
    let editor = SavedWordsEditor(store: InMemorySavedWordsStore())
    let saved = try editor.save(world, from: john316)
    #expect(saved.words.count == 1)
    let word = try #require(saved.words.first)
    #expect(word.word == "世人")
    #expect(word.pinyin == "shì rén")
    #expect(word.definition == ["people of the world", "mankind"])
    #expect(word.contexts == [john316])
    #expect(saved.word(for: world)?.contains(john316) == true)
}

@MainActor @Test func aSecondPassageIsAppendedAfterTheFirst() throws {
    let editor = SavedWordsEditor(store: InMemorySavedWordsStore())
    _ = try editor.save(world, from: john316)
    let later = SavedWordEntry(word: "世人", pinyin: "shì rén", definition: ["changed later"])
    let saved = try editor.save(later, from: rom323)
    #expect(saved.words.count == 1)
    #expect(saved.words[0].contexts == [john316, rom323])
    #expect(saved.words[0].definition == world.definition, "the definition stays as it was first saved")
}

@MainActor @Test func savingFromAPassageAlreadyThereChangesNothing() throws {
    let store = InMemorySavedWordsStore()
    let editor = SavedWordsEditor(store: store)
    let first = try editor.save(world, from: john316)
    let sameVerse = SavedWordContext(reference: try #require(john316.reference), text: "a different text for the same verse")
    #expect(throws: SavedWordsEditor.Failure.unchanged) { try editor.save(world, from: sameVerse) }
    #expect(try store.load() == first)
}

@MainActor @Test func theSameCharactersWithAnotherPinyinAreASeparateEntry() throws {
    let editor = SavedWordsEditor(store: InMemorySavedWordsStore())
    let xing2 = SavedWordEntry(word: "行", pinyin: "xíng", definition: ["to walk"])
    let hang2 = SavedWordEntry(word: "行", pinyin: "háng", definition: ["row"])
    _ = try editor.save(xing2, from: john316)
    let saved = try editor.save(hang2, from: john316)
    #expect(saved.words.map(\.pinyin) == ["xíng", "háng"])
    #expect(saved.words.allSatisfy { $0.contexts == [john316] })
    #expect(saved.words.map(\.id).count == Set(saved.words.map(\.id)).count)
}

@MainActor @Test func removalCanBeUndoneInItsOldPlace() throws {
    let editor = SavedWordsEditor(store: InMemorySavedWordsStore())
    let grace = SavedWordEntry(word: "恩典", pinyin: "ēn diǎn", definition: ["grace"])
    let sin = SavedWordEntry(word: "罪", pinyin: "zuì", definition: ["sin"])
    _ = try editor.save(grace, from: john316)
    _ = try editor.save(world, from: john316)
    let before = try editor.save(world, from: rom323)
    _ = try editor.save(sin, from: rom323)
    let worldID = try #require(before.word(for: world)?.id)
    let (removed, removal) = try editor.remove(id: worldID)
    #expect(removed.words.map(\.word) == ["恩典", "罪"])
    let restored = try editor.restore(removal)
    #expect(restored.words.map(\.word) == ["恩典", "世人", "罪"])
    #expect(restored.words[1].contexts == [john316, rom323])
}

@MainActor @Test func restoringAfterTheWordWasSavedAgainKeepsTheNewEntry() throws {
    let editor = SavedWordsEditor(store: InMemorySavedWordsStore())
    let id = try #require(try editor.save(world, from: john316).words.first?.id)
    let (_, removal) = try editor.remove(id: id)
    _ = try editor.save(world, from: rom323)
    #expect(throws: SavedWordsEditor.Failure.unchanged) { try editor.restore(removal) }
    #expect(try editor.current().words.first?.contexts == [rom323])
}

@MainActor @Test func removingAWordThatIsNotSavedReportsUnchanged() throws {
    let editor = SavedWordsEditor(store: InMemorySavedWordsStore())
    #expect(throws: SavedWordsEditor.Failure.unchanged) { try editor.remove(id: "missing") }
}

@MainActor @Test func anUnreadableStoreIsNeverWritten() throws {
    let defaults = try #require(UserDefaults(suiteName: "SavedWordsTests.unreadable"))
    defaults.removePersistentDomain(forName: "SavedWordsTests.unreadable")
    defer { defaults.removePersistentDomain(forName: "SavedWordsTests.unreadable") }
    let corrupt = Data("not json".utf8)
    defaults.set(corrupt, forKey: "words")
    let editor = SavedWordsEditor(store: UserDefaultsSavedWordsStore(key: "words", defaults: defaults))
    #expect(throws: SavedWordsEditor.Failure.unreadable) { try editor.current() }
    #expect(throws: SavedWordsEditor.Failure.unreadable) { try editor.save(world, from: john316) }
    #expect(throws: SavedWordsEditor.Failure.unreadable) { try editor.remove(id: "世人|shì rén") }
    #expect(defaults.data(forKey: "words") == corrupt)
}

@MainActor @Test func aFailedWriteIsReported() throws {
    let editor = SavedWordsEditor(store: BrokenStore())
    #expect(throws: SavedWordsEditor.Failure.writeFailed) { try editor.save(world, from: john316) }
}

@MainActor @Test func aFreshEditorOnTheSameStoreSeesTheSavedWords() throws {
    let defaults = try #require(UserDefaults(suiteName: "SavedWordsTests.relaunch"))
    defaults.removePersistentDomain(forName: "SavedWordsTests.relaunch")
    defer { defaults.removePersistentDomain(forName: "SavedWordsTests.relaunch") }
    _ = try SavedWordsEditor(store: UserDefaultsSavedWordsStore(key: "words", defaults: defaults)).save(world, from: john316)
    _ = try SavedWordsEditor(store: UserDefaultsSavedWordsStore(key: "words", defaults: defaults)).save(world, from: rom323)
    let relaunched = try SavedWordsEditor(store: UserDefaultsSavedWordsStore(key: "words", defaults: defaults)).current()
    #expect(relaunched.words.count == 1)
    #expect(relaunched.words.first?.definition == world.definition)
    #expect(relaunched.words.first?.contexts == [john316, rom323])
}


private let sermonSession = UUID(uuidString: "6F1E2D3C-4B5A-4978-8695-A4B3C2D1E0F9")!
private let sermon = SavedWordContext(transcriptSession: sermonSession, passageID: "s1/8",
                                      label: "Listening · 23 Nov 2026 at 10:02 · 1:05", text: "世人都需要福音。")

@MainActor @Test func aTranscriptPassageIsAddedToTheEntryForThatWordAndPinyin() throws {
    let editor = SavedWordsEditor(store: InMemorySavedWordsStore())
    _ = try editor.save(world, from: john316)
    let saved = try editor.save(world, from: sermon)
    #expect(saved.words.count == 1)
    #expect(saved.words[0].contexts == [john316, sermon])
    #expect(saved.words[0].contexts[1].reference == nil)
    #expect(saved.words[0].contexts[1].transcriptLabel == "Listening · 23 Nov 2026 at 10:02 · 1:05")
    #expect(saved.word(for: world)?.contains(sermon) == true)
}

@MainActor @Test func savingTheSameTranscriptPassageAgainChangesNothing() throws {
    let store = InMemorySavedWordsStore()
    let editor = SavedWordsEditor(store: store)
    let first = try editor.save(world, from: sermon)
    let revised = SavedWordContext(transcriptSession: sermonSession, passageID: "s1/8",
                                   label: "Renamed · 1:05", text: "世人都需要福音")
    #expect(throws: SavedWordsEditor.Failure.unchanged) { try editor.save(world, from: revised) }
    #expect(try store.load() == first)
    let otherPassage = SavedWordContext(transcriptSession: sermonSession, passageID: "s2/0",
                                        label: "Listening · 23 Nov 2026 at 10:02 · 2:10", text: "世人")
    #expect(try editor.save(world, from: otherPassage).words[0].contexts == [sermon, otherPassage])
}

@MainActor @Test func transcriptAndVerseContextsSurviveARelaunch() throws {
    let defaults = try #require(UserDefaults(suiteName: "SavedWordsTests.transcript"))
    defaults.removePersistentDomain(forName: "SavedWordsTests.transcript")
    defer { defaults.removePersistentDomain(forName: "SavedWordsTests.transcript") }
    _ = try SavedWordsEditor(store: UserDefaultsSavedWordsStore(key: "words", defaults: defaults)).save(world, from: sermon)
    _ = try SavedWordsEditor(store: UserDefaultsSavedWordsStore(key: "words", defaults: defaults)).save(world, from: john316)
    let relaunched = try SavedWordsEditor(store: UserDefaultsSavedWordsStore(key: "words", defaults: defaults)).current()
    #expect(relaunched.words.first?.contexts == [sermon, john316])
}

@MainActor @Test func wordsSavedBeforeTranscriptContextsStillDecode() throws {
    let stored = #"{"words":[{"word":"世人","pinyin":"shì rén","definition":["mankind"],"contexts":[{"reference":{"bookAbbr":"John","chapter":3,"verse":16},"text":"神爱世人"}]}]}"#
    let words = try JSONDecoder().decode(SavedWords.self, from: Data(stored.utf8))
    #expect(words.words.first?.contexts.first?.reference == LibraryReference(bookAbbr: "John", chapter: 3, verse: 16))
}

@MainActor @Test func theContextCountSaysPassagesOnceATranscriptIsAmongThem() throws {
    let editor = SavedWordsEditor(store: InMemorySavedWordsStore())
    #expect(try editor.save(world, from: john316).words[0].contextCount == "1 verse")
    #expect(try editor.save(world, from: rom323).words[0].contextCount == "2 verses")
    #expect(try editor.save(world, from: sermon).words[0].contextCount == "3 passages")
    let grace = SavedWordEntry(word: "恩典", pinyin: "ēn diǎn", definition: ["grace"])
    #expect(try editor.save(grace, from: sermon).word(for: grace)?.contextCount == "1 passage")
}
