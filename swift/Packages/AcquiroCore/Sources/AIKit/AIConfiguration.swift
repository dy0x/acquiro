import SettingsKit

public struct AIConfiguration: Sendable, Equatable {
    public var provider: AIProvider
    public var model: String

    public init(provider: AIProvider, model: String = "") {
        self.provider = provider
        self.model = model
    }

    public init(_ settings: AISettings) {
        self.init(provider: settings.provider, model: settings.model(for: settings.provider))
    }
}
