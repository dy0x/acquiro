import CredentialsKit
import Foundation
import Security
import Testing
@testable import AIKit
import SettingsKit

/// The AI settings screen's rules: a key goes to the Swift Keychain service and nowhere else,
/// the old app's item is never changed, and settings writes change one key each.
///
/// The values below are made-up placeholders, not keys.
@MainActor @Suite struct AISettingsModelTests {
    /// One Keychain shared by both services, as on the phone, recording every change.
    final class FakeKeychain: KeychainClient {
        var items: [String: Data] = [:]
        var mutations: [(operation: String, service: String)] = []
        /// Every query's service, and whether it asked for the item's data.
        var queries: [(service: String, returnsData: Bool)] = []
        var readStatus: [String: OSStatus] = [:]
        var writeStatus: [String: OSStatus] = [:]

        private func id(_ query: [CFString: Any]) -> (String, String) {
            (query[kSecAttrService] as! String, query[kSecAttrAccount] as! String)
        }

        func copyMatching(_ query: [CFString: Any]) -> (OSStatus, Any?) {
            let (service, account) = id(query)
            queries.append((service, query[kSecReturnData] as? Bool == true))
            if let status = readStatus[service] { return (status, nil) }
            guard let data = items["\(service)/\(account)"] else { return (errSecItemNotFound, nil) }
            return (errSecSuccess, query[kSecReturnData] as? Bool == true ? data : [String: Any]())
        }

        func add(_ attributes: [CFString: Any]) -> OSStatus {
            let (service, account) = id(attributes)
            mutations.append(("add", service))
            if let status = writeStatus[service] { return status }
            guard items["\(service)/\(account)"] == nil else { return errSecDuplicateItem }
            items["\(service)/\(account)"] = attributes[kSecValueData] as? Data
            return errSecSuccess
        }

        func update(_ query: [CFString: Any], attributes: [CFString: Any]) -> OSStatus {
            let (service, account) = id(query)
            mutations.append(("update", service))
            if let status = writeStatus[service] { return status }
            items["\(service)/\(account)"] = attributes[kSecValueData] as? Data
            return errSecSuccess
        }

        func delete(_ query: [CFString: Any]) -> OSStatus {
            let (service, account) = id(query)
            mutations.append(("delete", service))
            if let status = writeStatus[service] { return status }
            return items.removeValue(forKey: "\(service)/\(account)") == nil ? errSecItemNotFound : errSecSuccess
        }

        func value(_ service: String, _ account: CredentialAccount) -> String? {
            items["\(service)/\(account.rawValue)"].map { String(decoding: $0, as: UTF8.self) }
        }

        var legacyMutations: Int { mutations.filter { $0.service == LegacyCredentialReader.service }.count }
        var legacyDataReads: Int { queries.filter { $0.service == LegacyCredentialReader.service && $0.returnsData }.count }
    }

    private let swift = KeychainCredentialStore.service
    private let legacy = LegacyCredentialReader.service
    private let placeholder = "placeholder-value-for-tests"
    private let defaults: UserDefaults
    private let settingsKey = "AISettingsModelTests"
    private let keychain = FakeKeychain()

    init() {
        let suite = "AISettingsModelTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
    }

    private func model() -> AISettingsModel {
        AISettingsModel(settings: UserDefaultsExtendedSettingsStore(key: settingsKey, defaults: defaults),
                        credentials: KeychainCredentialStore(client: keychain),
                        legacy: LegacyCredentialReader(client: keychain),
                        onDeviceStatus: { .available })
    }

    /// Everything the settings store holds, as text.
    private var storedSettings: String {
        defaults.dictionaryRepresentation().values.map { value in
            (value as? Data).map { String(decoding: $0, as: UTF8.self) } ?? "\(value)"
        }.joined(separator: "\n")
    }

    private func describes(_ model: AISettingsModel) -> String {
        var dumped = ""
        dump(model, to: &dumped)
        return dumped + String(describing: model) + String(reflecting: model)
    }

    // MARK: Saving and removing a key

