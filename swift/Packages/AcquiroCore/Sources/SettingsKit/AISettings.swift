import Foundation

/// The AI choices the panel and the AI settings screen share. The API keys are not here: they
/// live in the Keychain (`CredentialsKit`), never in preferences.
public struct AISettings: Sendable, Equatable {
    public var provider: AIProvider
    public var openAiModel: String
    public var deepSeekModel: String
    /// "AI Powered features". A preference, never proof of purchase.
    public var premiumEnabled: Bool

    public init(provider: AIProvider, openAiModel: String, deepSeekModel: String, premiumEnabled: Bool) {
        self.provider = provider
        self.openAiModel = openAiModel
        self.deepSeekModel = deepSeekModel
        self.premiumEnabled = premiumEnabled
    }

    /// The model for a provider. The on-device model has none.
    public func model(for provider: AIProvider) -> String {
        switch provider {
        case .apple: ""
        case .openAi: openAiModel
        case .deepSeek: deepSeekModel
        }
    }
}

extension ExtendedSettings {
    public var ai: AISettings {
        AISettings(provider: aiProvider, openAiModel: openAiModel, deepSeekModel: deepSeekModel, premiumEnabled: premiumEnabled)
    }
}

/// Reads and writes the AI provider, the two model names and the "AI Powered features" flag,
/// and nothing else in the extended settings. Every write starts from what the store holds now
/// and changes one key, so the migration's other stored values survive untouched, including
/// ones this app cannot read. A store that cannot be read is never written.
@MainActor public struct AISettingsEditor {
    public enum Failure: Error, Equatable {
        /// The store holds data that does not decode. It was not written.
        case unreadable
        /// The model name is empty. Flutter lets this through and fails at request time.
        case emptyModel
        /// The on-device model has no model name to set.
        case noModelForProvider
        case writeFailed
    }

    public static let providerKey = "aiProvider"
    public static let premiumKey = "premiumEnabled"
    public static func modelKey(for provider: AIProvider) -> String? {
        switch provider {
        case .apple: nil
        case .openAi: "openAiModel"
        case .deepSeek: "deepSeekModel"
        }
    }

    /// A model name as the request will use it: trimmed the way Dart's `String.trim` trims,
    /// which also removes U+FEFF and U+0085. A name that is only those would otherwise pass
    /// as non-empty here and fail when a request is made. `AIKit` trims with the same rule;
    /// a test compares the two.
    public nonisolated static func trimmedModelName(_ name: String) -> String {
        func isWhitespace(_ unit: UInt16) -> Bool {
            switch unit {
            case 0x09...0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF: true
            default: false
            }
        }
        let units = Array(name.utf16)
        var start = 0, end = units.count
        while start < end, isWhitespace(units[start]) { start += 1 }
        while end > start, isWhitespace(units[end - 1]) { end -= 1 }
        return String(decoding: units[start..<end], as: UTF16.self)
    }

    private let store: any CodableStore<ExtendedSettings>

    public init(store: any CodableStore<ExtendedSettings>) { self.store = store }

    /// What is stored now, with Flutter's defaults for anything missing.
    public func current() throws(Failure) -> AISettings { try stored().ai }

    public func chooseProvider(_ provider: AIProvider) throws(Failure) {
        try write(Self.providerKey, .string(provider.rawValue))
    }

    /// Saves the model name for a cloud provider, trimmed. Any name is accepted: the list of
    /// models changes faster than the app does.
    public func setModel(_ model: String, for provider: AIProvider) throws(Failure) {
        guard let key = Self.modelKey(for: provider) else { throw .noModelForProvider }
        let name = Self.trimmedModelName(model)
        guard !name.isEmpty else { throw .emptyModel }
        try write(key, .string(name))
    }

    public func setPremiumEnabled(_ enabled: Bool) throws(Failure) {
        try write(Self.premiumKey, .bool(enabled))
    }

    /// Writes one key. Setting what is already stored writes nothing; an explicit choice that
    /// matches the default is stored when no value is, as Flutter stores it.
    private func write(_ key: String, _ value: StoredValue) throws(Failure) {
        let settings = try stored()
        guard settings.source[key] != value else { return }
        do { try store.save(settings.updating([key: value])) } catch { throw .writeFailed }
    }

    private func stored() throws(Failure) -> ExtendedSettings {
        do { return try store.load() ?? ExtendedSettings() } catch { throw .unreadable }
    }
}
