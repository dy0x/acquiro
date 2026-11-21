# Flutter to Swift migration contract

Slice 12 is research, not a migration implementation. Rules below are proposed implementation requirements. Source evidence describes the checkout at `9235122`. No phone, simulator, production build or credential was accessed.

## Storage evidence

Flutter uses `SharedPreferences.getInstance()` without a suite override (`lib/main.dart:31`). Swift uses `.standard` (`swift/Packages/AcquiroCore/Sources/SettingsKit/SettingsKit.swift:108`). Both Dev builds now use `com.dyox.acquiro.dev` (ADR 0003, `docs/adr/0003-native-swift-rewrite.md:17`; `swift/project.yml:77`). Thus an in-place Dev replacement sees the same preferences domain. Production has a separate domain.

Dependency sources below are relative to `~/.pub-cache/hosted/pub.dev/`. Versions are pinned in `pubspec.lock` under their package names.

| Evidence | Finding |
| --- | --- |
| `shared_preferences-2.5.5/lib/src/shared_preferences_legacy.dart:22,147-186` | Default prefix is `flutter.`. Integer, Boolean, double, string and string-list setters pass typed values with that prefix. |
| `shared_preferences_foundation-2.5.6/lib/src/shared_preferences_foundation.dart:23-38` | Integers, strings and string lists go to native `setValue`; Boolean and double use typed setters. Lists are native arrays, not JSON strings. |
| `shared_preferences_foundation-2.5.6/darwin/shared_preferences_foundation/Sources/shared_preferences_foundation/SharedPreferencesPlugin.swift:30-40,148-171` | Legacy writes call `UserDefaults.standard.set`. Reads use the bundle's persistent domain with no suite. Native plist values are Boolean, integer, real, string and array of strings. |

Read the persistent domain with `UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier!)`. Do not load unrelated global defaults. Distinguish CFBoolean from NSNumber, then require integral numbers for integer fields. Do not coerce wrong types to zero.

## Complete preference inventory

Every key below has the physical prefix `flutter.`. Defaults are Flutter defaults. The load evidence is `lib/main.dart:54-161,176-240`; writes are `lib/main.dart:255-356`. Provider defaults and enum order are in `lib/data/preferences.dart:9-147`. A missing key does not mean Swift should apply its different default.

| Logical keys | Dart type / physical encoding | Default | Swift destination and rule |
| --- | --- | --- | --- |
| themeMode | int / integer, system=0 light=1 sepia=2 dark=3 amoled=4 | 0 | Existing ReaderSettings.theme; map 4 to black, other indexes to matching names. |
| accent | String / string, ink/plum/teal/umber/slate | teal | Existing accent, validate name. |
| fontStyle | int / integer, sans=0 serif=1 | 0 | Existing font; missing Flutter key means sans, not Swift system. |
| readingMode | int / integer, verse=0 paragraph=1 | 0 | Existing readingMode by name. |
| fontSize, englishFontSize | double / real | 20, 16 | Existing TextSize; finite values clamped to 14...32, report clamping. |
| parallelMode, showPinyin, toneColoring | bool / Boolean | false each | Existing showEnglish, showPinyin, toneColoring. |
| targetLang | int / integer | 0 | New language store. 0=chineseCUV, 1=ancientGreek, 2=hebrew, 3=latin. Preserve unavailable Hebrew without pretending it is supported. |
| englishBibleVersions | List<String> / array | [kjv] | New version store, keep known unique names in order. Legacy fallback below. |
| englishBibleVersionOrder | List<String> / array | [kjv,asv,douayRheims,bsb] | New version store; unique known names then append missing names in enum order. |
| englishBibleVersion | int / integer, legacy only | KJV fallback | If modern list absent: 1=asv, 2=douayRheims, 4=bsb, otherwise kjv. Modern empty/unknown-only list becomes [kjv]. |
| blurTranslation | bool / Boolean | false | New extended reader settings; preserve until UI exists. |
| wordsOfJesusMode | String / string, off/red/blue | off | New extended reader settings. |
| readerGuidanceDismissed | bool / Boolean | false | New extended reader settings. |
| transcriptFontSize, transcriptEnglishFontSize | double / real | 20,16 | New Listen settings. Preserve numeric preference without applying reader-only limits. |
| transcriptShowPinyin, transcriptToneColoring, transcriptShowTranslation | bool / Boolean | false each | New Listen settings. |
| transcriptTranslationMode | String / string | fast | New Listen settings; fluent if exactly fluent, otherwise fast. |
| aiProvider | String / string, apple/openAi/deepSeek | apple | New AI settings. Unknown becomes apple with diagnostic. |
| openAiModel, deepSeekModel | String / string | gpt-5.4-mini, deepseek-flash | New AI settings, preserve exact model strings. |
| premiumEnabled | bool / Boolean | false | Preserve in extended settings; do not treat as verified purchase entitlement. |
| savedVerses | String / JSON array | [] | New saved verse store; rules below. |
| readerBookmarks | String / JSON array | [] | New study tab store; rules below. |
| searchHistory | List<String> / array | [] | New search history store; rules below. |
| mandarinVoiceId | String / string | absent | New audio settings; validate against installed voices when used. `lib/services/word_audio_service.dart:29-39`. |
| openAiApiKey, deepSeekApiKey, esvApiKey | obsolete plaintext string | absent | Never import into Swift or snapshots. Flutter deletes them (`lib/services/credential_store.dart:10-19`, `lib/main.dart:170-173`). Leave source untouched during this migration; report only their presence. |

