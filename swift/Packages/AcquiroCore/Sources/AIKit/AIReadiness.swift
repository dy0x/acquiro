import CredentialsKit
import SettingsKit

public enum AIKeyState: Sendable, Equatable {
    case notSaved
    case saved
    case unreadable

    public init(_ availability: CredentialAvailability) {
        switch availability {
        case .available: self = .saved
        case .notFound: self = .notSaved
        case .unavailable: self = .unreadable
        }
    }
}

public enum AIReadiness: Sendable, Equatable {
    case ready(AIConfiguration)
    case switchedOff
    case needsKey(AIProvider)
    case keyUnreadable
    case needsModel(AIProvider)
    case unavailable(AppleIntelligenceAvailability)

    public static let meaningSectionHint =
        "Explanations, example sentences and translations are available after you add an AI provider in More → AI API."

    public init(settings: AISettings, key: AIKeyState, onDevice: AppleIntelligenceAvailability) {
        guard settings.premiumEnabled else { self = .switchedOff; return }
        let provider = settings.provider
        guard provider.credentialAccount != nil else {
            self = onDevice.isAvailable ? .ready(AIConfiguration(settings)) : .unavailable(onDevice)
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

    public var hint: String? {
        switch self {
        case .ready: nil
        case .switchedOff: "Enable AI Powered features in More → AI API to use this tool."
        case .needsKey(let provider): AIError.missingKey(provider).userMessage
        case .keyUnreadable: AIError.keyUnreadable.userMessage
        case .needsModel: AIError.missingModel.userMessage
        case .unavailable(let availability): availability.displayText
        }
    }
}