    @Test func savingAKeyWritesOnlyTheSwiftServiceAndKeepsItNowhereElse() {
        let screen = model()
        screen.setPremiumEnabled(true)
        screen.chooseProvider(.openAi)
        #expect(screen.readiness == .needsKey(.openAi))

        screen.saveKey("  \(placeholder)\n", for: .openAi)

        #expect(keychain.value(swift, .openAiApiKey) == placeholder)
        #expect(keychain.value(swift, .deepSeekApiKey) == nil)
        #expect(keychain.legacyMutations == 0)
        #expect(screen.keyState(for: .openAi) == .saved)
        #expect(screen.keyState(for: .deepSeek) == .notSaved)
        #expect(screen.readiness == .ready(AIConfiguration(provider: .openAi, model: "gpt-5.4-mini")))
        #expect(!storedSettings.contains(placeholder))
        #expect(!describes(screen).contains(placeholder))
        // Still saved when the app opens again.
        #expect(model().keyState(for: .openAi) == .saved)
    }

    @Test func aBlankKeySavesNothing() {
        let screen = model()
        screen.saveKey(" \u{FEFF} ", for: .deepSeek)
        #expect(keychain.mutations.isEmpty)
        #expect(screen.keyState(for: .deepSeek) == .notSaved)
    }

    @Test func aFailedSaveKeepsThePreviousKeyAndSaysSo() {
        let screen = model()
        screen.saveKey(placeholder, for: .deepSeek)
        keychain.writeStatus[swift] = errSecInteractionNotAllowed
        screen.saveKey("other-placeholder", for: .deepSeek)

        #expect(screen.notice == .keySaveFailed(hadKey: true))
        #expect(screen.notice?.message == "Could not save the API key securely. Try again. The previous key is still active.")
        #expect(keychain.value(swift, .deepSeekApiKey) == placeholder)
        #expect(screen.keyState(for: .deepSeek) == .saved)

        screen.saveKey(placeholder, for: .openAi)
        #expect(screen.notice?.message == "Could not save the API key securely. Try again.")
    }

    @Test func removingAKeyDeletesOnlyTheSwiftItem() {
        keychain.items["\(legacy)/openAiApiKey"] = Data("old-app-placeholder".utf8)
        let screen = model()
        screen.saveKey(placeholder, for: .openAi)
        screen.removeKey(for: .openAi)

        #expect(keychain.value(swift, .openAiApiKey) == nil)
        #expect(keychain.value(legacy, .openAiApiKey) == "old-app-placeholder")
        #expect(keychain.legacyMutations == 0)
        #expect(screen.keyState(for: .openAi) == .notSaved)
        #expect(screen.notice == nil)
    }

    @Test func anUnreadableKeyIsShownAsUnreadableNotMissing() {
        keychain.items["\(swift)/openAiApiKey"] = Data(placeholder.utf8)
        keychain.readStatus[swift] = errSecInteractionNotAllowed
        let screen = model()
        screen.setPremiumEnabled(true)
        screen.chooseProvider(.openAi)

        #expect(screen.keyState(for: .openAi) == .unreadable)
        #expect(screen.readiness == .keyUnreadable)
        #expect(!screen.offersLegacyKey(for: .openAi))

        keychain.readStatus = [:]
        screen.reload()
        #expect(screen.keyState(for: .openAi) == .saved)
    }

    // MARK: The old app's key

    @Test func theOldKeyIsOfferedOnlyWhenThisAppHasNone() {
        #expect(!model().offersLegacyKey(for: .openAi))

        keychain.items["\(legacy)/openAiApiKey"] = Data("old-app-placeholder".utf8)
        let screen = model()
        #expect(screen.offersLegacyKey(for: .openAi))
        #expect(!screen.offersLegacyKey(for: .deepSeek))
        #expect(!screen.offersLegacyKey(for: .apple))
        // Looking for it does not read it, and nothing is copied until the user asks.
        #expect(keychain.queries.contains { $0.service == legacy })
        #expect(keychain.legacyDataReads == 0)
        #expect(keychain.mutations.isEmpty)
        #expect(screen.keyState(for: .openAi) == .notSaved)

        screen.saveKey(placeholder, for: .openAi)
        #expect(!screen.offersLegacyKey(for: .openAi))
    }

