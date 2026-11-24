import CredentialsKit
import Foundation
import Testing
@testable import AIKit
import SettingsKit

@MainActor @Suite struct AIDefaultTests {
    @MainActor final class CountingStore: CodableStore {
        var value: ExtendedSettings?
        var saves = 0
        var unreadable = false
        init(_ value: ExtendedSettings? = nil) { self.value = value }
        func load() throws -> ExtendedSettings? {
            if unreadable { throw CocoaError(.coderReadCorrupt) }
            return value
        }
        func save(_ value: ExtendedSettings) throws {
            saves += 1
            self.value = value
        }
    }

    private let keychain = AISettingsModelTests.FakeKeychain()

    private func model(_ store: CountingStore, onDevice: AppleIntelligenceAvailability = .available) -> AISettingsModel {
        AISettingsModel(settings: store, credentials: KeychainCredentialStore(client: keychain),
                        legacy: LegacyCredentialReader(client: keychain), onDeviceStatus: { onDevice })
    }

    private func saved(_ values: [String: StoredValue]) -> CountingStore {
        CountingStore(ExtendedSettings(values: values))
    }

    @Test func aFreshInstallWithAUsableOnDeviceModelHasAIOnWithAppleAndWritesNothing() {
        let store = CountingStore()
        let screen = model(store)
        #expect(screen.settings.premiumEnabled)
        #expect(screen.settings.provider == .apple)
        #expect(screen.readiness == .ready(AIConfiguration(provider: .apple, model: "")))
        screen.reload()
        screen.refreshOnDevice()
        #expect(store.saves == 0)
        #expect(store.value == nil)
        #expect(keychain.mutations.isEmpty)
    }

    @Test func theDefaultFollowsWhetherTheModelCanBeUsed() {
        let expected: [AppleIntelligenceAvailability: Bool] = [
            .available: true, .modelNotReady: true, .appleIntelligenceNotEnabled: true,
            .deviceNotEligible: false, .unavailable: false,
        ]
        #expect(Set(expected.keys) == Set(AppleIntelligenceAvailability.allCases))
        for (availability, isOn) in expected {
            let store = CountingStore()
            let screen = model(store, onDevice: availability)
            #expect(screen.settings.premiumEnabled == isOn, "\(availability)")
            #expect(store.saves == 0, "\(availability)")
        }
    }

    @Test func withAppleIntelligenceTurnedOffTheSectionShowsTheHint() {
        let screen = model(CountingStore(), onDevice: .appleIntelligenceNotEnabled)
        #expect(screen.readiness == .unavailable(.appleIntelligenceNotEnabled))
        #expect(screen.readiness.hint == "Enable Apple Intelligence in your device settings.")
    }

    @Test func aDeviceThatCannotRunTheModelKeepsAIOff() {
        let screen = model(CountingStore(), onDevice: .deviceNotEligible)
        #expect(screen.readiness == .switchedOff)
    }

    @Test func theDefaultIsReadAgainWhenTheModelsAvailabilityChanges() {
        let store = CountingStore()
        var availability = AppleIntelligenceAvailability.deviceNotEligible
        let screen = AISettingsModel(settings: store, credentials: KeychainCredentialStore(client: keychain),
                                     legacy: LegacyCredentialReader(client: keychain), onDeviceStatus: { availability })
        #expect(!screen.settings.premiumEnabled)
        availability = .available
        screen.refreshOnDevice()
        #expect(screen.settings.premiumEnabled)
        #expect(store.saves == 0)
    }

    @Test func aSavedOffStaysOff() {
        let store = saved(["premiumEnabled": .bool(false)])
        let screen = model(store)
        #expect(!screen.settings.premiumEnabled)
        #expect(screen.readiness == .switchedOff)
        #expect(store.saves == 0)
    }

    @Test func aSavedOnStaysOnWithoutTheModel() {
        let screen = model(saved(["premiumEnabled": .bool(true)]), onDevice: .deviceNotEligible)
        #expect(screen.settings.premiumEnabled)
    }

    @Test func aSavedValueOfTheWrongTypeIsNotReplacedByTheDefault() {
        let screen = model(saved(["premiumEnabled": .string("yes")]))
        #expect(!screen.settings.premiumEnabled)
    }

    @Test func aSavedCloudProviderNeverGetsTheDefault() {
        for provider in ["openAi", "deepSeek"] {
            let store = saved(["aiProvider": .string(provider)])
            let screen = model(store)
            #expect(!screen.settings.premiumEnabled, "\(provider)")
            #expect(screen.settings.provider.rawValue == provider)
            #expect(screen.readiness == .switchedOff)
            #expect(store.saves == 0)
        }
    }

