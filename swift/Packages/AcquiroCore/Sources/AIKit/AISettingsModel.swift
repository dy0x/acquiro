import CredentialsKit
import Observation
import SettingsKit

@Observable @MainActor public final class AISettingsModel {
    public enum Notice: Equatable, Sendable {
        case keySaveFailed(hadKey: Bool)
        case keyRemoveFailed
        case savedKeyUnreadable
        case legacyKeyUnreadable
        case legacyKeyInvalid
        case legacyKeyMissing

        public var message: String {
            switch self {
            case .keySaveFailed(true): "Could not save the API key securely. Try again. The previous key is still active."
            case .keySaveFailed(false): "Could not save the API key securely. Try again."
            case .keyRemoveFailed: "Could not remove the API key. Try again."
            case .savedKeyUnreadable: "Could not read your saved API key, so the old app's key was not copied. Try again."
            case .legacyKeyUnreadable: "Could not read the key from the old app. Unlock your iPhone and try again."
            case .legacyKeyInvalid: "The old app's saved key could not be used. Enter the key again."
            case .legacyKeyMissing: "The old app no longer has a saved key."
            }
        }
    }

    public static func modelPresets(for provider: AIProvider) -> [String] {
        switch provider {
        case .apple: []
        case .openAi: ["gpt-5.4-mini", "gpt-4.1-mini"]
        case .deepSeek: ["deepseek-flash", "deepseek-v4-pro"]
        }
    }

    /// What the app acts on, read from the preferences each time.
    public var settings: AISettings {
        stored.withOnDeviceDefault(premiumSaved: premiumSaved, onDeviceUsable: onDevice.enablesAIByDefault)
    }
    public var stored: AISettings { AISettings(preferences.choices) }
    public var premiumSaved: Bool { preferences.choices.premiumEnabled != nil }
    public private(set) var keys: [AIProvider: AIKeyState] = [:]
    public private(set) var legacyKeys: Set<AIProvider> = []
    public private(set) var onDevice: AppleIntelligenceAvailability
    public var notice: Notice?

    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let credentials: KeychainCredentialStore
    @ObservationIgnored private let legacy: LegacyCredentialReader
    @ObservationIgnored private let checkOnDevice: @MainActor () -> AppleIntelligenceAvailability

    public init(preferences: Preferences,
                credentials: KeychainCredentialStore = KeychainCredentialStore(),
                legacy: LegacyCredentialReader = LegacyCredentialReader(),
                onDeviceStatus: @escaping @MainActor () -> AppleIntelligenceAvailability) {
        self.preferences = preferences
        self.credentials = credentials
        self.legacy = legacy
        checkOnDevice = onDeviceStatus
        onDevice = onDeviceStatus()
        reload()
    }

    /// Reads which keys are saved. Call when the screen appears, since the Keychain may have
    /// refused a read while locked.
    public func reload() {
        reloadKeys()
    }

    public func refreshOnDevice() { onDevice = checkOnDevice() }

    public var configuration: AIConfiguration { AIConfiguration(settings) }

    public var readiness: AIReadiness {
        AIReadiness(settings: settings, key: keyState(for: settings.provider), onDevice: onDevice)
    }

    public func keyState(for provider: AIProvider) -> AIKeyState { keys[provider] ?? .notSaved }

    public func offersLegacyKey(for provider: AIProvider) -> Bool {
        legacyKeys.contains(provider) && keyState(for: provider) == .notSaved
    }

    public func modelChoices(for provider: AIProvider) -> [String] {
        let presets = Self.modelPresets(for: provider)
        let current = settings.model(for: provider)
        return presets.contains(current) || current.isEmpty ? presets : presets + [current]
    }

    /// A failed save is reported through `Preferences.saveFailure`.
    public func setPremiumEnabled(_ enabled: Bool) { try? preferences.update { $0.premiumEnabled = enabled } }

    /// Choosing a cloud provider while AI is on only by the on-device default saves the switch as
    /// on, so the reader's AI stays on with the provider they picked.
    public func chooseProvider(_ provider: AIProvider) {
        let pinPremium = provider != .apple && !premiumSaved && settings.premiumEnabled
        try? preferences.update {
            if pinPremium { $0.premiumEnabled = true }
            $0.aiProvider = provider
        }
    }

    public func setModel(_ name: String, for provider: AIProvider) {
        let trimmed = AISettings.trimmedModelName(name)
        guard !trimmed.isEmpty else { return }
        try? preferences.update { $0.setModel(trimmed, for: provider) }
    }

    public func saveKey(_ entered: String, for provider: AIProvider) {
        guard let account = provider.credentialAccount else { return }
        let trimmed = AISettings.trimmedModelName(entered)
        guard !trimmed.isEmpty else { return }
        let hadKey = keyState(for: provider) != .notSaved
        do {
            try credentials.save(Secret(trimmed), for: account)
            notice = nil
        } catch {
            notice = .keySaveFailed(hadKey: hadKey)
        }
        reloadKeys()
    }

    public func removeKey(for provider: AIProvider) {
        guard let account = provider.credentialAccount else { return }
        do {
            try credentials.delete(account)
            notice = nil
        } catch {
            notice = .keyRemoveFailed
        }
        reloadKeys()
    }

    public func useLegacyKey(for provider: AIProvider) {
        guard let account = provider.credentialAccount else { return }
        if case .failure = credentials.read(account) {
            notice = .savedKeyUnreadable
            reloadKeys()
            return
        }
        do {
            switch try credentials.adoptLegacyCredential(account, from: legacy) {
            case .available: notice = nil
            case .notFound: notice = .legacyKeyMissing
            case .unavailable(.invalidData): notice = .legacyKeyInvalid
            case .unavailable: notice = .legacyKeyUnreadable
            }
        } catch {
            notice = .keySaveFailed(hadKey: false)
        }
        reloadKeys()
    }

    private func reloadKeys() {
        let diagnostics = legacy.diagnostics()
        var keys: [AIProvider: AIKeyState] = [:]
        var legacyKeys: Set<AIProvider> = []
        for provider in AIProvider.allCases {
            guard let account = provider.credentialAccount else { continue }
            keys[provider] = AIKeyState(credentials.read(account).availability)
            if diagnostics[account]?.present == true { legacyKeys.insert(provider) }
        }
        self.keys = keys
        self.legacyKeys = legacyKeys
    }
}
