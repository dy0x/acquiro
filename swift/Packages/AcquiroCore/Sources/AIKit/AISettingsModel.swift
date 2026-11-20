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
        /// This app's own item could not be read, so the old key was not copied over it.
        case savedKeyUnreadable
        case legacyKeyUnreadable
        /// The old app's item is there but is not text.
        case legacyKeyInvalid
        case legacyKeyMissing
        case settingsUnreadable
        case settingsWriteFailed

        public var message: String {
            switch self {
            // Flutter's text. Its second sentence is only true when there was a key.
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

    /// Flutter's model presets, in its order.
    public static func modelPresets(for provider: AIProvider) -> [String] {
        switch provider {
        case .apple: []
        case .openAi: ["gpt-5.4-mini", "gpt-4.1-mini"]
        case .deepSeek: ["deepseek-flash", "deepseek-v4-pro"]
        }
    }

    /// The settings the app acts on: what is stored, with AI Powered features on when the reader
    /// never chose a value, Apple's model is the provider and it can run. See
    /// `AISettings.withOnDeviceDefault`. Only what the reader changes is ever written.
    public var settings: AISettings {
        guard !settingsUnreadable else { return stored }
        return stored.withOnDeviceDefault(premiumSaved: premiumSaved, onDeviceUsable: onDevice.enablesAIByDefault)
    }
    /// The stored settings, as they are. For an unreadable store, the defaults.
    public private(set) var stored = ExtendedSettings().ai
    /// The store holds a value for the AI Powered switch, so the default does not apply.
    public private(set) var premiumSaved = false
    /// The stored settings did not decode. The screen shows defaults and saves nothing.
    public private(set) var settingsUnreadable = false
    /// Per cloud provider. The on-device model has no key.
    public private(set) var keys: [AIProvider: AIKeyState] = [:]
    /// Cloud providers with an item in the old app's Keychain service. Found by an
    /// attribute-only query; the old key itself is read only when the user asks to use it.
    public private(set) var legacyKeys: Set<AIProvider> = []
    /// Read again with `refreshOnDevice`: Apple Intelligence can be turned on, or its model can
    /// finish downloading, while the app runs.
    public private(set) var onDevice: AppleIntelligenceAvailability
    public var notice: Notice?

    @ObservationIgnored private let editor: AISettingsEditor
    @ObservationIgnored private let credentials: KeychainCredentialStore
    @ObservationIgnored private let legacy: LegacyCredentialReader
    @ObservationIgnored private let checkOnDevice: @MainActor () -> AppleIntelligenceAvailability

    /// - Parameter onDeviceStatus: asks the Apple model whether it can run; in the app,
    ///   `AppleOnDeviceGenerator.availability`.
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

    // MARK: What the AI tools read

    public var configuration: AIConfiguration { AIConfiguration(settings) }

    public var readiness: AIReadiness {
        AIReadiness(settings: settings, key: keyState(for: settings.provider), onDevice: onDevice)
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

    /// Choosing a cloud provider while the switch shows on only by default saves it on first:
    /// the default belongs to the on-device model, so the switch the reader sees would
    /// otherwise turn itself off.
    public func chooseProvider(_ provider: AIProvider) {
        if provider != .apple, !premiumSaved, settings.premiumEnabled, !write({ try $0.setPremiumEnabled(true) }) { return }
        write { try $0.chooseProvider(provider) }
    }

    /// Saves a model name, trimmed. An empty name is ignored, as Flutter ignores it.
    public func setModel(_ name: String, for provider: AIProvider) {
        guard !AISettingsEditor.trimmedModelName(name).isEmpty else { return }
        write { try $0.setModel(name, for: provider) }
    }

    /// Returns whether the change was saved.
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

    // MARK: Keys

    /// Saves a key, trimmed as Flutter trims it, into the Swift Keychain service only. The
    /// caller clears its field whatever the outcome. An empty key saves nothing; removing is
    /// its own action.
    public func saveKey(_ entered: String, for provider: AIProvider) {
        guard let account = provider.credentialAccount else { return }
        let trimmed = AISettingsEditor.trimmedModelName(entered)
        guard !trimmed.isEmpty else { return }
        // An unreadable key is still there, and a failed save leaves it.
        let hadKey = keyState(for: provider) != .notSaved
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
        // Checked here so a refused read of this app's item is not reported as a failed save.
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