    @Test func aSavedCloudProviderWithTheSwitchOnStaysAsSaved() {
        let screen = model(saved(["aiProvider": .string("openAi"), "premiumEnabled": .bool(true)]))
        #expect(screen.settings.premiumEnabled && screen.settings.provider == .openAi)
        #expect(screen.readiness == .needsKey(.openAi))
    }

    @Test func settingsImportedFromFlutterKeepTheirValues() {
        let off = saved(["premiumEnabled": .bool(false), "aiProvider": .string("apple")])
        #expect(!model(off).settings.premiumEnabled)
        let cloud = saved(["premiumEnabled": .bool(true), "aiProvider": .string("deepSeek"), "deepSeekModel": .string("deepseek-v4-pro")])
        let screen = model(cloud)
        #expect(screen.settings == AISettings(provider: .deepSeek, openAiModel: "gpt-5.4-mini", deepSeekModel: "deepseek-v4-pro", premiumEnabled: true))
        #expect(cloud.saves == 0)
    }

    @Test func anUnreadableStoreIsNeverWrittenAndNeverTurnsAIOn() {
        let store = saved(["premiumEnabled": .bool(false)])
        store.unreadable = true
        let screen = model(store)
        #expect(screen.settingsUnreadable)
        #expect(!screen.settings.premiumEnabled)
        screen.setPremiumEnabled(true)
        screen.chooseProvider(.openAi)
        screen.setModel("some-model", for: .openAi)
        #expect(store.saves == 0)
        #expect(screen.notice == .settingsUnreadable)
        #expect(!screen.settings.premiumEnabled)
    }

    @Test func turningTheDefaultOffSavesOffAndItStaysOffAfterARelaunch() {
        let store = CountingStore()
        let screen = model(store)
        #expect(screen.settings.premiumEnabled)
        screen.setPremiumEnabled(false)
        #expect(store.saves == 1)
        #expect(store.value?.source == ["premiumEnabled": .bool(false)])
        #expect(!screen.settings.premiumEnabled)
        let relaunched = model(store)
        #expect(!relaunched.settings.premiumEnabled)
        #expect(relaunched.readiness == .switchedOff)
        #expect(store.saves == 1)
    }

    @Test func turningTheDefaultOnSavesItAsTheReadersChoice() {
        let store = CountingStore()
        let screen = model(store)
        screen.setPremiumEnabled(true)
        #expect(store.value?.source == ["premiumEnabled": .bool(true)])
        #expect(model(store, onDevice: .deviceNotEligible).settings.premiumEnabled)
    }

    @Test func choosingACloudProviderKeepsTheSwitchTheReaderSawOn() {
        let store = CountingStore()
        let screen = model(store)
        screen.chooseProvider(.openAi)
        #expect(store.value?.source == ["premiumEnabled": .bool(true), "aiProvider": .string("openAi")])
        #expect(screen.settings.premiumEnabled && screen.settings.provider == .openAi)
        #expect(screen.readiness == .needsKey(.openAi))
        #expect(keychain.mutations.isEmpty)
    }

    @Test func choosingAProviderWithTheSwitchSavedOffWritesOnlyTheProvider() {
        let store = saved(["premiumEnabled": .bool(false)])
        let screen = model(store)
        screen.chooseProvider(.deepSeek)
        #expect(store.value?.source == ["premiumEnabled": .bool(false), "aiProvider": .string("deepSeek")])
        #expect(!screen.settings.premiumEnabled)
    }

    @Test func unrelatedValuesInTheStoreSurviveTheFirstWrite() {
        let store = saved(["mandarinVoiceId": .string("voice-1"), "openAiModel": .string("custom")])
        let screen = model(store)
        screen.setPremiumEnabled(false)
        #expect(store.value?.source["mandarinVoiceId"] == .string("voice-1"))
        #expect(store.value?.source["openAiModel"] == .string("custom"))
        #expect(store.saves == 1)
    }

    @Test func theDefaultNeverSelectsACloudProviderOrSavesAKey() {
        let store = CountingStore()
        let screen = model(store)
        #expect(screen.settings.provider == .apple)
        #expect(screen.keyState(for: .openAi) == .notSaved && screen.keyState(for: .deepSeek) == .notSaved)
        #expect(keychain.mutations.isEmpty)
    }
}
