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
        case settingsUnreadable
        case settingsWriteFailed

        public var message: String {
            switch self {
            case .keySaveFailed(true): "Could not save the API key securely. Try again. The previous key is still active."
            case .keySaveFailed(false): "Could not save the API key securely. Try again."
            case .keyRemoveFailed: "Could not remove the API key. Try again."
            case .savedKeyUnreadable: "Could not read your saved API key, so the old app's key was not copied. Try again."
            case .legacyKeyUnreadable: "Could not read the key from the old app. Unlock your iPhone and try again."
            case .legacyKeyInvalid: "The old app's saved key could not be used. Enter the key again."
            case .legacyKeyMissing: "The old app no longer has a saved key."
            case .settingsUnreadable: "Your settings could not be read, so this change was not saved."
            case .settingsWriteFailed: "Could not save this change. Try again."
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

    public var settings: AISettings {
        guard !settingsUnreadable else { return stored }
        return stored.withOnDeviceDefault(premiumSaved: premiumSaved, onDeviceUsable: onDevice.enablesAIByDefault)
    }
    public private(set) var stored = ExtendedSettings().ai
    public private(set) var premiumSaved = false
    public private(set) var settingsUnreadable = false
    public private(set) var keys: [AIProvider: AIKeyState] = [:]
    public private(set) var legacyKeys: Set<AIProvider> = []
    public private(set) var onDevice: AppleIntelligenceAvailability
    public var notice: Notice?

    @ObservationIgnored private let editor: AISettingsEditor
    @ObservationIgnored private let credentials: KeychainCredentialStore
    @ObservationIgnored private let legacy: LegacyCredentialReader
    @ObservationIgnored private let checkOnDevice: @MainActor () -> AppleIntelligenceAvailability

    public init(settings: any CodableStore<ExtendedSettings>,
                credentials: KeychainCredentialStore = KeychainCredentialStore(),
                legacy: LegacyCredentialReader = LegacyCredentialReader(),
                onDeviceStatus: @escaping @MainActor () -> AppleIntelligenceAvailability) {
        editor = AISettingsEditor(store: settings)
        self.credentials = credentials
        self.legacy = legacy
        checkOnDevice = onDeviceStatus
        onDevice = onDeviceStatus()
        reload()
    }

    /// Reads the settings and which keys are saved. Call after the import from the Flutter app,
    /// and when the screen appears, since the Keychain may have refused a read while locked.
    public func reload() {
        do {
            (stored, premiumSaved) = try editor.snapshot()
            settingsUnreadable = false
        } catch {
            stored = ExtendedSettings().ai
            premiumSaved = false
            settingsUnreadable = true
        }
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

    public func setPremiumEnabled(_ enabled: Bool) { write { try $0.setPremiumEnabled(enabled) } }

    public func chooseProvider(_ provider: AIProvider) {
        if provider != .apple, !premiumSaved, settings.premiumEnabled, !write({ try $0.setPremiumEnabled(true) }) { return }
        write { try $0.chooseProvider(provider) }
    }

    public func setModel(_ name: String, for provider: AIProvider) {
        guard !AISettingsEditor.trimmedModelName(name).isEmpty else { return }
        write { try $0.setModel(name, for: provider) }
    }

    @discardableResult
    private func write(_ change: (AISettingsEditor) throws -> Void) -> Bool {
        guard !settingsUnreadable else { notice = .settingsUnreadable; return false }
        do {
            try change(editor)
            (stored, premiumSaved) = try editor.snapshot()
            return true
        } catch AISettingsEditor.Failure.unreadable {
            reload()
            notice = .settingsUnreadable
            return false
        } catch {
            notice = .settingsWriteFailed
            return false
        }
    }

    public func saveKey(_ entered: String, for provider: AIProvider) {
        guard let account = provider.credentialAccount else { return }
        let trimmed = AISettingsEditor.trimmedModelName(entered)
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