`nativeLanguageProvider` is English in memory, not persisted (`lib/data/preferences.dart:13-15`; observer exhaustive branches at `lib/main.dart:255-356`). There is no per-language position key or selected-tab index in that observer. Reader's current chapter and route are memory (`lib/screens/reader_screen.dart:132-175`); study tabs alone persist. Do not invent a last-read position from their order. Proposed rule: keep a pre-existing Swift readingPosition; otherwise leave nil and offer imported tabs.

Saved verses contain exactly `{bookAbbr,chapter,verse,text}` (`lib/models/saved_verse.dart:1-44`). They contain no language, version, timestamp or generated ID. Identity is book/chapter/verse, ignoring text (`:46-56`), so saving the same reference in a second language does not create a second saved verse. Preserve the stored original text exactly, including Unicode and empty strings. Do not replace it with today's Bible text or infer a language. Flutter appends saves; loading removes duplicates keeping first occurrence (`lib/data/saved_verses_provider.dart:16-40`, `lib/main.dart:223-236`). Preserve this order and first text. Use a stable reference-based Swift identity.

Tabs contain `{bookAbbr,chapter,verse}` and no language (`lib/models/reader_bookmark.dart:1-37`). Flutter takes the first four and preserves reorder (`lib/data/reader_bookmarks_provider.dart:5-44`). Its decoder truncates numeric values and accepts nonpositive values. Swift must instead quarantine fractional, nonpositive or out-of-range references and retain the source. Preserve valid tab order, deduplicate exact references, never discard a valid verse coordinate by reducing a tab to ReadingPosition.

BibleKit BookID raw values match Flutter abbreviations, including `Gen`, `John`, `1Sam` (`swift/Packages/AcquiroCore/Sources/BibleKit/BookID.swift:2-69`). Resolve exact raw values, then validate chapter and verse against the selected Bible where available. Do not reject a saved original text merely because the current CUV corpus lacks its coordinate. Retain unresolved records for a later language/version implementation.

Search history is newest first, trimmed, folded for duplicate detection, limited to 20 (`lib/data/search_history_provider.dart:13-45`; folding implementation `lib/data/search_text.dart:1`). Port that folding before normalizing; preserve the source list and first spelling. Do not replace its Unicode handling with locale-dependent lowercase.

Flutter Chinese text multiplies stored size by 1.1 (`lib/widgets/verse_widget.dart:237`, `lib/models/language.dart:9`). Swift already does the same (`swift/App/Reader/ChapterPage.swift:61,108`). Copy base sizes directly. Multiplying again would enlarge text twice. Swift storage validation and existing destinations are defined in `swift/Packages/AcquiroCore/Sources/SettingsKit/SettingsKit.swift:24-160`.

## Files and OS state

