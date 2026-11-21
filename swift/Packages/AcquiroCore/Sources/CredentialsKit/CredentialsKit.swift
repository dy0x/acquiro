import Foundation
import Security

public enum CredentialAccount: String, CaseIterable, Sendable {
    case openAiApiKey, deepSeekApiKey
}

/// Deliberate access is required. Ordinary descriptions and reflection redact bytes.
/// This is not secure memory: callers must also avoid logging extracted values.
public struct Secret: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    private let bytes: Data
    public init(_ value: String) { bytes = Data(value.utf8) }
    public func withUTF8Bytes<T>(_ body: (Data) throws -> T) rethrows -> T { try body(bytes) }
    public var description: String { "<Secret: redacted>" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: [:]) }
}

public enum CredentialFailure: Error, Equatable, Sendable {
    case interactionNotAllowed(OSStatus)
    case entitlementOrAccessError(OSStatus)
    case invalidData
    case other(OSStatus)
}

public enum CredentialReadResult: Sendable {
    case found(Secret)
    case notFound
    case failure(CredentialFailure)

    public var availability: CredentialAvailability {
        switch self {
        case .found: .available
        case .notFound: .notFound
        case .failure(let failure): .unavailable(failure)
        }
    }
}

/// Safe to record separately from a migration archive; never contains a secret.
public enum CredentialAvailability: Equatable, Sendable {
    case available, notFound, unavailable(CredentialFailure)
}

public protocol KeychainClient {
    func copyMatching(_ query: [CFString: Any]) -> (OSStatus, Any?)
    func add(_ attributes: [CFString: Any]) -> OSStatus
    func update(_ query: [CFString: Any], attributes: [CFString: Any]) -> OSStatus
    func delete(_ query: [CFString: Any]) -> OSStatus
}

public struct SystemKeychainClient: KeychainClient {
    public init() {}
    public func copyMatching(_ query: [CFString: Any]) -> (OSStatus, Any?) {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return (status, result)
    }
    public func add(_ attributes: [CFString: Any]) -> OSStatus { SecItemAdd(attributes as CFDictionary, nil) }
    public func update(_ query: [CFString: Any], attributes: [CFString: Any]) -> OSStatus {
        SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    }
    public func delete(_ query: [CFString: Any]) -> OSStatus { SecItemDelete(query as CFDictionary) }
}

private func identity(service: String, account: CredentialAccount) -> [CFString: Any] {
    [kSecClass: kSecClassGenericPassword, kSecAttrService: service,
     kSecAttrAccount: account.rawValue, kSecAttrAccessible: kSecAttrAccessibleWhenUnlocked,
     kSecAttrSynchronizable: false]
}

private func failure(_ status: OSStatus) -> CredentialFailure {
    switch status {
    case errSecInteractionNotAllowed, errSecAuthFailed, errSecInteractionRequired:
        .interactionNotAllowed(status)
    case errSecMissingEntitlement, errSecNoAccessForItem:
        .entitlementOrAccessError(status)
    default: .other(status)
    }
}

private func read(client: any KeychainClient, service: String, account: CredentialAccount) -> CredentialReadResult {
    var query = identity(service: service, account: account)
    query[kSecMatchLimit] = kSecMatchLimitOne
    query[kSecReturnData] = true
    let (status, result) = client.copyMatching(query)
    if status == errSecItemNotFound { return .notFound }
    guard status == errSecSuccess else { return .failure(failure(status)) }
    guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
        return .failure(.invalidData)
    }
    return .found(Secret(value))
}

public struct CredentialDiagnostic: Equatable, Sendable {
    public let present: Bool
    public let status: OSStatus
}

/// Read-only access to Flutter items. Service injection is for isolated host tests.
public struct LegacyCredentialReader {
    public static let service = "flutter_secure_storage_service"
    private let client: any KeychainClient
    private let service: String
    public init(client: any KeychainClient = SystemKeychainClient(), service: String = Self.service) {
        self.client = client
        self.service = service
    }
    public func read(_ account: CredentialAccount) -> CredentialReadResult {
        CredentialsKit.read(client: client, service: service, account: account)
    }
    public func availability(_ account: CredentialAccount) -> CredentialAvailability { read(account).availability }
    /// Attribute-only query, retaining the contract's account/accessibility filters.
    public func diagnostics() -> [CredentialAccount: CredentialDiagnostic] {
        Dictionary(uniqueKeysWithValues: CredentialAccount.allCases.map { account in
            var query = identity(service: service, account: account)
            query[kSecMatchLimit] = kSecMatchLimitOne
            query[kSecReturnAttributes] = true
            let (status, _) = client.copyMatching(query)
            return (account, CredentialDiagnostic(present: status == errSecSuccess, status: status))
        })
    }
    /// Owner rehearsal only. A false result is not a substitute for checking availability.
    public func matches(_ account: CredentialAccount, expected: Secret) -> Bool {
        guard case .found(let actual) = read(account) else { return false }
        return actual.withUTF8Bytes { bytes in expected.withUTF8Bytes { bytes == $0 } }
    }
}

public protocol CredentialStore {
    func read(_ account: CredentialAccount) -> CredentialReadResult
    func save(_ secret: Secret, for account: CredentialAccount) throws
    func delete(_ account: CredentialAccount) throws
}

public final class KeychainCredentialStore: CredentialStore {
    public static let service = "acquiro.swift.credentials"
    private let client: any KeychainClient
    private let service: String
    public init(client: any KeychainClient = SystemKeychainClient(), service: String = KeychainCredentialStore.service) {
        self.client = client
        self.service = service
    }
    public func read(_ account: CredentialAccount) -> CredentialReadResult {
        CredentialsKit.read(client: client, service: service, account: account)
    }
    public func save(_ secret: Secret, for account: CredentialAccount) throws {
        let query = identity(service: service, account: account)
        let attributes: [CFString: Any] = secret.withUTF8Bytes { [kSecValueData: $0] }
        var item = query
        item[kSecValueData] = attributes[kSecValueData]
        let status = client.add(item)
        let finalStatus = status == errSecDuplicateItem ? client.update(query, attributes: attributes) : status
        guard finalStatus == errSecSuccess else { throw failure(finalStatus) }
    }
    public func delete(_ account: CredentialAccount) throws {
        let status = client.delete(identity(service: service, account: account))
        guard status == errSecSuccess || status == errSecItemNotFound else { throw failure(status) }
    }
    /// Explicit copy only; preserves both legacy items and existing Swift edits.
    /// Returns legacy availability. Write failures are thrown, never reported as success.
    public func adoptLegacyCredential(_ account: CredentialAccount, from legacy: LegacyCredentialReader) throws -> CredentialAvailability {
        switch read(account) {
        case .found: return .available
        case .failure(let error): throw error
        case .notFound: break
        }
        let result = legacy.read(account)
        if case .found(let secret) = result {
            var item = identity(service: service, account: account)
            item[kSecValueData] = secret.withUTF8Bytes { $0 }
            let status = client.add(item)
            guard status == errSecSuccess else { throw failure(status) }
        }
        return result.availability
    }
}

/// Serial consumer-test store; like the adapter, it does not promise concurrent mutation.
public final class InMemoryCredentialStore: CredentialStore {
    private var values: [CredentialAccount: Secret] = [:]
    public init() {}
    public func read(_ account: CredentialAccount) -> CredentialReadResult {
        values[account].map(CredentialReadResult.found) ?? .notFound
    }
    public func save(_ secret: Secret, for account: CredentialAccount) throws { values[account] = secret }
    public func delete(_ account: CredentialAccount) throws { values.removeValue(forKey: account) }
}
