import Foundation
import Security
import XCTest
@testable import CredentialsKit

private final class FakeKeychain: KeychainClient {
    var status: OSStatus = errSecSuccess
    var result: Any? = Data("FAKE-TEST-NOT-A-KEY".utf8)
    var queries: [[CFString: Any]] = []
    var mutations: [String] = []
    var addStatus: OSStatus = errSecSuccess
    func copyMatching(_ query: [CFString: Any]) -> (OSStatus, Any?) {
        queries.append(query)
        return (status, result)
    }
    func add(_ attributes: [CFString: Any]) -> OSStatus { mutations.append("add"); return addStatus }
    func update(_ query: [CFString: Any], attributes: [CFString: Any]) -> OSStatus {
        mutations.append("update"); return status
    }
    func delete(_ query: [CFString: Any]) -> OSStatus { mutations.append("delete"); return status }
}

final class CredentialsKitTests: XCTestCase {
    func testExactLegacyQueryAndNoMutations() {
        let client = FakeKeychain()
        let reader = LegacyCredentialReader(client: client)
        XCTAssertEqual(reader.availability(.openAiApiKey), .available)
        let query = client.queries[0]
        XCTAssertEqual(query.count, 7)
        XCTAssertEqual(query[kSecClass] as? String, kSecClassGenericPassword as String)
        XCTAssertEqual(query[kSecAttrService] as? String, LegacyCredentialReader.service)
        XCTAssertEqual(query[kSecAttrAccount] as? String, "openAiApiKey")
        XCTAssertEqual(query[kSecAttrAccessible] as? String, kSecAttrAccessibleWhenUnlocked as String)
        XCTAssertEqual(query[kSecAttrSynchronizable] as? Bool, false)
        XCTAssertEqual(query[kSecMatchLimit] as? String, kSecMatchLimitOne as String)
        XCTAssertEqual(query[kSecReturnData] as? Bool, true)
        XCTAssertTrue(reader.matches(.deepSeekApiKey, expected: Secret("FAKE-TEST-NOT-A-KEY")))
        XCTAssertFalse(reader.matches(.deepSeekApiKey, expected: Secret("FAKE-DIFFERENT")))
        let diagnostics = reader.diagnostics()
        XCTAssertEqual(diagnostics.count, 2)
        XCTAssertTrue(diagnostics.values.allSatisfy { $0.present && $0.status == errSecSuccess })
        XCTAssertNil(client.queries.last?[kSecReturnData])
        XCTAssertEqual(client.queries.last?[kSecReturnAttributes] as? Bool, true)
        XCTAssertTrue(client.mutations.isEmpty)
        XCTAssertNil(CredentialAccount(rawValue: "esvApiKey"))
    }

    func testEveryReadFailureStaysDistinctFromMissing() {
        let client = FakeKeychain()
        let reader = LegacyCredentialReader(client: client)
        let cases: [(OSStatus, CredentialAvailability)] = [
            (errSecItemNotFound, .notFound),
            (errSecInteractionNotAllowed, .unavailable(.interactionNotAllowed(errSecInteractionNotAllowed))),
            (errSecAuthFailed, .unavailable(.interactionNotAllowed(errSecAuthFailed))),
            (errSecInteractionRequired, .unavailable(.interactionNotAllowed(errSecInteractionRequired))),
            (errSecMissingEntitlement, .unavailable(.entitlementOrAccessError(errSecMissingEntitlement))),
            (errSecNoAccessForItem, .unavailable(.entitlementOrAccessError(errSecNoAccessForItem))),
            (errSecNotAvailable, .unavailable(.other(errSecNotAvailable))),
        ]
        for (status, expected) in cases {
            client.status = status
            XCTAssertEqual(reader.availability(.openAiApiKey), expected)
            XCTAssertFalse(reader.matches(.openAiApiKey, expected: Secret("FAKE-TEST-NOT-A-KEY")))
            XCTAssertEqual(reader.diagnostics()[.openAiApiKey]?.status, status)
        }
        client.status = errSecSuccess
        for data: Any in [Data([0xFF]), "wrong type"] {
            client.result = data
            XCTAssertEqual(reader.availability(.openAiApiKey), .unavailable(.invalidData))
        }
        client.result = nil
        XCTAssertEqual(reader.availability(.openAiApiKey), .unavailable(.invalidData))
        client.result = Data()
        XCTAssertEqual(reader.availability(.openAiApiKey), .available)
        XCTAssertTrue(client.mutations.isEmpty)
    }

