# CredentialsKit

The migration runner should call `LegacyCredentialReader.availability` and record
that value as its credential checkpoint. The credential stays in Flutter's item;
do not put it in a migration archive. `read` is for consumers that need the key.
Failures retain their OSStatus and must not be presented as missing credentials.
Retry interaction failures after unlock.

`KeychainCredentialStore` implements `CredentialStore` for future AI settings.
Its service is `acquiro.swift.credentials`, separate from
`flutter_secure_storage_service`. Explicit new saves therefore cannot overwrite
Flutter's item, which remains available for rollback. Both services use generic
passwords, WhenUnlocked, synchronizable false and no explicit access group.
There is no ESV account.

Prefer reading the existing legacy item. Nothing automatically adopts it.
`adoptLegacyCredential` is an explicit copy to the Swift service, preserves an
existing Swift item and never deletes the legacy item. A concurrent destination
insert reports duplicate-item instead of overwriting that insert. Availability
returned for an existing destination means a Swift credential is available;
it does not assert that the source was read. Adoption is on the concrete
Keychain store, not the consumer protocol.

`Secret` redacts descriptions and its custom mirror and is not Codable.
`withUTF8Bytes` deliberately exposes bytes to a caller for use in a request;
callers must never log them. It does not promise memory zeroization or protection
against a debugger. Diagnostics return only presence and OSStatus. `matches`
compares UTF-8 bytes in memory and returns only a Boolean; consult availability
separately to distinguish a mismatch from a read failure.

The Keychain adapter and in-memory store are synchronous and intended for serial
use. `KeychainClient` is the narrow injectable SecItem boundary. Tests inject
unique services and fake values. Host results do not prove access from a signed
iOS app. The owner rehearsal must compare both signed application identifiers
and allowed access groups and prove read access after an in-place Dev upgrade.
