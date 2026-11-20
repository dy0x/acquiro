import Foundation
import Security
import CredentialsKit

// REHEARSAL ONLY. Remove this file, its tests and the "Advanced" section of the migration
// status screen once the owner's Dev rehearsal (docs/swift-migration.md) has passed.

/// Compares the Flutter Keychain items against the fake strings the owner enters in Flutter
/// Dev during the rehearsal. The result is a match flag and an OSStatus per account: the
/// stored value, its length and any hash never leave CredentialsKit's Bool comparison.
public struct RehearsalKeyCheck: Equatable, Sendable {
    /// Fake values typed into Flutter Dev for the rehearsal. They are not API keys.
    public static let fakeValues: [CredentialAccount: String] = [
        .openAiApiKey: "FAKE-MIGRATION-OPENAI-NOT-A-KEY",
        .deepSeekApiKey: "FAKE-MIGRATION-DEEPSEEK-NOT-A-KEY",
    ]

    public enum Result: Equatable, Sendable {
        case matches, doesNotMatch, notFound, phoneLocked, couldNotRead
    }

    public let account: CredentialAccount
    public let result: Result
    /// From the attribute-only diagnostic query.
    public let status: OSStatus

    public static func run(_ reader: LegacyCredentialReader = LegacyCredentialReader()) -> [RehearsalKeyCheck] {
        let diagnostics = reader.diagnostics()
        return CredentialAccount.allCases.map { account in
            let result: Result
            switch reader.availability(account) {
            case .available:
                let expected = Secret(fakeValues[account] ?? "")
                result = reader.matches(account, expected: expected) ? .matches : .doesNotMatch
            case .notFound: result = .notFound
            case .unavailable(.interactionNotAllowed): result = .phoneLocked
            case .unavailable: result = .couldNotRead
            }
            return RehearsalKeyCheck(account: account, result: result, status: diagnostics[account]?.status ?? errSecSuccess)
        }
    }
}
