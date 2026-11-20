import Foundation
import Testing
@testable import SettingsKit

/// The migration counts every stored key as the user's choice, so choosing a voice must not
/// write, drop or rewrite any other setting.
@MainActor @Suite struct ExtendedSettingsWriteTests {
    private let name = "ExtendedSettingsWriteTests.\(UUID().uuidString)"

    @Test func savingAVoiceFromNothingStoresOnlyThatKey() throws {
        let store = InMemoryExtendedSettingsStore()
        try store.saveMandarinVoiceID("com.apple.voice.compact.zh-CN.Tingting")
        let saved = try #require(try store.load())
        #expect(saved.source == ["mandarinVoiceId": .string("com.apple.voice.compact.zh-CN.Tingting")])
        #expect(saved.mandarinVoiceId == "com.apple.voice.compact.zh-CN.Tingting")
    }

    @Test func otherStoredValuesSurviveUntouched_evenOnesTheAppCannotRead() throws {
        let before = ExtendedSettings(values: [
            "premiumEnabled": .bool(true), "aiProvider": .string("future-provider"),
            "mandarinVoiceId": .string("old"), "transcriptFontSize": .number(22),
        ])
        let store = InMemoryExtendedSettingsStore(before)
        try store.saveMandarinVoiceID("new")
        let after = try #require(try store.load())
        var expected = before.source
        expected["mandarinVoiceId"] = .string("new")
        #expect(after.source == expected)
        #expect(after.source["aiProvider"] == .string("future-provider"))
        #expect(after.premiumEnabled && after.transcriptFontSize == 22)
    }

    @Test func theUserDefaultsBlobRoundTripsAndStaysOneKey() throws {
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = UserDefaultsExtendedSettingsStore(key: "settings.extended.v1", defaults: defaults)
        try store.saveMandarinVoiceID("male")
        #expect(Set(defaults.persistentDomain(forName: name)?.keys.map { $0 } ?? []) == ["settings.extended.v1"])
        #expect(try store.load()?.mandarinVoiceId == "male")
    }

    @Test func aStoreThatCannotBeReadIsNotOverwritten() throws {
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(Data("bad".utf8), forKey: "settings.extended.v1")
        let store = UserDefaultsExtendedSettingsStore(key: "settings.extended.v1", defaults: defaults)
        #expect(throws: (any Error).self) { try store.saveMandarinVoiceID("male") }
        #expect(defaults.data(forKey: "settings.extended.v1") == Data("bad".utf8))
    }
}
