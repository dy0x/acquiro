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
    /// From the attribute-only diagnostic query; nil when it returned nothing for the account.
    public let status: OSStatus?

    public static func run(_ reader: LegacyCredentialReader = LegacyCredentialReader()) -> [RehearsalKeyCheck] {
        let diagnostics = reader.diagnostics()
        return CredentialAccount.allCases.map { account in
            guard let status = diagnostics[account]?.status else {
                return RehearsalKeyCheck(account: account, result: .couldNotRead, status: nil)
            }
            var result = Result(reader.availability(account))
            if result == .matches, !reader.matches(account, expected: Secret(fakeValues[account] ?? "")) {
                // A second read: if it failed (the phone locked in between), say so rather
                // than "does not match".
                let again = Result(reader.availability(account))
                result = again == .matches ? .doesNotMatch : again
            }
            return RehearsalKeyCheck(account: account, result: result, status: status)
        }
    }
}

private extension RehearsalKeyCheck.Result {
    /// `.matches` here only means the item could be read; the comparison decides.
    init(_ availability: CredentialAvailability) {
        switch availability {
        case .available: self = .matches
        case .notFound: self = .notFound
        case .unavailable(.interactionNotAllowed): self = .phoneLocked
        case .unavailable: self = .couldNotRead
        }
    }
}
