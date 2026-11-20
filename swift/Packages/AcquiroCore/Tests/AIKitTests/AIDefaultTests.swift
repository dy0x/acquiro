import CredentialsKit
import Foundation
import Testing
@testable import AIKit
import SettingsKit

/// "AI Powered features" is on by default with the on-device model, when that model can be
/// used and the reader never chose. The default is worked out when the settings are read and
/// never saved: only what the reader changes is written, and an unreadable store is never
/// written. No key, no Keychain write and no network request is involved.
@MainActor @Suite struct AIDefaultTests {
    /// A store that counts saves, and can refuse to be read.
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

    // MARK: When it is on

    @Test func aFreshInstallWithAUsableOnDeviceModelHasAIOnWithAppleAndWritesNothing() {
        let store = CountingStore()
        let screen = model(store)
        #expect(screen.settings.premiumEnabled)
        #expect(screen.settings.provider == .apple)
        #expect(screen.readiness == .ready(AIConfiguration(provider: .apple, model: "")))
        // Launching, reading and reloading save nothing, and the Keychain is not touched.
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

    /// Apple Intelligence off in Settings: AI is on so the section shows the hint that guides the
    /// reader, and nothing runs.
    @Test func withAppleIntelligenceTurnedOffTheSectionShowsTheHint() {
        let screen = model(CountingStore(), onDevice: .appleIntelligenceNotEnabled)
        #expect(screen.readiness == .unavailable(.appleIntelligenceNotEnabled))
        #expect(screen.readiness.hint == "Enable Apple Intelligence in your device settings.")
    }

    @Test func aDeviceThatCannotRunTheModelKeepsAIOff() {
        let screen = model(CountingStore(), onDevice: .deviceNotEligible)
        #expect(screen.readiness == .switchedOff)
    }

    /// The default follows the model: turning Apple Intelligence on while the app runs turns
    /// the default on at the next check, and still nothing is saved.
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

    // MARK: A saved choice always wins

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

    /// A value of the wrong type is still something the store holds: the default does not
    /// replace it.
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

    /// A saved cloud provider with the switch saved on is as the reader left it.
    @Test func aSavedCloudProviderWithTheSwitchOnStaysAsSaved() {
        let screen = model(saved(["aiProvider": .string("openAi"), "premiumEnabled": .bool(true)]))
        #expect(screen.settings.premiumEnabled && screen.settings.provider == .openAi)
        #expect(screen.readiness == .needsKey(.openAi))
    }

    /// Values the old app saved are kept, each as it was: a switch it saved off is off.
    @Test func settingsImportedFromFlutterKeepTheirValues() {
        let off = saved(["premiumEnabled": .bool(false), "aiProvider": .string("apple")])
        #expect(!model(off).settings.premiumEnabled)
        let cloud = saved(["premiumEnabled": .bool(true), "aiProvider": .string("deepSeek"), "deepSeekModel": .string("deepseek-v4-pro")])
        let screen = model(cloud)
        #expect(screen.settings == AISettings(provider: .deepSeek, openAiModel: "gpt-5.4-mini", deepSeekModel: "deepseek-v4-pro", premiumEnabled: true))
        #expect(cloud.saves == 0)
    }

    // MARK: Nothing is written without the reader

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
        // Now it is the reader's, whatever the model's state: it stays on without the model.
        #expect(model(store, onDevice: .deviceNotEligible).settings.premiumEnabled)
    }

    /// The switch the reader sees on must not turn itself off by choosing a cloud provider.
    @Test func choosingACloudProviderKeepsTheSwitchTheReaderSawOn() {
        let store = CountingStore()
        let screen = model(store)
        screen.chooseProvider(.openAi)
        #expect(store.value?.source == ["premiumEnabled": .bool(true), "aiProvider": .string("openAi")])
        #expect(screen.settings.premiumEnabled && screen.settings.provider == .openAi)
        // No key was saved or read for it: choosing a provider never sends anything.
        #expect(screen.readiness == .needsKey(.openAi))
        #expect(keychain.mutations.isEmpty)
    }

    /// With the switch saved off, choosing a provider writes the provider alone.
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

    // MARK: Nothing is asked of a provider

    /// On by default, asking for an answer needs the reader opening a tool; and no cloud
    /// provider is ever the default, so there is no request without a key the reader saved.
    @Test func theDefaultNeverSelectsACloudProviderOrSavesAKey() {
        let store = CountingStore()
        let screen = model(store)
        #expect(screen.settings.provider == .apple)
        #expect(screen.keyState(for: .openAi) == .notSaved && screen.keyState(for: .deepSeek) == .notSaved)
        #expect(keychain.mutations.isEmpty)
    }
}
