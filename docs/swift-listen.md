# Swift Listen and audio: what is left

Slice 47 of the [Swift rewrite](swift-rewrite-plan.md). Research and planning only; nothing here is built. It maps what the Flutter app does for Listen, audio and transcription, what the Swift app already has, the privacy facts, and a slice list for group E.

Written 2026-11-21 against `swift-native-rewrite` at `c6054f1`. Everything below was read from source. Nothing was run on a device, and no behaviour was checked against the Flutter app at runtime.

Sources read: `lib/screens/listen_screen.dart`, `lib/data/transcription_provider.dart`, `lib/data/transcript_translation_provider.dart`, `lib/models/transcript.dart`, `lib/services/transcription_service.dart`, `lib/services/transcript_chunks.dart`, `lib/services/word_audio_service.dart`, `lib/widgets/transcript_settings_sheet.dart`, `lib/widgets/app_shell.dart`, `lib/widgets/tappable_chinese_text.dart`, `lib/models/reader_selection.dart`, `lib/app.dart`, `lib/main.dart`, `ios/Runner/TranscriptionPlugin.swift`, `ios/Runner/WordAudioPlugin.swift`, `ios/Runner/AppDelegate.swift`, `ios/Runner/Info.plist`, `ios/RunnerTests/RunnerTests.swift`, `assets/legal/privacy_policy.txt`, the matching tests under `test/`, and on the Swift side `WordAudioKit`, `swift/App/Audio`, `swift/App/Shell/AppShell.swift`, `swift/App/Lookup/LookupModel.swift`, `SettingsKit/ExtendedSettings.swift`, `MigrationKit/TranscriptInventory.swift` and `swift/project.yml`.

## Summary

