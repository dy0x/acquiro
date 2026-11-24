import CredentialsKit
import SettingsKit
import Synchronization

public protocol AIKeyProviding: Sendable {
    func readKey(for provider: AIProvider) -> CredentialReadResult
}

public final class CredentialStoreKeys: AIKeyProviding {
    private let store: Mutex<any CredentialStore>

    public init(_ store: sending any CredentialStore = KeychainCredentialStore()) {
        self.store = Mutex(store)
    }

    public func readKey(for provider: AIProvider) -> CredentialReadResult {
        guard let account = provider.credentialAccount else { return .notFound }
        return store.withLock { $0.read(account) }
    }
}

extension AIProvider {
    public var credentialAccount: CredentialAccount? {
        switch self {
        case .apple: nil
        case .openAi: .openAiApiKey
        case .deepSeek: .deepSeekApiKey
        }
    }
}
