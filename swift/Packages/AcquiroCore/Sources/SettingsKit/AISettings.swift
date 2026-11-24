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

extension AISettings {
    /// What the app acts on: these settings, except that "AI Powered features" counts as on when
    /// the reader has never chosen a value for it, the provider is the on-device model, and that
    /// model can be used. A computed default, never stored: nothing is written until the reader
    /// changes the switch. A saved value always wins, and no cloud provider is ever switched
    /// on this way, so nothing can be sent to a service without a key the reader saved.
    ///
    /// - Parameter premiumSaved: the store holds a value for the switch, on or off.
    /// - Parameter onDeviceUsable: Apple's model can run, or will once it finishes preparing.
    public func withOnDeviceDefault(premiumSaved: Bool, onDeviceUsable: Bool) -> AISettings {
        guard !premiumSaved, !premiumEnabled, provider == .apple, onDeviceUsable else { return self }
        var effective = self
        effective.premiumEnabled = true
        return effective
    }
}

extension AISettings {
    public static let defaultOpenAiModel = "gpt-5.4-mini"
    public static let defaultDeepSeekModel = "deepseek-flash"

    /// The AI choices, or their defaults where never chosen.
    public init(_ choices: PreferenceChoices) {
        self.init(provider: choices.aiProvider ?? .apple,
                  openAiModel: choices.openAiModel ?? Self.defaultOpenAiModel,
                  deepSeekModel: choices.deepSeekModel ?? Self.defaultDeepSeekModel,
                  premiumEnabled: choices.premiumEnabled ?? false)
    }

    /// A model name as the request will use it: trimmed of Unicode White_Space plus U+FEFF,
    /// the same rule `AIKit` trims with.
    public static func trimmedModelName(_ name: String) -> String {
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
}

extension PreferenceChoices {
    /// Sets the model name for a cloud provider. The on-device model has none, so this does
    /// nothing for it.
    public mutating func setModel(_ name: String, for provider: AIProvider) {
        switch provider {
        case .apple: break
        case .openAi: openAiModel = name
        case .deepSeek: deepSeekModel = name
        }
    }
}
