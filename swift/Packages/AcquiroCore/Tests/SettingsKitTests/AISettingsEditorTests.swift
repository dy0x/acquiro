import Foundation
import Testing
@testable import SettingsKit

/// The migration counts every stored key as the user's choice, so changing the AI provider,
/// a model or the AI flag must write that key and no other, from what the store holds now.
@MainActor @Suite struct AISettingsEditorTests {
    private let name = "AISettingsEditorTests.\(UUID().uuidString)"

    /// A store that counts saves, and can refuse them.
    @MainActor final class CountingStore: CodableStore {
        var value: ExtendedSettings?
        var saves = 0
        var failing = false
        init(_ value: ExtendedSettings? = nil) { self.value = value }
        func load() throws -> ExtendedSettings? { value }
        func save(_ value: ExtendedSettings) throws {
            if failing { throw CocoaError(.fileWriteUnknown) }
            saves += 1
            self.value = value
        }
    }

    // Flutter: 'Apple is the default unless a provider was explicitly saved'
    @Test func appleIsTheDefaultUnlessAProviderWasExplicitlySaved() throws {
        #expect(try AISettingsEditor(store: InMemoryExtendedSettingsStore()).current().provider == .apple)
        // A stored key for a provider is not a choice of it, and keys are not preferences.
        let withKey = InMemoryExtendedSettingsStore(ExtendedSettings(values: ["openAiApiKey": .string("test")]))
        #expect(try AISettingsEditor(store: withKey).current().provider == .apple)
        #expect(try withKey.load()?.source["openAiApiKey"] == nil)
        let chosen = InMemoryExtendedSettingsStore(ExtendedSettings(values: ["aiProvider": .string("deepSeek")]))
        #expect(try AISettingsEditor(store: chosen).current().provider == .deepSeek)
    }

    @Test func defaultsMatchFlutter() throws {
        let current = try AISettingsEditor(store: InMemoryExtendedSettingsStore()).current()
        #expect(current == AISettings(provider: .apple, openAiModel: "gpt-5.4-mini", deepSeekModel: "deepseek-flash", premiumEnabled: false))
        #expect(current.model(for: .apple) == "")
        #expect(current.model(for: .openAi) == "gpt-5.4-mini")
        #expect(current.model(for: .deepSeek) == "deepseek-flash")
    }

    // Flutter: 'provider selection, separate keys and model choice work'
    @Test func providerModelsAndFlagAreSeparateChoices() throws {
        let store = InMemoryExtendedSettingsStore()
        let editor = AISettingsEditor(store: store)
        try editor.setPremiumEnabled(true)
        try editor.chooseProvider(.deepSeek)
        try editor.setModel("deepseek-v4-pro", for: .deepSeek)
        var current = try editor.current()
        #expect(current.premiumEnabled && current.provider == .deepSeek)
        #expect(current.deepSeekModel == "deepseek-v4-pro")
        #expect(current.openAiModel == "gpt-5.4-mini")
        try editor.setModel("custom-model", for: .openAi)
        current = try editor.current()
        #expect(current.openAiModel == "custom-model" && current.deepSeekModel == "deepseek-v4-pro")
        // Only the four keys were written.
        #expect(Set(try #require(try store.load()).source.keys) == ["premiumEnabled", "aiProvider", "deepSeekModel", "openAiModel"])
    }

    @Test func eachChangeWritesOnlyItsOwnKey() throws {
        let editor = { (store: InMemoryExtendedSettingsStore) in AISettingsEditor(store: store) }
        let a = InMemoryExtendedSettingsStore()
        try editor(a).chooseProvider(.openAi)
        #expect(try a.load()?.source == ["aiProvider": .string("openAi")])
        let b = InMemoryExtendedSettingsStore()
        try editor(b).setModel("m", for: .deepSeek)
        #expect(try b.load()?.source == ["deepSeekModel": .string("m")])
        let c = InMemoryExtendedSettingsStore()
        try editor(c).setPremiumEnabled(true)
        #expect(try c.load()?.source == ["premiumEnabled": .bool(true)])
    }

    @Test func anExplicitChoiceOfTheDefaultProviderIsStored() throws {
        let store = InMemoryExtendedSettingsStore()
        try AISettingsEditor(store: store).chooseProvider(.apple)
        #expect(try store.load()?.source["aiProvider"] == .string("apple"))
    }

    @Test func otherStoredValuesSurviveUntouched_evenOnesTheAppCannotRead() throws {
        let before = ExtendedSettings(values: [
            "mandarinVoiceId": .string("voice"), "transcriptFontSize": .number(22),
            "wordsOfJesusMode": .string("future-mode"), "aiProvider": .string("future-provider"),
        ])
        let store = InMemoryExtendedSettingsStore(before)
        try AISettingsEditor(store: store).setModel("gpt-x", for: .openAi)
        try AISettingsEditor(store: store).setPremiumEnabled(true)
        let after = try #require(try store.load())
        var expected = before.source
        expected["openAiModel"] = .string("gpt-x")
        expected["premiumEnabled"] = .bool(true)
        #expect(after.source == expected)
        #expect(after.source["aiProvider"] == .string("future-provider"))
        #expect(after.mandarinVoiceId == "voice" && after.transcriptFontSize == 22)
    }