    func testSecretRedactsDescriptionsAndReflection() {
        let secret = Secret("FAKE-SECRET-NOT-A-KEY")
        XCTAssertEqual(String(describing: secret), "<Secret: redacted>")
        XCTAssertEqual(String(reflecting: secret), "<Secret: redacted>")
        XCTAssertEqual(Mirror(reflecting: secret).children.count, 0)
        var output = ""
        dump(secret, to: &output)
        XCTAssertFalse(output.contains("FAKE-SECRET"))
    }

    func testExplicitAdoptionAndWriteErrors() throws {
        let source = FakeKeychain()
        let destination = FakeKeychain()
        destination.status = errSecItemNotFound
        let store = KeychainCredentialStore(client: destination, service: "FAKE-TEST-SWIFT")
        let legacy = LegacyCredentialReader(client: source, service: "FAKE-TEST-LEGACY")
        XCTAssertEqual(try store.adoptLegacyCredential(.openAiApiKey, from: legacy), .available)
        XCTAssertEqual(destination.mutations, ["add"])
        XCTAssertTrue(source.mutations.isEmpty)
        destination.status = errSecSuccess
        XCTAssertEqual(try store.adoptLegacyCredential(.openAiApiKey, from: legacy), .available)
        XCTAssertEqual(destination.mutations, ["add"])
        destination.status = errSecAuthFailed
        XCTAssertThrowsError(try store.adoptLegacyCredential(.openAiApiKey, from: legacy))
        destination.addStatus = errSecDuplicateItem
        XCTAssertThrowsError(try store.save(Secret("FAKE-TEST"), for: .openAiApiKey))
        XCTAssertEqual(destination.mutations.suffix(2), ["add", "update"])
        XCTAssertThrowsError(try store.delete(.openAiApiKey))
        destination.status = errSecItemNotFound
        source.status = errSecAuthFailed
        XCTAssertEqual(try store.adoptLegacyCredential(.deepSeekApiKey, from: legacy),
                       .unavailable(.interactionNotAllowed(errSecAuthFailed)))
        try store.delete(.openAiApiKey)
    }

    func testInMemoryConsumerStore() throws {
        let store = InMemoryCredentialStore()
        XCTAssertEqual(store.read(.openAiApiKey).availability, .notFound)
        try store.save(Secret("FAKE-MEMORY"), for: .openAiApiKey)
        XCTAssertEqual(store.read(.openAiApiKey).availability, .available)
        XCTAssertEqual(store.read(.deepSeekApiKey).availability, .notFound)
        try store.delete(.openAiApiKey)
        XCTAssertEqual(store.read(.openAiApiKey).availability, .notFound)
    }

    func testRealKeychainRoundTrip() throws {
        let service = "acquiro.credentials.tests.\(UUID().uuidString)"
        let client = SystemKeychainClient()
        let store = KeychainCredentialStore(client: client, service: service)
        defer { for account in CredentialAccount.allCases { try? store.delete(account) } }
        do { try store.save(Secret("FAKE-HOST-NOT-A-KEY"), for: .openAiApiKey) }
        catch let error as CredentialFailure {
            switch error {
            case .interactionNotAllowed, .other(errSecNotAvailable), .entitlementOrAccessError:
                throw XCTSkip("Host Keychain unavailable: \(error)")
            default: throw error
            }
        }
        let reader = LegacyCredentialReader(client: client, service: service)
        XCTAssertTrue(reader.matches(.openAiApiKey, expected: Secret("FAKE-HOST-NOT-A-KEY")))
        XCTAssertEqual(reader.availability(.deepSeekApiKey), .notFound)
        try store.save(Secret("FAKE-HOST-UPDATED"), for: .openAiApiKey)
        XCTAssertTrue(reader.matches(.openAiApiKey, expected: Secret("FAKE-HOST-UPDATED")))
        XCTAssertEqual(reader.diagnostics()[.openAiApiKey]?.present, true)
        try store.delete(.openAiApiKey)
        XCTAssertEqual(store.read(.openAiApiKey).availability, .notFound)
    }
}
