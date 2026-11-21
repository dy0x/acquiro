import Foundation
import Testing
@testable import SettingsKit

@MainActor @Suite struct TranscriptSettingsEditorTests {
    private let name = "TranscriptSettingsEditorTests.\(UUID().uuidString)"

    @Test func eachSettingWritesOnlyItsOwnKeyAndReadsBack() throws {
        let store = InMemoryExtendedSettingsStore()
        let editor = TranscriptSettingsEditor(store: store)
        try editor.setChineseSize(TextSize(26))
        try editor.setEnglishSize(TextSize(18))
        try editor.setShowPinyin(true)
        try editor.setToneColoring(true)
        try editor.setShowTranslation(true)
        try editor.setTranslationMode(.fluent)
        let saved = try #require(try store.load())
        #expect(Set(saved.source.keys) == [
            "transcriptFontSize", "transcriptEnglishFontSize", "transcriptShowPinyin",
            "transcriptToneColoring", "transcriptShowTranslation", "transcriptTranslationMode",
        ])
        #expect(saved.transcriptFontSize == 26 && saved.transcriptEnglishFontSize == 18)
        #expect(saved.transcriptShowPinyin && saved.transcriptToneColoring && saved.transcriptShowTranslation)
        #expect(saved.transcriptTranslationMode == .fluent)
        #expect(saved.diagnostics.isEmpty)
    }

    @Test func sizesStayInTheSheetsRange() throws {
        let store = InMemoryExtendedSettingsStore()
        let editor = TranscriptSettingsEditor(store: store)
        try editor.setChineseSize(TextSize(99))
        try editor.setEnglishSize(TextSize(1))
        let saved = try #require(try store.load())
        #expect(saved.transcriptFontSize == 32 && saved.transcriptEnglishFontSize == 14)
    }

    @Test func otherStoredValuesSurviveUntouched_evenOnesTheAppCannotReadOrAreOutOfRange() throws {
        let before = ExtendedSettings(values: [
            "premiumEnabled": .bool(true), "aiProvider": .string("future-provider"),
            "mandarinVoiceId": .string("old"), "transcriptFontSize": .number(40),
            "transcriptTranslationMode": .string("future-mode"),
        ])
        let store = InMemoryExtendedSettingsStore(before)
        try TranscriptSettingsEditor(store: store).setShowPinyin(true)
        let after = try #require(try store.load())
        var expected = before.source
        expected["transcriptShowPinyin"] = .bool(true)
        #expect(after.source == expected)
        // Existing decoding is unchanged: 40 is kept unclamped and the unknown mode falls back.
        #expect(after.transcriptFontSize == 40 && after.transcriptTranslationMode == .fast)
    }

    @Test func settingTheStoredValueWritesNothing() throws {
        let store = InMemoryExtendedSettingsStore(ExtendedSettings(values: ["transcriptShowPinyin": .bool(true)]))
        let editor = TranscriptSettingsEditor(store: store)
        try editor.setShowPinyin(true)
        #expect(try store.load()?.source == ["transcriptShowPinyin": .bool(true)])
        // An explicit choice equal to the default is still stored when nothing is.
        try editor.setToneColoring(false)
        #expect(try store.load()?.source["transcriptToneColoring"] == .bool(false))
    }

    @Test func theUserDefaultsBlobSurvivesARelaunchAsOneKey() throws {
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let key = "settings.extended.v1"
        try TranscriptSettingsEditor(store: UserDefaultsExtendedSettingsStore(key: key, defaults: defaults)).setTranslationMode(.fluent)
        try TranscriptSettingsEditor(store: UserDefaultsExtendedSettingsStore(key: key, defaults: defaults)).setChineseSize(TextSize(24))
        #expect(Set(defaults.persistentDomain(forName: name)?.keys.map { $0 } ?? []) == [key])
        let reloaded = try #require(try UserDefaultsExtendedSettingsStore(key: key, defaults: defaults).load())
        #expect(reloaded.transcriptTranslationMode == .fluent && reloaded.transcriptFontSize == 24)
    }

    @Test func aStoreThatCannotBeReadIsNotOverwritten() throws {
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(Data("bad".utf8), forKey: "settings.extended.v1")
        let editor = TranscriptSettingsEditor(store: UserDefaultsExtendedSettingsStore(key: "settings.extended.v1", defaults: defaults))
        #expect(throws: TranscriptSettingsEditor.Failure.unreadable) { try editor.setShowPinyin(true) }
        #expect(defaults.data(forKey: "settings.extended.v1") == Data("bad".utf8))
    }
}
