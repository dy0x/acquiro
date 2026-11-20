import CredentialsKit
import Observation
import SettingsKit

/// More → AI API, and what the definition sheet's AI tools read: the provider, the models and
/// the AI Powered switch through `AISettingsEditor`, and whether each key is saved in the Swift
/// Keychain service. It never holds a key. A key passes through `saveKey` straight into the
/// Keychain, and reads keep only whether one is there.
@Observable @MainActor public final class AISettingsModel {
    /// A failure to show on the screen. The text never contains a key.
    public enum Notice: Equatable, Sendable {
        case keySaveFailed(hadKey: Bool)
        case keyRemoveFailed
        case legacyKeyUnreadable
        case legacyKeyMissing
        case settingsUnreadable
        case settingsWriteFailed

        public var message: String {
            switch self {
            // Flutter's text. Its second sentence is only true when there was a key.
            case .keySaveFailed(true): "Could not save the API key securely. Try again. The previous key is still active."
            case .keySaveFailed(false): "Could not save the API key securely. Try again."
            case .keyRemoveFailed: "Could not remove the API key. Try again."
            case .legacyKeyUnreadable: "Could not read the key from the old app. Unlock your iPhone and try again."
            case .legacyKeyMissing: "The old app no longer has a saved key."
            case .settingsUnreadable: "Your settings could not be read, so this change was not saved."
            case .settingsWriteFailed: "Could not save this change. Try again."
            }
        }
    }

    /// Flutter's model presets, in its order.
    public static func modelPresets(for provider: AIProvider) -> [String] {
        switch provider {
        case .apple: []
        case .openAi: ["gpt-5.4-mini", "gpt-4.1-mini"]
        case .deepSeek: ["deepseek-flash", "deepseek-v4-pro"]
        }
    }

    public private(set) var settings: AISettings
    /// The stored settings did not decode. The screen shows defaults and saves nothing.
    public private(set) var settingsUnreadable = false
    /// Per cloud provider. The on-device model has no key.
    public private(set) var keys: [AIProvider: AIKeyState] = [:]
    /// Cloud providers with an item in the old app's Keychain service. Found by an
    /// attribute-only query; the old key itself is read only when the user asks to use it.
    public private(set) var legacyKeys: Set<AIProvider> = []
    /// Nil while it is being checked.
    public private(set) var onDevice: OnDeviceModelStatus? = .notChecked
    public var notice: Notice?

    @ObservationIgnored private let editor: AISettingsEditor
    @ObservationIgnored private let credentials: KeychainCredentialStore
    @ObservationIgnored private let legacy: LegacyCredentialReader
    @ObservationIgnored private let checkOnDevice: @MainActor () async -> OnDeviceModelStatus

    /// - Parameter onDeviceStatus: asks the Apple model whether it can run. The default says it
    ///   was not checked, until the on-device adapter supplies a real check.
    public init(settings: any CodableStore<ExtendedSettings>,
                credentials: KeychainCredentialStore = KeychainCredentialStore(),
                legacy: LegacyCredentialReader = LegacyCredentialReader(),
                onDeviceStatus: @escaping @MainActor () async -> OnDeviceModelStatus = { .notChecked }) {
        editor = AISettingsEditor(store: settings)
        self.credentials = credentials
        self.legacy = legacy
        checkOnDevice = onDeviceStatus
        self.settings = ExtendedSettings().ai
        reload()
    }

    /// Reads the settings and which keys are saved. Call after the import from the Flutter app,
    /// and when the screen appears, since the Keychain may have refused a read while locked.
    public func reload() {
        do {
            settings = try editor.current()
            settingsUnreadable = false
        } catch {
            settings = ExtendedSettings().ai
            settingsUnreadable = true
        }
        reloadKeys()
    }

    public func refreshOnDevice() async {
        onDevice = nil
        onDevice = await checkOnDevice()
    }

    // MARK: What the AI tools read

    public var configuration: AIConfiguration { AIConfiguration(settings) }

    public var readiness: AIReadiness {
        AIReadiness(settings: settings, key: keyState(for: settings.provider), onDevice: onDevice ?? .notChecked)
    }

    public func keyState(for provider: AIProvider) -> AIKeyState { keys[provider] ?? .notSaved }

    /// The explicit "Use the key from the old app" action is offered only when the old app has
    /// a key and this app has none, so it can never stand in for a key the user saved here.
    public func offersLegacyKey(for provider: AIProvider) -> Bool {
        legacyKeys.contains(provider) && keyState(for: provider) == .notSaved
    }

    /// The presets, then the saved model if it is not one of them, as Flutter's menu lists them.
    public func modelChoices(for provider: AIProvider) -> [String] {
        let presets = Self.modelPresets(for: provider)
        let current = settings.model(for: provider)
        return presets.contains(current) || current.isEmpty ? presets : presets + [current]
    }

    // MARK: Settings

    public func setPremiumEnabled(_ enabled: Bool) { write { try $0.setPremiumEnabled(enabled) } }

    public func chooseProvider(_ provider: AIProvider) { write { try $0.chooseProvider(provider) } }

    /// Saves a model name, trimmed. An empty name is ignored, as Flutter ignores it.
    public func setModel(_ name: String, for provider: AIProvider) {
        guard !AISettingsEditor.trimmedModelName(name).isEmpty else { return }
        write { try $0.setModel(name, for: provider) }
    }

    private func write(_ change: (AISettingsEditor) throws -> Void) {
        guard !settingsUnreadable else { notice = .settingsUnreadable; return }
        do {
            try change(editor)
            settings = try editor.current()
        } catch AISettingsEditor.Failure.unreadable {
            reload()
            notice = .settingsUnreadable
        } catch {
            notice = .settingsWriteFailed
        }
    }

    // MARK: Keys

    /// Saves a key, trimmed as Flutter trims it, into the Swift Keychain service only. The
    /// caller clears its field whatever the outcome. An empty key saves nothing; removing is
    /// its own action.
    public func saveKey(_ entered: String, for provider: AIProvider) {
        guard let account = provider.credentialAccount else { return }
        let trimmed = AISettingsEditor.trimmedModelName(entered)
        guard !trimmed.isEmpty else { return }
        let hadKey = keyState(for: provider) == .saved
        do {
            try credentials.save(Secret(trimmed), for: account)
            notice = nil
        } catch {
            notice = .keySaveFailed(hadKey: hadKey)
        }
        reloadKeys()
    }

    /// Deletes the key from the Swift service. The old app's item is never touched.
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

    /// Copies the old app's key into the Swift service. The old item stays as it is, for
    /// going back to the Flutter app.
    public func useLegacyKey(for provider: AIProvider) {
        guard let account = provider.credentialAccount else { return }
        do {
            switch try credentials.adoptLegacyCredential(account, from: legacy) {
            case .available: notice = nil
            case .notFound: notice = .legacyKeyMissing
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