| Item | Evidence | Rule |
| --- | --- | --- |
| Library/Application Support/Transcripts/<UUID>.json | `ios/Runner/TranscriptionPlugin.swift:10-87` | Retain in place. Future Listen store reads existing Codable format: session id/title/locale/startedAt, optional endedAt, segments, interrupted; segment id/text/startMs/endMs/isFinal. Saves keep only final segments, list sorts startedAt descending. Unknown/malformed files stay untouched. Do not invoke the old initializer during research: it closes unfinished sessions. Directory is excluded from backup and protected until first unlock. |
| Mandarin downloaded voices | `ios/Runner/WordAudioPlugin.swift:24-35,54-72` | OS AVSpeechSynthesisVoice inventory, not an app-owned download folder. Keep selected ID, offer fallback/reselection if unavailable; no audio bytes to copy. |
| Character components | `lib/services/character_components.dart:6-14` | Bundled asset parsed in memory; rebuild from assets. |
| Images / AI / translated transcripts | `lib/services/image_search_service.dart:20,47-83`; `lib/services/ai_service.dart:63,118-135`; `lib/data/transcript_translation_provider.dart:40-73` | Dart maps, not user documents. No cache migration. Retain any OS cache files without depending on them. |
| TextBank / word audio | Repository search for TextBank, text_bank, File, Directory, UserDefaults across lib/ and ios/Runner; `lib/services/word_audio_service.dart:29-58`, native synthesizer above | No TextBank persistence implementation or app-owned word-audio cache found in this checkout. Do not invent an importer. |
| Documents, Caches | Same filesystem API search, only TranscriptStore writes found | No other explicit app-owned document/cache store found. This is source coverage, not a device container census. Inventory an actual Dev container at rehearsal for old-version leftovers. |
| Permissions / entitlements | `ios/Runner/Runner.entitlements:4`; `swift/project.yml:1-96` | Empty keychain-access-groups array in Flutter source; no Swift entitlements file configured. Permissions and OS voice assets are not preference values to copy. Check signed entitlements, not just source configuration. |

## Keychain verdict

High confidence in format and documented access rules; device survival remains unproved. The app uses default FlutterSecureStorage (`lib/services/credential_store.dart:29-53`), with accounts `openAiApiKey` and `deepSeekApiKey` (`lib/main.dart:41-42`).

Plugin evidence under the pub cache:

- `flutter_secure_storage-10.3.4/lib/options/apple_options.dart:75-100,203-226`: service `flutter_secure_storage_service`, group nil, accessibility unlocked, synchronizable false, Secure Enclave false, no access-control flags.
- `flutter_secure_storage_darwin-0.3.2/darwin/flutter_secure_storage_darwin/Sources/flutter_secure_storage_darwin/FlutterSecureStorageDarwinPlugin.swift:175-179`: Dart key becomes account; accountName becomes service.
- Same directory, `FlutterSecureStorage.swift:92-97,158-169,210-237,459-474,555-574`: generic-password items, UTF-8 value bytes, WhenUnlocked, no explicit access group; data-protection switch is macOS-only. Default flow has no wrapper encryption or Enclave companion item.