    @Test func usingTheOldKeyCopiesItAndLeavesTheOldItemAsItWas() {
        keychain.items["\(legacy)/deepSeekApiKey"] = Data("old-app-placeholder".utf8)
        let screen = model()
        screen.reload()
        #expect(keychain.legacyDataReads == 0)
        screen.useLegacyKey(for: .deepSeek)

        #expect(keychain.legacyDataReads == 1)
        #expect(keychain.value(swift, .deepSeekApiKey) == "old-app-placeholder")
        #expect(keychain.value(legacy, .deepSeekApiKey) == "old-app-placeholder")
        #expect(keychain.legacyMutations == 0)
        #expect(screen.keyState(for: .deepSeek) == .saved)
        #expect(!screen.offersLegacyKey(for: .deepSeek))
        #expect(screen.notice == nil)
        #expect(!storedSettings.contains("old-app-placeholder"))
        #expect(!describes(screen).contains("old-app-placeholder"))

        // Removing the copied key leaves the old one, which is offered again.
        screen.removeKey(for: .deepSeek)
        #expect(keychain.value(legacy, .deepSeekApiKey) == "old-app-placeholder")
        #expect(screen.offersLegacyKey(for: .deepSeek))
        #expect(keychain.legacyMutations == 0)
    }

    @Test func usingTheOldKeyNeverReplacesAKeySavedHere() {
        keychain.items["\(legacy)/openAiApiKey"] = Data("old-app-placeholder".utf8)
        let screen = model()
        screen.saveKey(placeholder, for: .openAi)
        screen.useLegacyKey(for: .openAi)
        #expect(keychain.value(swift, .openAiApiKey) == placeholder)
        #expect(keychain.legacyMutations == 0)
    }

    @Test func aLockedOldItemIsReportedAndNothingIsCopied() {
        keychain.items["\(legacy)/openAiApiKey"] = Data("old-app-placeholder".utf8)
        let screen = model()
        keychain.readStatus[legacy] = errSecInteractionNotAllowed
        screen.useLegacyKey(for: .openAi)

        #expect(screen.notice == .legacyKeyUnreadable)
        #expect(keychain.value(swift, .openAiApiKey) == nil)
        #expect(keychain.legacyMutations == 0)
    }

    @Test func anOldItemThatWentAwayIsReported() {
        keychain.items["\(legacy)/openAiApiKey"] = Data("old-app-placeholder".utf8)
        let screen = model()
        keychain.items["\(legacy)/openAiApiKey"] = nil
        screen.useLegacyKey(for: .openAi)
        #expect(screen.notice == .legacyKeyMissing)
        #expect(!screen.offersLegacyKey(for: .openAi))
    }

    @Test func aFailedCopyIsReportedAsAFailedSave() {
        keychain.items["\(legacy)/openAiApiKey"] = Data("old-app-placeholder".utf8)
        keychain.writeStatus[swift] = errSecInteractionNotAllowed
        let screen = model()
        screen.useLegacyKey(for: .openAi)
        #expect(screen.notice == .keySaveFailed(hadKey: false))
        #expect(screen.keyState(for: .openAi) == .notSaved)
        #expect(keychain.legacyMutations == 0)
    }

    @Test func anOldItemThatIsNotTextIsReportedAsUnusable() {
        keychain.items["\(legacy)/openAiApiKey"] = Data([0xFF, 0xFE])
        let screen = model()
        screen.useLegacyKey(for: .openAi)
        #expect(screen.notice == .legacyKeyInvalid)
        #expect(keychain.value(swift, .openAiApiKey) == nil)
        #expect(keychain.legacyMutations == 0)
    }

    @Test func anUnreadableSavedKeyIsNotReportedAsAFailedCopy() {
        keychain.items["\(legacy)/openAiApiKey"] = Data("old-app-placeholder".utf8)
        let screen = model()
        keychain.readStatus[swift] = errSecInteractionNotAllowed
        screen.useLegacyKey(for: .openAi)
        #expect(screen.notice == .savedKeyUnreadable)
        #expect(keychain.legacyDataReads == 0)
        #expect(keychain.mutations.isEmpty)
    }

