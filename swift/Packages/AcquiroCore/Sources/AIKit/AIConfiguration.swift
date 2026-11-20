import SettingsKit

/// Which provider answers and with which model. The key is not here: it is read from the
/// Keychain when a request is made. Flutter's `AiConfiguration` held the key and gave it to
/// the cache key; this does not.
public struct AIConfiguration: Sendable, Equatable {
    public var provider: AIProvider
    /// Empty for the on-device model. A cloud model name is a setting, never fixed here.
    public var model: String

    public init(provider: AIProvider, model: String = "") {
        self.provider = provider
        self.model = model
    }

    public init(_ settings: AISettings) {
        self.init(provider: settings.provider, model: settings.model(for: settings.provider))
    }
}