    @Test func everyWriteStartsFromWhatTheStoreHoldsNow() throws {
        let store = InMemoryExtendedSettingsStore()
        let editor = AISettingsEditor(store: store)
        try editor.setModel("first", for: .openAi)
        // Something else changes the store between two calls of the same editor.
        try store.saveMandarinVoiceID("changed-elsewhere")
        try editor.chooseProvider(.openAi)
        let after = try #require(try store.load())
        #expect(after.mandarinVoiceId == "changed-elsewhere")
        #expect(after.openAiModel == "first" && after.aiProvider == .openAi)
    }

    @Test func settingWhatIsAlreadyStoredWritesNothing() throws {
        let store = CountingStore(ExtendedSettings(values: ["aiProvider": .string("openAi"), "openAiModel": .string("m"), "premiumEnabled": .bool(true)]))
        let editor = AISettingsEditor(store: store)
        try editor.chooseProvider(.openAi)
        try editor.setModel("m", for: .openAi)
        try editor.setModel("  m \n", for: .openAi)
        try editor.setPremiumEnabled(true)
        #expect(store.saves == 0)
    }

    @Test func modelNamesAreTrimmedAndAnyNonEmptyNameIsAccepted() throws {
        let store = InMemoryExtendedSettingsStore()
        try AISettingsEditor(store: store).setModel("  my-future-model-9 \n", for: .openAi)
        #expect(try store.load()?.openAiModel == "my-future-model-9")
    }

    /// Flutter trims with Dart's `trim`, which also strips U+FEFF and U+0085.
    @Test func modelNamesAreTrimmedLikeDartAndANameOfOnlyThoseIsEmpty() throws {
        let store = CountingStore()
        let editor = AISettingsEditor(store: store)
        #expect(throws: AISettingsEditor.Failure.emptyModel) { try editor.setModel("\u{FEFF}", for: .openAi) }
        #expect(throws: AISettingsEditor.Failure.emptyModel) { try editor.setModel("\u{85}\u{3000}\u{A0}", for: .deepSeek) }
        #expect(store.saves == 0)
        try editor.setModel("\u{FEFF}\u{85} gpt-x \u{3000}", for: .openAi)
        #expect(store.value?.openAiModel == "gpt-x")
        // Characters Dart keeps stay.
        #expect(AISettingsEditor.trimmedModelName("\u{200B}m\u{200B}") == "\u{200B}m\u{200B}")
    }

    @Test func anEmptyModelAndTheOnDeviceModelAreRefusedAndWriteNothing() throws {
        let store = CountingStore()
        let editor = AISettingsEditor(store: store)
        #expect(throws: AISettingsEditor.Failure.emptyModel) { try editor.setModel("", for: .openAi) }
        #expect(throws: AISettingsEditor.Failure.emptyModel) { try editor.setModel(" \n\t", for: .deepSeek) }
        #expect(throws: AISettingsEditor.Failure.noModelForProvider) { try editor.setModel("x", for: .apple) }
        #expect(store.saves == 0)
    }

    @Test func aStoreThatCannotBeReadIsNotOverwrittenByAnyWrite() throws {
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(Data("bad".utf8), forKey: "settings.extended.v1")
        let editor = AISettingsEditor(store: UserDefaultsExtendedSettingsStore(key: "settings.extended.v1", defaults: defaults))
        #expect(throws: AISettingsEditor.Failure.unreadable) { try editor.chooseProvider(.openAi) }
        #expect(throws: AISettingsEditor.Failure.unreadable) { try editor.setModel("m", for: .openAi) }
        #expect(throws: AISettingsEditor.Failure.unreadable) { try editor.setPremiumEnabled(true) }
        #expect(throws: AISettingsEditor.Failure.unreadable) { try editor.current() }
        #expect(defaults.data(forKey: "settings.extended.v1") == Data("bad".utf8))
    }

    @Test func aFailedSaveIsReportedAndLeavesTheStoreAsItWas() throws {
        let store = CountingStore(ExtendedSettings(values: ["premiumEnabled": .bool(false)]))
        store.failing = true
        let before = store.value
        let editor = AISettingsEditor(store: store)
        #expect(throws: AISettingsEditor.Failure.writeFailed) { try editor.chooseProvider(.deepSeek) }
        #expect(store.value == before)
    }

    @Test func theUserDefaultsBlobRoundTripsAndStaysOneKey() throws {
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = UserDefaultsExtendedSettingsStore(key: "settings.extended.v1", defaults: defaults)
        let editor = AISettingsEditor(store: store)
        try editor.chooseProvider(.openAi)
        try editor.setModel("gpt-5.4", for: .openAi)
        #expect(Set(defaults.persistentDomain(forName: name)?.keys.map { $0 } ?? []) == ["settings.extended.v1"])
        #expect(try editor.current().provider == .openAi)
        #expect(try editor.current().openAiModel == "gpt-5.4")
    }

    @Test func noApiKeyEverEntersTheStoredSettings() throws {
        let store = InMemoryExtendedSettingsStore(ExtendedSettings(values: ["openAiApiKey": .string("sk-x"), "deepSeekApiKey": .string("sk-y")]))
        try AISettingsEditor(store: store).chooseProvider(.openAi)
        let source = try #require(try store.load()).source
        #expect(source["openAiApiKey"] == nil && source["deepSeekApiKey"] == nil)
    }
}