    @Test func aFailedSaveOverAnUnreadableKeySaysThePreviousKeyIsStillActive() {
        keychain.items["\(swift)/deepSeekApiKey"] = Data(placeholder.utf8)
        keychain.readStatus[swift] = errSecInteractionNotAllowed
        keychain.writeStatus[swift] = errSecInteractionNotAllowed
        let screen = model()
        screen.saveKey("other-placeholder", for: .deepSeek)
        #expect(screen.notice == .keySaveFailed(hadKey: true))
    }

    @Test func checkingAgainRereadsTheOnDeviceModel() {
        @MainActor final class Device { var availability = AppleIntelligenceAvailability.modelNotReady }
        let device = Device()
        let screen = AISettingsModel(settings: InMemoryExtendedSettingsStore(), credentials: KeychainCredentialStore(client: keychain),
                                     legacy: LegacyCredentialReader(client: keychain), onDeviceStatus: { device.availability })
        screen.setPremiumEnabled(true)
        #expect(screen.readiness == .unavailable(.modelNotReady))
        device.availability = .available
        screen.refreshOnDevice()
        #expect(screen.readiness == .ready(AIConfiguration(provider: .apple)))
    }

    // MARK: Settings

    @Test func settingsChangesPersistAndChangeOnlyTheirOwnKey() throws {
        let store = UserDefaultsExtendedSettingsStore(key: settingsKey, defaults: defaults)
        try store.save(ExtendedSettings(values: ["transcriptFontSize": .number(24), "mandarinVoiceId": .string("kept")]))
        let screen = model()

        screen.setPremiumEnabled(true)
        screen.chooseProvider(.deepSeek)
        screen.setModel("  deepseek-v4-pro ", for: .deepSeek)
        screen.setModel(" \u{FEFF}", for: .openAi)

        let reopened = model()
        #expect(reopened.settings == AISettings(provider: .deepSeek, openAiModel: "gpt-5.4-mini", deepSeekModel: "deepseek-v4-pro", premiumEnabled: true))
        let source = try #require(try store.load()).source
        #expect(source["transcriptFontSize"] == .number(24))
        #expect(source["mandarinVoiceId"] == .string("kept"))
        #expect(source["openAiModel"] == nil)
        #expect(screen.notice == nil)
    }

    @Test func aSavedModelThatIsNotAPresetIsListedAfterThePresets() {
        let screen = model()
        #expect(screen.modelChoices(for: .openAi) == ["gpt-5.4-mini", "gpt-4.1-mini"])
        screen.setModel("custom-model", for: .openAi)
        #expect(screen.modelChoices(for: .openAi) == ["gpt-5.4-mini", "gpt-4.1-mini", "custom-model"])
        #expect(screen.modelChoices(for: .deepSeek) == ["deepseek-flash", "deepseek-v4-pro"])
    }

    @Test func reloadPicksUpWhatTheImportBroughtAcross() throws {
        let store = UserDefaultsExtendedSettingsStore(key: settingsKey, defaults: defaults)
        try store.save(ExtendedSettings(values: ["premiumEnabled": .bool(false)]))
        let screen = model()
        #expect(screen.readiness == .switchedOff)
        try store.save(ExtendedSettings(values: ["premiumEnabled": .bool(true), "aiProvider": .string("apple")]))
        screen.reload()
        #expect(screen.readiness == .ready(AIConfiguration(provider: .apple)))
    }

    @Test func anUnreadableStoreIsNeverWritten() throws {
        defaults.set(Data("not json".utf8), forKey: settingsKey)
        let screen = model()
        #expect(screen.settingsUnreadable)
        screen.setPremiumEnabled(true)
        #expect(screen.notice == .settingsUnreadable)
        #expect(defaults.data(forKey: settingsKey) == Data("not json".utf8))
        #expect(!screen.settings.premiumEnabled)
    }
}
