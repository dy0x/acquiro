import CredentialsKit
import Foundation
import Testing
@testable import AIKit
import SettingsKit

@MainActor @Suite struct AIDefaultTests {
    @MainActor final class CountingStore: PreferencesStorage {
        var data: Data?
        var saves = 0
        init(_ choices: PreferenceChoices? = nil) { data = choices.flatMap { try? JSONEncoder().encode($0) } }
        var choices: PreferenceChoices? { data.flatMap { try? JSONDecoder().decode(PreferenceChoices.self, from: $0) } }
        func read() -> Data? { data }
        func write(_ data: Data) throws {
            saves += 1
            self.data = data
        }
        func setAside() { data = nil }
    }

    private let keychain = AISettingsModelTests.FakeKeychain()

    private func model(_ store: CountingStore, onDevice: AppleIntelligenceAvailability = .available) -> AISettingsModel {
        AISettingsModel(preferences: Preferences(storage: store), credentials: KeychainCredentialStore(client: keychain),
                        legacy: LegacyCredentialReader(client: keychain), onDeviceStatus: { onDevice })
    }

    private func choices(_ edit: (inout PreferenceChoices) -> Void) -> PreferenceChoices {
        var choices = PreferenceChoices()
        edit(&choices)
        return choices
    }

    private func saved(_ edit: (inout PreferenceChoices) -> Void) -> CountingStore {
        CountingStore(choices(edit))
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
        #expect(store.data == nil)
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
        @MainActor final class Device { var availability = AppleIntelligenceAvailability.deviceNotEligible }
        let device = Device()
        let screen = AISettingsModel(preferences: Preferences(storage: store), credentials: KeychainCredentialStore(client: keychain),
                                     legacy: LegacyCredentialReader(client: keychain), onDeviceStatus: { device.availability })
        #expect(!screen.settings.premiumEnabled)
        device.availability = .available
        screen.refreshOnDevice()
        #expect(screen.settings.premiumEnabled)
        #expect(store.saves == 0)
    }

    @Test func aSavedOffStaysOff() {
        let store = saved { $0.premiumEnabled = false }
        let screen = model(store)
        #expect(!screen.settings.premiumEnabled)
        #expect(screen.readiness == .switchedOff)
        #expect(store.saves == 0)
    }

    @Test func aSavedOnStaysOnWithoutTheModel() {
        let screen = model(saved { $0.premiumEnabled = true }, onDevice: .deviceNotEligible)
        #expect(screen.settings.premiumEnabled)
    }

    @Test func aSavedCloudProviderNeverGetsTheDefault() {
        for provider in [AIProvider.openAi, .deepSeek] {
            let store = saved { $0.aiProvider = provider }
            let screen = model(store)
            #expect(!screen.settings.premiumEnabled, "\(provider)")
            #expect(screen.settings.provider == provider)
            #expect(screen.readiness == .switchedOff)
            #expect(store.saves == 0)
        }
    }

    @Test func aSavedCloudProviderWithTheSwitchOnStaysAsSaved() {
        let screen = model(saved { $0.aiProvider = .openAi; $0.premiumEnabled = true })
        #expect(screen.settings.premiumEnabled && screen.settings.provider == .openAi)
        #expect(screen.readiness == .needsKey(.openAi))
    }

    @Test func settingsImportedFromFlutterKeepTheirValues() {
        let off = saved { $0.premiumEnabled = false; $0.aiProvider = .apple }
        #expect(!model(off).settings.premiumEnabled)
        let cloud = saved { $0.premiumEnabled = true; $0.aiProvider = .deepSeek; $0.deepSeekModel = "deepseek-v4-pro" }
        let screen = model(cloud)
        #expect(screen.settings == AISettings(provider: .deepSeek, openAiModel: "gpt-5.4-mini", deepSeekModel: "deepseek-v4-pro", premiumEnabled: true))
        #expect(cloud.saves == 0)
    }

    @Test func turningTheDefaultOffSavesOffAndItStaysOffAfterARelaunch() {
        let store = CountingStore()
        let screen = model(store)
        #expect(screen.settings.premiumEnabled)
        screen.setPremiumEnabled(false)
        #expect(store.saves == 1)
        #expect(store.choices == choices { $0.premiumEnabled = false })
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
        #expect(store.choices == choices { $0.premiumEnabled = true })
        #expect(model(store, onDevice: .deviceNotEligible).settings.premiumEnabled)
    }

    @Test func choosingACloudProviderKeepsTheSwitchTheReaderSawOn() {
        let store = CountingStore()
        let screen = model(store)
        screen.chooseProvider(.openAi)
        #expect(store.choices == choices { $0.premiumEnabled = true; $0.aiProvider = .openAi })
        #expect(store.saves == 1)
        #expect(screen.settings.premiumEnabled && screen.settings.provider == .openAi)
        #expect(screen.readiness == .needsKey(.openAi))
        #expect(keychain.mutations.isEmpty)
    }

    @Test func choosingAProviderWithTheSwitchSavedOffWritesOnlyTheProvider() {
        let store = saved { $0.premiumEnabled = false }
        let screen = model(store)
        screen.chooseProvider(.deepSeek)
        #expect(store.choices == choices { $0.premiumEnabled = false; $0.aiProvider = .deepSeek })
        #expect(!screen.settings.premiumEnabled)
    }

    @Test func unrelatedValuesInTheStoreSurviveTheFirstWrite() {
        let store = saved { $0.mandarinVoiceID = "voice-1"; $0.openAiModel = "custom" }
        let screen = model(store)
        screen.setPremiumEnabled(false)
        #expect(store.choices?.mandarinVoiceID == "voice-1")
        #expect(store.choices?.openAiModel == "custom")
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