Apple says the default group is the first explicit group, or the app identifier when no groups exist. Reads without an access-group filter search all accessible groups. Therefore the empty source array does not mean an empty-string group. With the same signed application identifier, Swift should read Flutter items without a sharing entitlement. Expected group is `HB9AQ5KD6B.com.dyox.acquiro.dev`; confirm the actual App ID prefix in both signed builds. Team ID alone is insufficient evidence for historical signing prefixes. See [Apple access-group rules](https://developer.apple.com/documentation/security/ksecattraccessgroup) and [signing and default groups](https://developer.apple.com/documentation/xcode/configuring-keychain-sharing).

The initial Swift reader should use this query for each allowlisted account, with no write or delete:

```swift
let query: [CFString: Any] = [
    kSecClass: kSecClassGenericPassword,
    kSecAttrService: "flutter_secure_storage_service",
    kSecAttrAccount: account, // openAiApiKey or deepSeekApiKey only
    kSecAttrAccessible: kSecAttrAccessibleWhenUnlocked,
    kSecAttrSynchronizable: false,
    kSecMatchLimit: kSecMatchLimitOne,
    kSecReturnData: true
]
var result: CFTypeRef?
let status = SecItemCopyMatching(query as CFDictionary, &result)
```

Decode returned Data as UTF-8 in memory only. Prefer reusing the existing item over copying it to a new service. Never equate failure with an empty credential. Distinguish success, item-not-found, locked/interaction-not-allowed and entitlement errors. Retry after unlock; offer re-entry only after explaining a missing/unavailable item. Do not delete the old item when re-entry fails.

Different signed App ID prefixes or missing allowed groups make items inaccessible. Different service/account/accessibility filters can produce item-not-found. Synchronizable true excludes these false items. An attribute-only diagnostic query may omit accessibility to detect historical differences, but must not silently broaden to other accounts. [Apple synchronizable rules](https://developer.apple.com/documentation/security/ksecattrsynchronizable). Do not copy a macOS Keychain result as proof of iOS access: the plugin sets `kSecUseDataProtectionKeychain` only on macOS; [Apple describes its macOS purpose](https://developer.apple.com/documentation/security/ksecusedataprotectionkeychain).

The smallest decisive experiment is the Dev rehearsal below. Compare the two built apps' signed `application-identifier`, team and groups using `codesign -d --entitlements :- <app>`. In a migration build read only the two seeded fake accounts while unlocked, compare bytes to the known synthetic values internally and display Boolean matches plus OSStatus. Display neither values nor hashes. A locked-device error is not evidence that credentials were lost.

## Import transaction and failure rules

Implement this before exposing imported data. Snapshot only allowlisted nonsecret legacy values into a versioned Swift migration archive; retain original keys and files. Never snapshot arbitrary defaults because obsolete plaintext credentials may exist. Preserve malformed raw values in that private archive with key names and reason codes; logs contain counts and reasons only.

Use per-store checkpoints and a final migration version. Stage transformed records, validate and read back committed destinations, then mark each store complete. Mark the overall migration complete only when all required stores succeed or the owner explicitly resolves a failure. Interrupted writes retry using stable reference IDs and source indexes. Re-running must neither duplicate records nor overwrite Swift edits. Existing Swift values win; collisions remain archived and counted. Credentials remain in the original Keychain service, with a separate status, never in the archive. File imports use copies or read in place, never remove originals. Unknown keys stay untouched. A no-Flutter-data install must retain Swift defaults rather than applying Flutter defaults. For a detected legacy installation, apply missing-key Flutter defaults only to uninitialized Swift fields.

Tests must cover absent domain, every enum boundary, CFBoolean versus numeric values, invalid JSON, mixed valid/invalid arrays, duplicate references with different texts, unknown books, foreign-language references, unknown versions, malformed transcript files, partial writes, repeat runs and pre-existing Swift edits. Invalid records must never crash or silently disappear from the recoverable source.

## Owner-run Dev upgrade rehearsal

No commands in this protocol were run against a phone in slice 12.

1. Confirm both artifacts have `com.dyox.acquiro.dev`, team HB9AQ5KD6B and matching signed application identifiers. Archive the exact Flutter Dev artifact and its revision for rollback. Confirm the daily Acquiro TestFlight icon is separate. Do not uninstall the TestFlight app. The uninstall in step 2 is deliberate and covers Acquiro Dev only: the phone has the Gate 1 Swift build, which wrote all nine reader keys, so skipping it gives a false collision result.
2. Uninstall Acquiro Dev first so the container has never run a Swift build (Swift only writes settings the user changed, but earlier Swift builds wrote all of them). Then the owner runs `./scripts/build-flutter-device` to install Flutter Dev (`docs/ios-testing.md:17`). Record its pre-existing counts before adding synthetic data; use a clean spare Dev container if exact counts matter. An install must replace Dev in place.
3. In Flutter Dev save exactly two new references, Genesis 1:1 and John 3:16, with their displayed original texts recorded privately. Add study tabs John 3:16 then Genesis 1:1. Search grace then 光, yielding 光 then grace. Set sepia, plum, serif, base size 24 and English size 18; enable parallel, pinyin and tone colouring. Set paragraph mode and blur translation. Record all initial values so additions are distinguishable.
4. Select Latin and Greek in turn and return to Chinese. Set English versions to ASV then KJV and reorder their picker. Record exact resulting lists. Read to John 4 without adding a tab. Expect no persisted last-read coordinate from that action. Record guidance, words-of-Jesus, premium, transcript settings and selected voice ID separately.
5. Enter throwaway strings `FAKE-MIGRATION-OPENAI-NOT-A-KEY` and `FAKE-MIGRATION-DEEPSEEK-NOT-A-KEY` in Dev only. Label them fake in the rehearsal record. Make no network request. Restart Flutter Dev to prove its Keychain read works. Record only key-present Booleans.
6. Create one short synthetic transcript, stop it, and record title, locale, segment count/text and timestamps privately. Capture a Dev container inventory if available, including Transcripts file counts. Back up transcripts separately because their directory opts out of backup. Never dump preferences or Keychain values into logs.
7. Owner installs the future Swift migration build over Dev using the approved device workflow. Do not delete Flutter Dev first. Do not change production signing to run this step.
8. Open Reader settings, then "Data from the old app", and read the counts and status of each store, the "Kept for later" list, the API key states and the transcript counts from there. Under Advanced, run "Check rehearsal keys (fake test keys only)" and record each account's result and OSStatus. Check two added saved references and exact original texts, tab count/order/verse coordinates, search ordering, all settings and version lists above. Imported size remains 24, with Chinese rendering scale applied once. No automatic claim of John 4 restoration. Check the retained transcript and voice selection through the future store/status view even if feature UI is deferred.
9. Confirm both credential comparisons are true while unlocked without showing strings. Restart twice, edit a Swift preference, rerun migration, and verify counts stay fixed and the edit survives. Check source Flutter keys/files remain untouched. Exercise a synthetic malformed fixture on the host, not by corrupting daily phone data.
10. Roll back by reinstalling the archived Flutter Dev build in place with the same identity/signing. Confirm legacy values, tabs, transcripts and fake credentials remain readable. Swift-only edits are not reverse-migrated. An uninstall is not rollback; it can remove the container. Keep the production daily app untouched throughout.

## Controlled production cutover options

These are proposals requiring the owner's choice, not authorization to install production builds.

| Scenario | Benefit | Cost / limit |
| --- | --- | --- |
| Spare iPhone, Flutter production TestFlight then Swift internal TestFlight under com.dyox.acquiro | Exercises distribution signing and real same-identity replacement without risking the daily device | Needs spare hardware and approved production artifact; seed synthetic data there. Recommended first production rehearsal. |
| Second Apple ID on a spare device | Separates tester access and iCloud data | Apple ID alone does not isolate two apps with the same bundle ID on one phone. It does not prove daily-data recovery. |
| Encrypted Finder backup then restore to spare device | Checks recovery with realistic data and keychain transfer | Restore is disruptive, needs compatible device/OS and backup password. Transcripts are excluded; verify separately. Do not assume backup contains every item. |
| Encrypted local backup then daily-device upgrade | Most representative final check | Highest personal-data risk; rollback depends on tested restore and available old build. Reserve for final owner-approved cutover after spare-device success. |

Recommend synthetic production TestFlight replacement on a spare iPhone first, then a tested encrypted-backup restore and separate transcript export before the daily cutover. Dev success does not prove distribution entitlements. A backup is a recovery candidate until a restore is actually checked.

## Proposed implementation slices and decisions

| Slice | Prerequisite and output | Acceptance evidence |
| --- | --- | --- |
| 12 migration-research | This contract and synthetic fixtures | Host capture and plugin/source audit; device gate remains open. |
| 13 migration-models | SettingsKit saved verses, ordered study tabs, search history, extended reader/language/version/audio/AI/Listen settings; BibleKit reference validation | Decode fixtures, preserve original text/unresolved records and ordering. These storage models precede Milestone 3 UI. |
| 14 credentials-store | Read-only legacy Keychain adapter and error model, then explicit save/delete operations for future AI UI | Host query tests; real signed access proved at gate. |
| 15 migration-runner | Depends on 13/14; archive, staged writes, checkpoints, conflict policy, transcript format adapter | Fault injection, repeated import, malformed data and source preservation tests. |
| 16 migration-status | Depends on 15; counts, unresolved records, retry and credential presence/error status; no secret diagnostics | Owner can inspect every imported store even before Milestone 3 UI. UI follows required model/provider convention. |
| 17 gate-2 | Owner-run Dev rehearsal and rollback; controlled production rehearsal plan | Gate PR stays open for owner; record each observed value and signed-entitlement evidence. |

Owner decisions still needed: approve slice numbering and scope; approve keeping readingPosition nil rather than choosing an arbitrary imported tab; decide how to present unsupported-language records until Milestone 3; choose spare production device and distribution route; define transcript export/recovery expectations given backup exclusion; approve conflict policy for existing Swift settings. Actual signed groups, historic-container leftovers and upgrade/rollback success remain device evidence gaps.

## Host evidence

A temporary Flutter test passed using the real PrefsObserver and model/provider mutations to capture `Tests/SettingsKitTests/Fixtures/migration/flutter-observer.json` under AcquiroCore. The paired plist preserves native storage types; its README records generation and expected values. A scratch host Swift check verified plist Boolean/integer/real distinctions and nested JSON decoding. These fixtures prove source encodings, not signed iOS container or Keychain access. `swift/verify` is the host package and unsigned iOS compile check; device evidence remains open.
