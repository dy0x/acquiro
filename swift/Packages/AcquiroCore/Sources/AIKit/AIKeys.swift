import CredentialsKit
import SettingsKit
import Synchronization

/// Where `AIService` gets an API key. It is asked on every request, so a key saved in
/// settings is used by the next request without restarting anything.
public protocol AIKeyProviding: Sendable {
    func readKey(for provider: AIProvider) -> CredentialReadResult
}

/// Reads keys from a `CredentialStore`, normally the Swift Keychain service. Nothing here
/// adopts or reads Flutter's legacy item; copying it is the explicit action in settings.
/// The credential stores are for serial use, so reads take a lock.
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
    /// The Keychain account that holds this provider's key. The on-device model has none.
    public var credentialAccount: CredentialAccount? {
        switch self {
        case .apple: nil
        case .openAi: .openAiApiKey
        case .deepSeek: .deepSeekApiKey
        }
    }
}
