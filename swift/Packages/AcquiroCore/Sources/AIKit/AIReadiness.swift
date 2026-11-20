import CredentialsKit
import SettingsKit

/// Whether the Apple on-device model can answer. The adapter that asks `FoundationModels`
/// arrives separately; until it does, the app passes `notChecked`.
public enum OnDeviceModelStatus: Sendable, Equatable {
    case available
    /// Flutter's availability text, such as "Enable Apple Intelligence in your device settings."
    case unavailable(reason: String)
    case notChecked
}

/// Whether a provider's key is in the Swift Keychain service. Never holds the key.
public enum AIKeyState: Sendable, Equatable {
    case notSaved
    case saved
    /// The Keychain refused the read, for example while the phone is locked. Not "no key".
    case unreadable

    public init(_ availability: CredentialAvailability) {
        switch availability {
        case .available: self = .saved
        case .notFound: self = .notSaved
        case .unavailable: self = .unreadable
        }
    }
}

/// What the AI tools in the definition sheet can do with the current settings, and the hint
/// to show when they cannot. The checks run in Flutter's order: the AI Powered switch, then the
/// key, then the model.
public enum AIReadiness: Sendable, Equatable {
    case ready(AIConfiguration)
    /// "AI Powered features" is off.
    case switchedOff
    case needsKey(AIProvider)
    case keyUnreadable
    case needsModel(AIProvider)
    /// The on-device model reported why it cannot run.
    case unavailable(reason: String)

    /// Flutter's note at the foot of the Meaning section while the AI Powered switch is off.
    public static let meaningSectionHint =
        "Explanations, example sentences and translations are available after you add an AI provider in More → AI API."

    /// - Parameter key: the selected provider's key. Ignored for the on-device model.
    public init(settings: AISettings, key: AIKeyState, onDevice: OnDeviceModelStatus) {
        guard settings.premiumEnabled else { self = .switchedOff; return }
        let provider = settings.provider
        guard provider.credentialAccount != nil else {
            // An unchecked model is let through: the request reports its own failure, as in Flutter.
            if case .unavailable(let reason) = onDevice { self = .unavailable(reason: reason) } else { self = .ready(AIConfiguration(settings)) }
            return
        }
        switch key {
        case .notSaved: self = .needsKey(provider)
        case .unreadable: self = .keyUnreadable
        case .saved:
            self = AISettingsEditor.trimmedModelName(settings.model(for: provider)).isEmpty
                ? .needsModel(provider)
                : .ready(AIConfiguration(settings))
        }
    }

    /// Flutter's text for each state; nil when ready.
    public var hint: String? {
        switch self {
        case .ready: nil
        case .switchedOff: "Enable AI Powered features in More → AI API to use this tool."
        case .needsKey(let provider): AIError.missingKey(provider).userMessage
        case .keyUnreadable: AIError.keyUnreadable.userMessage
        case .needsModel: AIError.missingModel.userMessage
        case .unavailable(let reason): reason
        }
    }
}
