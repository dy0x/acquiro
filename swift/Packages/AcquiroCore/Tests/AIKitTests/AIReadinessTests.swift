import Testing
@testable import AIKit
import SettingsKit

/// What the AI tools may do for every provider, switch, key and model. The panel decides from
/// this alone, so a wrong case either sends a request that cannot work or hides one that can.
@Suite struct AIReadinessTests {
    private static let keyStates: [AIKeyState] = [.notSaved, .saved, .unreadable]
    private static let onDeviceStates: [OnDeviceModelStatus] = [.available, .notChecked, .unavailable(reason: "Enable Apple Intelligence in your device settings.")]
    private static let models = ["", " \u{FEFF}", "custom-model"]

    private func settings(_ provider: AIProvider, model: String = "custom-model", premium: Bool = true) -> AISettings {
        AISettings(provider: provider, openAiModel: model, deepSeekModel: model, premiumEnabled: premium)
    }

    @Test func theSwitchOffBlocksEveryProviderWhateverElseIsSet() {
        for provider in AIProvider.allCases {
            for key in Self.keyStates {
                for onDevice in Self.onDeviceStates {
                    for model in Self.models {
                        let readiness = AIReadiness(settings: settings(provider, model: model, premium: false), key: key, onDevice: onDevice)
                        #expect(readiness == .switchedOff)
                        #expect(readiness.hint == "Enable AI Powered features in More → AI API to use this tool.")
                    }
                }
            }
        }
    }

    @Test func theOnDeviceModelNeedsNoKeyAndNoModel() {
        for key in Self.keyStates {
            for model in Self.models {
                let ready = AIReadiness(settings: settings(.apple, model: model), key: key, onDevice: .available)
                #expect(ready == .ready(AIConfiguration(provider: .apple)))
                #expect(ready.hint == nil)
                // Not checked yet: the request reports any failure itself, as Flutter's does.
                #expect(AIReadiness(settings: settings(.apple, model: model), key: key, onDevice: .notChecked) == .ready(AIConfiguration(provider: .apple)))
            }
        }
    }

    @Test func anUnavailableOnDeviceModelShowsItsReason() {
        let reason = "This device does not support Apple on-device AI."
        let readiness = AIReadiness(settings: settings(.apple), key: .saved, onDevice: .unavailable(reason: reason))
        #expect(readiness == .unavailable(reason: reason))
        #expect(readiness.hint == reason)
    }

    @Test func aCloudProviderNeedsAKeyBeforeAModel() {
        for provider in [AIProvider.openAi, .deepSeek] {
            for model in Self.models {
                let readiness = AIReadiness(settings: settings(provider, model: model), key: .notSaved, onDevice: .available)
                #expect(readiness == .needsKey(provider))
                #expect(readiness.hint == "Add your \(provider.label) API key in More → AI API.")
            }
        }
    }

    @Test func anUnreadableKeyIsNotAMissingKey() {
        for provider in [AIProvider.openAi, .deepSeek] {
            let readiness = AIReadiness(settings: settings(provider), key: .unreadable, onDevice: .available)
            #expect(readiness == .keyUnreadable)
            #expect(readiness.hint?.hasPrefix("Could not read your saved API key.") == true)
        }
    }

    @Test func aCloudProviderWithAKeyNeedsAModelTrimmedTheDartWay() {
        for provider in [AIProvider.openAi, .deepSeek] {
            for blank in ["", "  ", " \u{FEFF}\u{85}"] {
                let readiness = AIReadiness(settings: settings(provider, model: blank), key: .saved, onDevice: .available)
                #expect(readiness == .needsModel(provider))
                #expect(readiness.hint == "Choose a model in More → AI API.")
            }
            let ready = AIReadiness(settings: settings(provider), key: .saved, onDevice: .unavailable(reason: "Not used"))
            #expect(ready == .ready(AIConfiguration(provider: provider, model: "custom-model")))
        }
    }

    @Test func eachProviderUsesItsOwnModel() {
        let both = AISettings(provider: .deepSeek, openAiModel: "", deepSeekModel: "deepseek-flash", premiumEnabled: true)
        #expect(AIReadiness(settings: both, key: .saved, onDevice: .available) == .ready(AIConfiguration(provider: .deepSeek, model: "deepseek-flash")))
        var openAi = both
        openAi.provider = .openAi
        #expect(AIReadiness(settings: openAi, key: .saved, onDevice: .available) == .needsModel(.openAi))
    }
}