- **There is no Bible or chapter audio in the Flutter app.** "Audio" in Flutter means two things: word pronunciation (Apple text-to-speech, already ported in group B), and the Listen tab, which transcribes live Mandarin speech from the microphone. The `kjv-speech-*` files under `assets/legal` and `lib/data/*_words_data.dart` are red-letter (words of Jesus) ranges, not audio.
- Listen is three pieces: a native capture and transcription service (SpeechAnalyzer and SpeechTranscriber), a transcript reader that reuses tap-to-lookup, and optional on-device English translation of each passage (Apple's Translation framework).
- All three are Apple frameworks already, written in Swift inside the Flutter Runner. The port is mostly a move from method channels into a package plus app adapters, not a rewrite of the hard parts.
- Settings keys and the legacy transcript format are already handled by `SettingsKit` and `MigrationKit`. The Swift store must use its own folder (see 1.6).
- Two owner decisions are proposed in section 5.

## 1. What the Flutter app does

### 1.1 Screens

| Screen | File | What it does |
| --- | --- | --- |
| Listen tab | `lib/screens/listen_screen.dart:23-260` | Third tab (Bible, Search, Listen, More; `lib/widgets/app_shell.dart:220-260`, routes in `lib/app.dart:131-152`). Title "Listen" with two toolbar buttons: Transcript settings and Saved transcripts. Welcome state "Follow along in Chinese" with an ear icon, or the reason transcription cannot run. Bottom panel: a "Spoken Chinese" menu of the Mandarin locales the device reports (zh-CN preferred), "Start listening" (or "New session" when a finished session is shown), and the line "Transcription stays on your iPhone. Audio is not saved." While active: the status label, a progress bar and "The Chinese model may need to download before your first session." while preparing, "Pause listening" / "Resume listening", and "Stop and save". Errors show as a notice strip with Retry. |
| Live transcript | `listen_screen.dart:262-462` (`TranscriptView`) | A lazy list of passages, each with an `m:ss` timestamp, the Chinese as tappable dictionary text (pinyin and tone colours from transcript settings, not reader settings), and an optional English line. Passages come from `transcriptChunks`. It follows the newest text; a touch or an open definition panel stops following, and "Return to live · N new" brings it back and closes the panel. Notices: "This session was interrupted. Some speech may be missing." and "Dictionary unavailable. You can still read the transcript." Empty: "Listening for Chinese speech…" or "No speech was transcribed." Provisional (not final) text is tappable too. |
| Saved transcripts | `listen_screen.dart:464-527` | `/listen/sessions`. A list of saved sessions (the active one hidden): title, date, "N passages", "· interrupted". Pull to refresh; a load failure shows a notice with Retry. Empty: "Your transcripts will appear here after listening." |
| Saved transcript | `listen_screen.dart:529-656` | `/listen/session/:id`. The same transcript view, not live. Toolbar: Transcript settings, Copy (final text joined by newlines, "Transcript copied"), Delete with a confirmation alert ("Delete transcript?"). Load failure offers Retry. |
| Transcript settings | `lib/widgets/transcript_settings_sheet.dart` | A native SwiftUI form on iOS (Flutter sheet fallback). Text: Chinese font size and English font size (14 to 32, step 2), Tone colouring, Pinyin, English translation, Translation quality (Fast or Fluent, "Fluent uses Apple Intelligence on iOS 26.4+ when available; otherwise uses Fast."). Translation: a status row ("Checking language resources…", "Chinese–English ready offline.", "Chinese–English download required.", errors) with a Download / Retry setup action, and the footer "English translation runs on your iPhone. Download Chinese–English once before using it offline." A successful setup turns English translation on. |
| Recording bar | `lib/widgets/app_shell.dart:104-205` | While a session is active and the user is anywhere but Listen: a capsule above the tab bar with a mic icon, the status, "Return to transcript" and a Stop button. The reader keeps its tab bar visible while recording (`lib/screens/reader_screen.dart:213-219`). |
| More → Audio | `lib/screens/more_screen.dart:113-116`, `lib/widgets/word_audio_view.dart` | Mandarin voice picker and preview for word audio. Already ported (slice 33). |

The definition panel treats a transcript word differently (`lib/models/reader_selection.dart:62-78`): the context label is "Transcript · m:ss", there is no Save verse (no Bible reference), the cache key uses the passage text instead of book, chapter and verse, and AI prompts say "spoken Mandarin" instead of "Biblical Chinese" (`lib/services/ai_service.dart:392`).

### 1.2 Services and state

| Piece | File | Notes |
| --- | --- | --- |
| Channel client | `lib/services/transcription_service.dart` | Method channel `acquiro/transcription`: capabilities, prepareLocale, startSession, pauseSession, resumeSession, stopSession, getSnapshot, listSessions, readSession, deleteSession. Event channel `acquiro/transcription/events`: `snapshot`, `segment`, `progress`. |
| Controller | `lib/data/transcription_provider.dart` | App-wide Riverpod state: capabilities, status, current session, saved list, loading, busy, error, download progress. Drops events with an older sequence number. Refreshes from a snapshot when the app becomes active (`lib/app.dart:213-218`). Refuses to delete the active session. |
| Model | `lib/models/transcript.dart` | `TranscriptSegment` (id, text, startMs, endMs, isFinal), `TranscriptSession` (id, title, locale, startedAt, endedAt, segments, interrupted; `withSegment` replaces a provisional segment with the same id and never a final one), `TranscriptionStatus` with eight states and their labels (idle "Ready to listen", preparing "Preparing Chinese transcription", recording "Listening", paused "Paused · microphone off", interrupted "Recording interrupted", stopping "Saving transcript", completed "Transcript saved", failed "Recording stopped"). |
| Passage splitting | `lib/services/transcript_chunks.dart` | Splits each segment at `。！？!?；;` and newlines, and at `，,、：:` or a space once a chunk reaches 40 UTF-16 units. Chunk ids are `segmentId/offset`. Tested in `test/transcript_chunks_test.dart`. |
| Native service | `ios/Runner/TranscriptionPlugin.swift:180-575` | `LiveTranscriptionService`: checks `SpeechTranscriber.isAvailable` and `supportedLocales` (filtered to `zh`), reserves the locale and installs assets through `AssetInventory`, asks for record permission, sets `AVAudioSession` to `.playAndRecord`, mode `.measurement`, `.defaultToSpeaker`, taps `AVAudioEngine`'s input, converts to `SpeechAnalyzer.bestAvailableAudioFormat`, and feeds `AnalyzerInput` through two bounded queues (128 buffers each; a dropped buffer stops the session with a "gap" error instead of losing audio silently). Transcriber options: `.volatileResults`, `.audioTimeRange`, no `.fastResults`. Each result replaces overlapping provisional segments; final results are saved before the UI hears of them. Stop finalizes with a 15 second timeout. Interruptions, route changes and media resets mark the session interrupted and stop it; it never restarts the microphone by itself. Pause deactivates the audio session. |
| Store | `TranscriptionPlugin.swift:38-87` | One JSON file per session in `Library/Application Support/Transcripts/<UUID>.json`, final segments only, atomic writes, `completeUntilFirstUserAuthentication` protection, the folder excluded from backup. Opening the store marks any unfinished session interrupted. Ids must be UUIDs (path safety). Tested in `ios/RunnerTests/RunnerTests.swift`. |
| Translation | `TranscriptionPlugin.swift:577-629`, `lib/data/transcript_translation_provider.dart` | Method channel `acquiro/translation`: `resourceStatus` (`LanguageAvailability` zh-Hans or zh-Hant to en: ready, downloadRequired, unavailable), `prepare` (a SwiftUI sheet with `.translationTask` that calls `prepareTranslation`, Apple's download prompt, Cancel), `translate` (an installed-only `TranslationSession`, one per locale and mode, `.highFidelity` for Fluent on iOS 26.4 and later, `.lowLatency` for Fast). Dart side: a serial queue, a 128-entry LRU cache keyed by locale and text, cleared when setup succeeds, and a wait before translating provisional text (250 ms after sentence-final punctuation, 800 ms otherwise) that is abandoned if the passage changes. |
| Word audio | `lib/services/word_audio_service.dart`, `ios/Runner/WordAudioPlugin.swift` | `AVSpeechSynthesizer` with Mandarin voices; voice id in `mandarinVoiceId`. Already ported. |

### 1.3 Data, assets and persisted state

No bundled audio or speech assets. The speech model and translation languages are system assets that Apple downloads and shares between apps.

| Persisted | Where | Swift status |
| --- | --- | --- |
| `transcriptFontSize` (20), `transcriptEnglishFontSize` (16), `transcriptShowPinyin`, `transcriptToneColoring`, `transcriptShowTranslation` (false each), `transcriptTranslationMode` (fast) | `shared_preferences`, `lib/main.dart:53-72, 281-305` | Decoded and stored by `ExtendedSettings` (`SettingsKit/ExtendedSettings.swift:19-24, 95-100`) since slice 13. Read-only today; Listen needs setters. |
| `mandarinVoiceId` | `shared_preferences` | Used by word audio since slice 33. |
| Saved transcripts | `Application Support/Transcripts/<UUID>.json` | Counted, never written, by `MigrationKit/TranscriptInventory.swift`. Format recorded in [swift-migration.md](swift-migration.md) and [swift-migration-runner.md](swift-migration-runner.md). |
| Translation cache, live session | Memory only | Nothing to migrate. |

### 1.4 Permissions and Info.plist

| Key | Flutter value | Swift |
| --- | --- | --- |
| `NSMicrophoneUsageDescription` | "Acquiro uses the microphone to transcribe Chinese speech while you listen and look up words." (`ios/Runner/Info.plist:35-36`) | Missing. Add under `info.properties` in `swift/project.yml`. |
| `UIBackgroundModes` = `audio` | `ios/Runner/Info.plist:60-63` | Missing. Needed so recording continues with another app open or the screen locked. |
| `NSSpeechRecognitionUsageDescription` | Absent | Keep absent. SpeechAnalyzer runs on-device and does not use the `SFSpeechRecognizer` authorization. |

The microphone prompt appears when the user first taps Start, not at launch. Flutter uses `AVAudioSession.requestRecordPermission`, deprecated since iOS 17; Swift should use `AVAudioApplication.requestRecordPermission()`.

### 1.5 Network use

The app itself sends nothing for Listen. Apple may download the Mandarin speech model (on first Start, through `AssetInventory`) and the Chinese–English translation languages (in Transcript settings, through Apple's own prompt). After that both work in airplane mode. The only app-made requests involving transcript text are AI tools in the definition sheet when a cloud provider is chosen, which [swift-ai-privacy.md](swift-ai-privacy.md) already covers ("the transcript passage for spoken Mandarin").

### 1.6 Third-party packages and their replacements

Listen uses no third-party package. Flutter's pieces map like this:

| Flutter | Swift |
| --- | --- |
| `flutter_riverpod` controller, method and event channels | An `@Observable` model in the app holding a package state machine; `AsyncStream` for results |
| `go_router` `/listen` routes | A `Tab` and a `NavigationStack` |
| `shared_preferences` transcript keys | `SettingsKit` (`ExtendedSettings`) |
| Native Speech, AVFoundation, Translation code in Runner | The same frameworks, in app-target adapters behind package protocols |
| Clipboard copy | `UIPasteboard` |
| Recording capsule above the tab bar | `tabViewBottomAccessory` (iOS 26), a stock component |
| SwiftUI form over a channel (`NativeFormSheet`) | A plain SwiftUI `Form` sheet |

## 2. What the Swift app already has

| Piece | Where | Carries over |
| --- | --- | --- |
| Word audio | `WordAudioKit` (voices, `WordSpeaker` protocol, `WordAudioPlayer`, Flutter's messages), `swift/App/Audio/AVSpeechWordSpeaker.swift`, the pronounce button, More → Audio (`swift/App/More/AudioSettingsView.swift`) | Complete. Nothing to add for Listen. |
| Audio session | `swift/App/Audio/WordAudioSession.swift` | The comment already reserves this file as the one owner of `AVAudioSession`, and it already leaves a `playAndRecord` session alone. Listen should take it over as the single coordinator so tapping the pronounce button during a recording does not end it. |
| Tabs | `swift/App/Shell/AppShell.swift` | `AppTab` says Listen goes before More. |
| Transcript settings | `SettingsKit/ExtendedSettings.swift` | Stored values and decoding exist; setters do not. |
| Legacy transcripts | `MigrationKit/TranscriptInventory.swift` | Validates the Flutter format in place. The decoder struct is private and can serve as the model for the real one. |
| Lookup | `swift/App/Lookup/LookupModel.swift`, `DefinitionSheet.swift`, `WordPeekCard.swift` | Segmentation, the sheet, and hold-to-peek are reusable, but `WordSelection` requires a `VerseReference` and `verseText`. It needs a source that can be a verse or a transcript passage. |
| AI | `AIKit/AITypes.swift:35-59`, `AIPrompt.swift:79-81` | `isTranscript` and the "spoken Mandarin" prompt are already ported. |

## 3. Offline and privacy

- **Offline.** Reading and dictionary lookup stay offline, and so does Listen once the model is installed: speech is recognized on the phone and there is no cloud fallback. The first session needs a network connection if Apple has not installed the Mandarin model yet. Translation needs a one-time language download. Neither is app traffic, but a fresh phone in airplane mode cannot start Listen until it has been online once. The welcome and settings texts already say so; keep them.
- **Audio.** No audio is written to disk. Only final transcript text and session details (title, locale, start and end times, interrupted flag) are saved. Provisional text is shown but not saved.
- **Background recording.** With `UIBackgroundModes` audio, recording continues in other apps and on the lock screen until Stop or an interruption. iOS shows its own microphone indicator. App Review guidelines 2.5.4 and 2.5.14 ask for consent and a visible indication; the recording bar and Stop cover that.
- **Files.** Transcripts are protected until first unlock (so a locked phone can keep writing) and, in Flutter, excluded from backups. See decision 2.
- **Privacy Policy.** The Flutter policy's "Microphone, transcription, and translation" paragraphs (`assets/legal/privacy_policy.txt:19-23`) are true for a Swift Listen built as proposed. Its general line about device backups holds whichever way decision 2 goes. Its claims about API keys in "local app preferences" and saved verses kept "only for the current app session" are already false for the Swift app; that blocker in [swift-rewrite-plan.md](swift-rewrite-plan.md) ("Before any release") stays and gains no new work beyond rereading the Listen paragraphs.
- **swift-ai-privacy.md.** No change needed now. It already names transcript passages. When slice 53 wires transcript lookup into the AI section, check that the passage sent is the chunk the word is in (the verse equivalent), not the whole session.

## 4. Proposed slices (group E)

Logic slices use Claude Sonnet 5.5 at high effort; UI slices use Claude Opus 5.5 at medium effort. Each is one `swift-rewrite/NN-name` branch and one PR into `swift-native-rewrite`. Slice numbers are proposals; the PR number is the source of truth.

| Slice | Kind | Content | Depends on |
| --- | --- | --- | --- |
| 48 listen-model | Logic | New `ListenKit` target. `TranscriptSegment`, `TranscriptSession` (Codable in Flutter's JSON shape), `withSegment`, `plainText`, `TranscriptionStatus` with Flutter's labels, `TranscriptChunks` (port of `transcript_chunks.dart`, tested against the Dart test cases), timestamp and session-date formatting. Setters for the six transcript settings in `SettingsKit`. | none |
| 49 listen-store | Logic | `TranscriptStore` in `ListenKit`: one file per session in `Application Support/Listen` (not `Transcripts`), final segments only, atomic writes, `completeUntilFirstUserAuthentication`, UUID-only ids, unfinished sessions marked interrupted on open, newest first. A one-time copy of readable legacy sessions from `Transcripts` into the new folder, leaving the originals untouched. Port the two RunnerTests. | 48 |
| 50 listen-session | Logic | `ListenSession` state machine in `ListenKit` over a `SpeechEngine` protocol, with a fake engine: prepare, start, pause, resume, stop with the 15 s finalize timeout, fail (keep final text, mark interrupted), result merging (a result replaces overlapping provisional segments), save before publishing, interruption and route-change rules, refuse deletion of the active session. Tests drive the fake through every state. | 48, 49 |
| 51 speech-adapter | Logic | App target: `AppleSpeechEngine` over `SpeechTranscriber`, `SpeechAnalyzer`, `AssetInventory` (download progress), `AVAudioEngine` and `AVAudioConverter` with the bounded queues; `AVAudioApplication.requestRecordPermission`; `WordAudioSession` becomes the one audio-session coordinator (`.playAndRecord`, `.measurement` while recording; word audio keeps working). Add `NSMicrophoneUsageDescription` and `UIBackgroundModes` audio to `project.yml`. Compiles only; behaviour is a device check. | 50 |
| 52 listen-tab-ui | UI | The Listen tab between Search and More: welcome and unavailable states, locale menu, Start, preparing progress and the download note, Pause and Resume, Stop and save, error notice with Retry, the privacy line. The live transcript list with timestamps, following, and "Return to live · N new". Plain text, no lookup yet. Refresh from the engine when the app becomes active. | 51 |
| 53 transcript-lookup | UI | `WordSelection` gets a source (verse or transcript passage); Save verse hidden, context label "Transcript · m:ss", AI asks with `isTranscript`. Tap and hold-to-peek on transcript words with transcript pinyin and tone settings; an open sheet stops following. Lookup on provisional text as in Flutter. | 52 |
| 54 recording-bar | UI | `tabViewBottomAccessory` while recording outside Listen: status, "Return to transcript", Stop. The reader keeps the tab bar while recording. | 52 |
| 55 saved-transcripts-ui | UI | Saved transcripts list (active session hidden, passages count, interrupted mark, refresh, Retry), the saved transcript screen with Copy and Delete (confirmation), load Retry. | 49, 53 |
| 56 translation-core | Logic | `TranscriptTranslationQueue` in `ListenKit` over a `Translator` protocol: serial, 128-entry LRU keyed by locale and text, cleared on setup, the 250/800 ms wait for provisional text, cancellation when the passage changes. App adapter over `LanguageAvailability` and `TranslationSession` (Fast and Fluent). | 48 |
| 57 transcript-settings-ui | UI | Transcript settings sheet: font sizes, tone colouring, pinyin, English translation, translation quality, the readiness row with Download and Retry setup through `.translationTask`. The English line under each passage ("Translating…", errors). | 52, 56 |
| 58 gate-5 | Gate | `swift/build-device` install; group E checks added to [swift-pending-checks.md](swift-pending-checks.md), drawn from [ios-transcription-testing.md](ios-transcription-testing.md) (permission denied, locales shown, airplane mode after setup, revisions not duplicated, Bible while recording, lock screen for ten minutes and a full lecture, call interruption, route change, force quit, delete, word audio during recording, translation download and offline). Left open for the owner. | all |

### Slice 49 as built

`TranscriptStore` and `importLegacySessions(from:)` (`ListenKit/TranscriptStore.swift`, `LegacyTranscriptImport.swift`) follow the row above. Where the build chose or differs from the plan:

- **The caller picks the folder.** The store never builds `Application Support/...` itself, and `init` throws `legacyFolder` for a folder named `Transcripts` (any case), so the migration constraint is enforced and not just documented. The app passes `Application Support/Listen`.
- **Backups.** The folder and files are left in device backups, per the owner decision below. A test pins that `isExcludedFromBackup` is not set; do not add it. Files keep Flutter's protection (`completeUntilFirstUserAuthentication`, atomic writes); the Mac cannot read protection back, so the test pins what the store asks for.
- **Ids are `UUID`s.** The ported path-safety test cannot ask for `"../other"`; it checks that no such id can be made and that delete reaches nothing outside the folder. A file whose inner id differs from its name is not a session: `list()` skips it, `read` throws `unreadable`, and it is left on disk.
- **Call the store off the main actor.** `init` and `list()` read and decode every session synchronously; with hundreds of long lectures that hitches the UI. Slices 50 and 52 must open it and list on a background task.
- **`list()` is more forgiving than Flutter's.** Flutter's throws on the first bad file; this one skips it. It throws only when the folder cannot be listed.
- **Whole seconds.** `TranscriptSession` drops the fraction from `startedAt` and `endedAt` in its initializer and decoder, because the file cannot hold it. A session made with `Date()` equals the one read back, so slice 50's tests can compare them. `ending(at:interrupted:)` and `keepingOnlyFinalSegments()` are the model's two new operations, used by the store and meant for slice 50's stop and save.
- **Newest first** sorts by `startedAt`, then id, so equal starts are stable.

The legacy copy, decided against the slice 48 review:

- **Validation is decoding.** A file is copied when it is named `<UUID>.json`, decodes as `TranscriptSession` and holds the id in its name. This is not `TranscriptInventory`'s count (which ignores the inner id, empty locales, backwards ranges and zone-less dates, and calls a file with no `segments` or `interrupted` malformed). MigrationKit is unchanged; the "readable" count on the status screen can differ from what the copy takes. The report says why each file was skipped: `notASessionFile`, `alreadyPresent`, `previouslyImported`, `unreadable`, `malformed`, `idMismatch`.
- **Bytes, not re-encoding.** The destination has the original bytes. The one exception is a session with no end time: it is closed as interrupted at the time of the copy, as the Flutter plugin would have done at its next open and as opening the store does, so it never shows as unfinished while nothing is recording.
- **Never overwrites, and does not resurrect.** An existing Swift file is left alone. The ids copied are kept in `legacy-import.json` in the Listen folder (not a session; `list()` ignores it), so a transcript the owner deletes is not copied again at the next launch. Skipped files are not recorded and are looked at again, which also covers files unreadable before first unlock. If the record itself cannot be read, the worst case is one deleted session returning once.
- **When to call it.** At launch after the store opens, with `Application Support/Transcripts`. A missing folder is an empty report, a folder that cannot be listed throws (try again next launch), and pointing it at the store's own folder throws `sameFolder`. Not wired into the app yet.

### Slice 50 as built

`ListenSession` and the `SpeechEngine` seam (`ListenKit/ListenSession.swift`, `SpeechEngine.swift`, `TranscriptStoring.swift`, and the merge in `TranscriptSegment.swift`) are the Flutter `LiveTranscriptionService` and `TranscriptionController` without Apple's frameworks. Nothing here has run against a real recognizer; the fake engine is the only proof, and the gate is where speech is first heard.

**Shape.**

- `SpeechEngine` is `Sendable` with `nonisolated async` methods: `capabilities`, `prepare(locale:progress:)`, `start(locale:) -> AsyncStream<SpeechEvent>`, `pause`, `resume`, `stop`, `cancel`. The contract is written on the protocol. The ones slice 51 must keep: the event stream never drops (unbounded) and each `start` returns its own; `stop` delivers the remaining results and then finishes the stream; `cancel` is always safe, ends any call in flight (`prepare`, `start`, `pause`, `resume`, `stop`) and finishes the streams; the engine never restarts the microphone itself; and a `prepare` waiting on the permission prompt or a download must end on `cancel()`, because it need not notice task cancellation. The session guarantees in return that `pause`, `resume` and `stop` are never in flight together (one at a time, in the order asked, a stop requested during a pause or resume going after it), so the engine needs no guard against overlap, and that `cancel` and `capabilities` may overlap anything. **Locale reservation:** the engine owns it, holds at most one locale, releases the previous one when it prepares another, and releases it in `cancel()`. The session calls `cancel()` after a failure and after an abandoned `prepare` or `start`, not after `stop` or a successful standalone `prepare`, so a reservation can outlive a finished session; that is intended (the next session reuses it) and bounded to one locale.
- `SpeechEvent`: `result`, `interruptionBegan`, `interruptionEnded`, `routeChanged(reason)`, `mediaServicesReset`, `failed(error)`. The rule for which route changes end a session (the four Flutter lists) lives in the session, as `SpeechRouteChangeReason`, so it is tested; the adapter only translates the notification.
- `SpeechEngineError` has the readiness kinds apart (`permissionDenied`, `deviceUnsupported`, `localeUnsupported`, `modelNeedsDownload`) and the ones that end a recording (`audioUnavailable`, `audioGap`, `invalidTimestamp`, `failed`), plus `endedUnexpectedly`, which only the session raises. Its texts are Flutter's where Flutter had one.
- `SpeechResult` is milliseconds with the plugin's checks built in. `SpeechResult(text:startSeconds:endSeconds:isFinal:)` rejects non-finite values, a negative start, an end before the start and an end that overflows, which is exactly what the plugin threw "invalid audio timestamp" for. An adapter that gets `nil` yields `.failed(.invalidTimestamp)`.
- `ListenSession` is `@MainActor`. Why: it is what the tab, the recording bar and the lookup sheet read, so an `@Observable` wrapper (slice 52) reads it without a hop; the engine and the store are the parts that must not run on the main actor and they do not. An `actor` would add a hop to every read for nothing, since no work inside is slow. The price is re-entrancy: every `await` can be followed by another call, so four mechanisms keep things ordered (next list). Publishing is `snapshot` plus `updates()`, an `AsyncStream` of whole-state `ListenSnapshot`s (newest only by default).
- `TranscriptStoring` is the store as `async` calls, and `TranscriptStoreHandle` is an actor over `TranscriptStore`. File I/O therefore runs on the actor's executor, saves of one session land in the order asked, and `TranscriptStoreHandle.open(directory:)` constructs the store (which reads every session at open) off the main actor. Open it once at launch; a second open during a recording would close the live session as interrupted.

**How it stays ordered** (review fixes; each has tests that fail without it):

- **A generation per session.** The event consumer, the finalizing stop, the stop timer and every pause or resume remember the generation they began in and do nothing after an `await` if a newer one has begun, so a late result, a late `pause` return or a late finish from a session that failed cannot touch the one that replaced it.
- **One lane for engine commands, per session.** `pause`, `resume` and the finalizing stop run one at a time. A stop (or an interruption's stop) requested during a pause or resume waits for it, so a `resume` that finishes late cannot leave the microphone on behind a completed session. `fail` only cancels the engine and is never behind the lane, so a stop the engine never answers still times out; the 15 s count starts at the request.
- **One save chain.** Each save waits for the previous one of the session, so the order does not depend on task priority (the actor only serialises execution, and `TranscriptStoring` now says so). The closing save of a failure or a stop is always the last word on the file, as Flutter's was by awaiting the pending save.
- **`stop()` settles.** It returns only when the session is `completed`, `failed` or `idle`, whoever began the ending: a second `stop()` during an interruption's stop, or during the timeout's failure save, waits too. After `await stop()` the status is never `stopping` and a new `start` is allowed.

**Rules kept from Flutter**, each with a test: one session at a time (`start` throws `alreadyActive`, also for two calls in the same turn); final text is saved before it is published (provisional text is published at once and never saved); the session file is written when the session starts, at every final result, at stop and on failure; stop finalizes with a 15 second limit (`finalizeTimeout`, on an injectable clock) and a timeout fails the session keeping what was saved; failure keeps final text, drops provisional text, ends and marks the session interrupted and saves, and says so if that save fails too; an interruption, a media reset or one of four route changes while recording or paused marks the session interrupted and stops it through the finalizing stop, and results the engine still holds are kept; interruptions while stopping are ignored; an interruption ended never restarts the microphone; the active session cannot be deleted; a refused pause keeps recording and a refused resume stays paused, each with the error shown; and a result merges by Flutter's rule (it replaces the provisional segments it overlaps or starts with, a final segment is never replaced or duplicated, ids are `<session UUID>:<startMs>`).

**Where it differs from Flutter**, and why:

- **Failures are state, not exceptions.** `start`, `prepare`, `pause`, `resume` and `stop` do not throw for a failed recording; the status is `failed` and `snapshot.error` says why (a `ListenError` with a kind, so the UI can offer Settings for `permissionDenied`). They throw only `alreadyActive` and, for `deleteSession`, `cannotDeleteActiveSession`. Flutter's controller did the same thing by catching the channel error into state.
- **Cancellation is new.** Flutter could not cancel. Cancelling the task that called `start`, or calling `stop`, at any point before recording begins (preparing, while the new session's file is being written, or while the engine is starting) returns to `idle`: `engine.cancel()` is called at once (not only after `prepare` returns, so an engine stuck on a prompt or download is freed), the session file this start created is deleted, and the engine is never left running. After recording begins only `stop` ends it: cancelling a caller (a view going away) never drops a recording or fails a stop part-way through saving. Flutter threw "Please wait" from `stop` during preparing.
- **A storage failure fails the session, with the text still shown.** A final result that cannot be written stops the recording as Flutter does, and the session retries the save once as it closes. The in-memory text stays in the snapshot beside the error so the user can still read and copy it. The error says what happened: if the closing save worked, "Transcript saving failed: … The transcript was saved when the recording stopped." (`saveFailure` is nil); if it failed too, "Transcript saving failed: …" and `saveFailure` is set, meaning the text shown may not be on disk. Flutter showed the same text because it never rolled back the in-memory session.
- **The first save failing means the microphone never starts.** The session file is created before `engine.start`, as in Flutter, and if it cannot be created the engine is not started.
- **An engine that fails in `start` leaves an empty, interrupted session on disk**, as Flutter does. It is not cleaned up here; slice 55's list shows it as "0 passages · interrupted".
- **A finished session deleted while it is on screen returns the session to `idle`.** Flutter cleared the session and left the status at `completed`.
- **Results that change nothing are neither saved nor published.** Flutter saved after an empty final result with nothing to clear.
- **`endedUnexpectedly`.** An event stream that finishes while the session expects results is a failure. Flutter's results task finishing by itself did nothing.
- **`modelNeedsDownload` has a text of its own** ("The Chinese speech model has to download first. Connect to the internet and try again."). In Flutter a failed download surfaced Apple's error message.
- **`capabilities()` is on the protocol.** The Flutter plugin had it, and the Listen welcome state and the locale menu need it. It was not in the slice 50 brief, so slice 51 should say if it wants it somewhere else.
- **Sequence numbers.** Flutter numbered events so Dart could drop stale ones across a channel. In process there is one ordered stream, so only `ListenSnapshot.sequence` remains, for views. The app-becomes-active refresh has nothing to refresh; the model reads `snapshot`.
- **What stays in slice 51:** the two bounded 128-buffer queues and the format conversion (they report `audioGap`), the audio session, permission, the `AssetInventory` install, and posting the notifications as events.

48, 49, 50 and 56 can run in parallel once 48 lands. 53, 54 and 57 can run in parallel after 52.

### Risks

- **Nothing about recognition can be checked off the phone.** No simulators, and SpeechAnalyzer needs real hardware. Slices 51 to 57 compile on the Mac; whether speech is recognized at all is first seen at the gate. Keep the engine behind the protocol so the state machine is fully tested with the fake.
- **Long locked sessions are unproven** in Flutter too ([ios-transcription-research.md](ios-transcription-research.md), "Background behavior"). The gate must include a ten-minute lock and, when convenient, a full lecture.
- **Audio session conflicts.** Word audio sets `.playback` today. If it ran during a recording it would break capture; slice 51 must land the coordinator before the tab is usable.
- **Migration folder.** Writing into `Application Support/Transcripts` would make a fresh Swift install look like a Flutter one ([swift-migration-runner.md](swift-migration-runner.md), "Constraint on the future Listen store"). Slice 49 uses its own folder.
- **Lookup on provisional text** can show a definition for a word the recognizer later changes. Flutter allows it and drops the highlight when the passage text changes; the port should do the same, not move the selection.
- **Whole-file rewrites.** Each final result rewrites the session file. An hour is roughly a few hundred to a thousand segments, tens of kilobytes, so this is acceptable; it is the same as Flutter.

## 5. Owner decisions

**Decided 2026-11-21 (orchestrator, owner's phone runs iOS 27.2.1):** both recommendations are taken: raise the deployment target to iOS 26.4 (done in slice 51, with the conventions note updated), and include the Swift `Listen` folder in backups (slice 49).

Everything else follows Flutter. Two choices are worth asking about.

1. **Fluent translation needs iOS 26.4.** `TranslationSession`'s `preferredStrategy` is iOS 26.4 and later, but the app's minimum is iOS 26.0, and [swift-conventions.md](swift-conventions.md) says there are no availability fallbacks. Recommendation: raise the deployment target to iOS 26.4. Why: this is a personal app, iOS 26.4 shipped in spring 2026, so if the owner's phone runs 26.4 or later nothing is lost, and it keeps the no-fallback rule true instead of adding the app's first `#available`. The alternative is one written exception in slice 56.
2. **Should saved transcripts be in device backups?** Flutter excludes them, with no reason recorded, so a new phone or a restore loses every transcript; [swift-migration.md](swift-migration.md) already lists "transcript export/recovery expectations" as open. Recommendation: include the Swift `Listen` folder in backups. Why: transcripts are the user's own notes, small text files, and iCloud and encrypted Finder backups protect them; losing a term's lectures on a phone swap is the worse outcome. If the owner prefers Flutter's behaviour, slice 49 sets the exclusion flag instead, and the Privacy Policy's general line about backups fits either way.

Not a decision, noted for completeness: Flutter has no Bible or chapter read-aloud. A "read this chapter" feature with `AVSpeechSynthesizer` would be new work outside 1:1 and is not proposed.
