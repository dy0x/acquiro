import Foundation
import Testing
@testable import SettingsKit

/// The migration counts every stored reader key as the user's choice, so the app must not
/// write keys the user never changed.
@MainActor @Suite struct SettingsWriteTests {
    private let name = "SettingsWriteTests.\(UUID().uuidString)"

    private func keys(_ defaults: UserDefaults) -> Set<String> {
        Set(defaults.persistentDomain(forName: name)?.keys.map { $0 } ?? [])
    }

    @Test func savingAPositionWritesOnlyThePosition() throws {
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = UserDefaultsSettingsStore(defaults: defaults)
        store.savePosition(ReadingPosition(bookAbbr: "John", chapter: 3))
        #expect(keys(defaults) == ["readingPosition"])
        #expect(store.load().readingPosition == ReadingPosition(bookAbbr: "John", chapter: 3))
        store.savePosition(nil)
        #expect(keys(defaults).isEmpty)
    }

    @Test func savingOneChangedSettingWritesOnlyThatKey() throws {
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = UserDefaultsSettingsStore(defaults: defaults)
        var settings = store.load()
        store.save(settings)
        #expect(keys(defaults).isEmpty)
        settings.showPinyin = true
        store.save(settings)
        #expect(keys(defaults) == ["showPinyin"])
        settings.textSize = TextSize(24)
        store.save(settings)
        #expect(keys(defaults) == ["showPinyin", "fontSize"])
        // Back to the default is still a change the user made, so the key stays.
        settings.showPinyin = false
        store.save(settings)
        #expect(defaults.object(forKey: "showPinyin") as? Bool == false)
        #expect(store.load() == settings)
    }

    @Test func everyFieldSaveMarksAllNineKeys() throws {
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        UserDefaultsSettingsStore(defaults: defaults).saveEveryField(ReaderSettings())
        #expect(keys(defaults) == ["themeMode", "accent", "fontStyle", "readingMode", "fontSize", "englishFontSize",
                                   "parallelMode", "showPinyin", "toneColoring"])
    }
}
