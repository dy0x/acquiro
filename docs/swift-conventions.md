# Swift conventions

Develop on feature branches from `master`, with PRs targeting `master`.

These apply to everything under `swift/`.

## Layout

- `swift/Packages/AcquiroCore`: domain logic with no UI imports. Targets: `LookupKit` (`WordLookupSession`, Word lookup in any `LookupText`, a verse, a paragraph or a transcript line: segmentation, tap and hold rules, the single character offered while the dictionary opens, reveal requests, stale-result rejection and chapter stepping; which host, the reader or Listen, presents the definition, closing a word whose host leaves the screen and running work held for its sheet to close; `LookupBlock`, one text view's lookup texts, which the session makes, keeps and forgets: segmentation retried once and kept on each text's newest result, which verse of a paragraph a point is in, pinyin and highlight where the view draws them, taps and holds, and the accessibility actions, with the text view measuring only where the finger is; and the word selection with its source, what the AI tools are sent for it and what Save word stores), `BibleKit` (books, references, verses, text parsing), `DictionaryKit` (lookup, segmentation, pinyin), `SettingsKit` (`Preferences`, the one observable record of the reader's choices, with each feature's view of them; themes as data; the hold card's placement and hold state; and `ReaderLayout`, the reader's arrangement for the window's size class and width: stacked or side-by-side verses, the text column cap, the row cap holding both side-by-side columns, the definition as a bottom sheet or side panel, and the left-to-right order of the texts and the panel from the Verse order and Dictionary side preferences; and where the recording controls show: the bar, the floating island or the transcript column beside the reader, on the side away from the panel), `LibraryKit` (saved verses, saved words, search history, and `ReadingContexts`, the owner of Reading, the study tabs and every place), `CredentialsKit` (Keychain), `MigrationKit` (Flutter import runner; see [swift-migration-runner.md](swift-migration-runner.md)), `SearchKit` (verse search over a prebuilt, `Sendable` index; matches Flutter's literal substring search, plus a Go to target when the query is a passage reference), `ReaderKit` (`Reader`, the reader once the Bible is loaded: its reading contexts, the English beside the Chinese and its loading, the search match it highlights, the layout a chapter is shown in, and the toolbar; and loading the Bible texts through `BibleTexts`, the bundle in the app and a folder in tests, with `ReaderLoad` for the load phase and Try Again), `AboutKit` (acknowledgements and legal text as data), `AIKit` (parsers for the structured parts of AI answers, and the AI core: prompts, OpenAI and DeepSeek requests over an `AITransport`, the answer cache, and `AIAnswerLoader` for the definition sheet's AI section; see [swift-ai-privacy.md](swift-ai-privacy.md) for what it sends), `ListenKit` (`Listen`, what the Listen tab, the recording bar, the Live Activity and the saved transcripts read and call, over a `SpeechEngine` and a transcript store passed in; Listen's transcript model in Flutter's JSON shape, `TranscriptLines` shared by reading, lookup and the Live Activity, with incremental line splitting and display cleanup, timestamp and date formatting, the transcript store with the one-time copy of Flutter's saved sessions, and the recording state machine `ListenSession` over a `SpeechEngine` protocol, the transcript translation queue over a `Translator` protocol, and `TranscriptSettingsModel` for the Transcript settings sheet and the English line; see [swift-listen.md](swift-listen.md)), `ImageSearchKit` (the Images section's search: Bing, Wikipedia and Wikimedia Commons over an `ImageSearchTransport`, dictionary fallback queries, and `ImageLookup` with the on-device plan; see [swift-images.md](swift-images.md)). Each has its own test target.
- `swift/App`: the SwiftUI app. It depends on the package. The package never imports SwiftUI or UIKit.
- `swift/LiveActivity`: the widget extension, which shows the Live Activity for a recording (see [swift-listen.md](swift-listen.md), issue 150). `swift/Shared` holds the files both the app and the extension compile.
- `swift/project.yml`: the XcodeGen spec. The `.xcodeproj` is generated and ignored. Add files by putting them in the folders; do not edit the project by hand.

## Rules

- Make invalid states unrepresentable. Use types for references, books and chapters, not strings and integers passed around. Parse once at the boundary.
- Swift 6 language mode with complete concurrency checking. Fix warnings; do not silence them.
- Use SwiftUI and stock system components: `TabView`, `NavigationStack`, `.sheet`, `Menu`, `.alert`, toolbars and SF Symbols. Do not reimplement glass with blur. A custom surface needs a reason that is written down.
- The iOS 26.4 minimum (raised from 26.0 in slice 51 for Fluent translation) means no availability fallbacks.
- Text data comes from `assets/data` and is read, not copied. Do not hand-edit Bible text; see [agent-verification.md](agent-verification.md).
- Persist through `SettingsKit`. Views do not touch `UserDefaults` or the Keychain.
- For historical behaviour, read the Dart implementation on `archive/flutter-build`. Owner parity acceptance is recorded in the parity audit.
- A behaviour change updates its feature doc (`docs/swift-<feature>.md`, such as [swift-listen.md](swift-listen.md)) in the same PR.
- A deliberate difference from Flutter goes in the [parity audit](swift-parity-audit.md)'s behaviour map, the one record of them. Since parity was accepted, this replaces the rewrite plan that ADR 0003 names.

## Verifying

- `swift/verify` runs the package tests on the Mac and compiles the app and its UI tests for iOS unsigned. `swift/verify --fast` runs only the tests. Both print the aggregate across every Swift Testing run and top-level XCTest suite, or the failures, and keep the full log in `swift/build/package-tests.log`. Run it before every PR.
- Tests are for consequential failures: Bible text integrity and references, dictionary results, persistence, migration. Compare with the Flutter app's output where possible. Do not add tests that restate the implementation.
- `scripts/build-local` builds a signed Release build and installs it on the owner's iPhone as `com.dyox.acquiro.dev`, replacing the Flutter "Acquiro Dev" build there. It never touches the TestFlight app. Use it only at a gate or when told to.
- Never boot simulators. Anything that depends on how the app looks or feels on the phone stays a device check, listed at the gate. Checks added after a gate's build go in a new section of that gate's doc, naming the issues.

## Identity

| Build | Bundle ID | Name | Icon |
| --- | --- | --- | --- |
| Swift development (replaces the Flutter dev build on the phone) | `com.dyox.acquiro.dev` | Acquiro Dev | `AppIconDev` |
| Its widget extension (Live Activity) | `com.dyox.acquiro.dev.LiveActivity` | | |
| Production release | `com.dyox.acquiro` | Acquiro | `AppIcon` |

The team is `HB9AQ5KD6B` with automatic signing. The Swift app must never use `com.dyox.acquiro` before the migration milestone; `swift/verify` fails if `project.yml` does. `project.yml` sets the app's ID once, as `ACQUIRO_BUNDLE_ID`, and the extension's ID is built from it. A release build overrides `ACQUIRO_BUNDLE_ID`, not `PRODUCT_BUNDLE_IDENTIFIER`, which would give the extension the app's ID.
