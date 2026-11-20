# Slice 15 migration runner

`MigrationKit` carries out [swift-migration.md](swift-migration.md). It depends on BibleKit, SettingsKit, LibraryKit and CredentialsKit, has no UI, and the app does not call it yet.

## Entry point

`MigrationRunner.live(bible:)` reads the app's own persistent domain, writes the Swift stores in `.standard`, keeps checkpoints under `migration.state.v1` and the archive in Application Support/Migration/archive-v1.json. `run()` returns a `MigrationReport`. Once the state is `complete`, `run()` only reads the stored report. `notNeeded` is returned but never saved, so every launch reads the domain once more: before first unlock the domain can read as empty, and a fresh Swift install never gains `flutter.` keys. `resolve(_:)` lets the owner accept a failed, retrying or `needsAttention` store so it no longer blocks completion.

A checkpoint or archive whose `version` is newer than this build's is not used or overwritten; the state is `failed(stateUnreadable)` or `failed(archiveUnreadable)`. A checkpoint from an older build still decodes: missing fields take their defaults, and a failure reason this build does not know becomes `unrecognized`, which is retried at the next run like any failed step.

## Order of work

1. Detect. With no `flutter.` key (an obsolete credential key counts) and no transcript file, the state is `notNeeded` and nothing is written, so Swift defaults stay.
2. Archive. The first run snapshots the allowlisted values into the archive before any store changes. Later runs import from that snapshot, so a resumed run sees the same input. Obsolete plaintext credential keys are reported by name only, and other `flutter.` keys are counted.
3. Steps, in order: reader settings, extended settings, saved verses, study tabs, search history, credentials, transcripts. Each one is staged, its issues and collisions are added to the archive, the store is written and read back, and then the report is checkpointed. A step that is already complete is skipped.

## Conflict rules

- Reader settings: a field counts as set by Swift when its unprefixed key exists. Swift's value wins; a differing Flutter value becomes a collision. Fields Swift has not set take the Flutter value, or Flutter's default when the key is missing or malformed, so a missing `fontStyle` gives sans, not system. The reading position is never set from Flutter data.
- Extended settings: Swift's stored keys win over the Flutter keys. `ExtendedSettings` defaults equal Flutter's.
- Saved verses and study tabs: Swift records stay first and in their order. Flutter records are appended unless a record with the same reference exists (or, for a record with no reference, the same raw value). Records that would not be kept (over the four-tab limit, or a duplicate) are not added to the Swift source; the archive keeps them. A saved verse with the same reference but different text is a collision. Unresolved records stay in the store and count as quarantined.
- Search history: Swift entries stay first, and Flutter entries follow, deduplicated by Flutter's folding. A folded match with different spelling is a collision.
- Credentials: status per account only, never copied or adopted. `locked` is retried at every launch with no limit, and the state is `pendingRetry`. `entitlementOrAccessError` and `other` are retried on the next three launches (`credentialAttempts` in the state counts them). After that the step is `needsAttention`, is no longer retried, and the state is `partial` until `resolve(.credentials)`. No status ever becomes `notFound`, and the legacy item is never deleted or re-created.
- Transcripts: counted in place (readable, malformed, unfinished, unreadable, other files). Files are memory-mapped for validation and never opened for writing. An entry that cannot be read is counted as unreadable. Only a directory that cannot be listed makes the step retry at the next launch. The inventory still runs on the caller's actor, because `run()` is synchronous.

Transcript counts can be wrong if the step runs before first unlock. The directory lists, but the files cannot be read yet, so they are counted as unreadable and the step completes without being revisited. This is accepted: the inventory only reports counts, and no transcript is written, moved or lost. `resolve(_:)` also does nothing when the stored checkpoint is from a newer build.

The credential attempt counter is updated before the step's checkpoint. The credentials step adds nothing to the archive, so no archive save can fail between the Keychain read and the count. If the checkpoint save fails, the counter is not saved either, so the launch is not counted.

Flutter keys, transcript files and Keychain items are never written or deleted.

## Constraint on the future Listen store

Because `notNeeded` is checked at every launch, any file in Application Support/Transcripts marks the install as a Flutter one. The Swift Listen store (Milestone 3) must keep its own sessions in a different folder and must not write into Application Support/Transcripts, or a fresh Swift install would start a legacy import that applies Flutter's defaults. The archive and report hold no credential values, and `logSummary` holds counts and reason codes only.

## Known gap for the device rehearsal

The Gate 1 Swift build saves all nine reader keys whenever the chapter changes. A Dev container that has already run that build therefore counts every reader field as set by Swift, so Flutter's reader settings arrive as collisions and are not applied. The rehearsal needs a container that has not run a Swift build, or an owner decision on the rule.
