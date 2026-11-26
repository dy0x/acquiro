# Swift rewrite plan

Decision: [ADR 0003](adr/0003-native-swift-rewrite.md). Conventions: [swift-conventions.md](swift-conventions.md).

The Swift app replaces the Flutter app at 1:1 functionality, with a similar look built from native components. This is a personal iPhone tool. Android and web are out of scope. iPad is in scope before 1.0 as adaptive layouts driven by size class; iPad-only features such as keyboard shortcuts and a Mac app come after 1.0.

## Process

- Work is grouped into milestones. A milestone is a set of slices. The owner tests at the milestone gate, not after each slice.
- Each slice has its own branch named `swift-rewrite/NN-name`, cut from `master`, with its own PR into `master`. A slice PR is merged once its checks and review pass. Swift development moved to `master` on 2026-11-21. `archive/flutter-build` retains the Flutter baseline.
- The owner tests when convenient. Anything built but not yet seen on a phone is tracked in [swift-pending-checks.md](swift-pending-checks.md), and work continues to the next group without waiting.
- A gate is a final PR that is left open for the owner: a build installed on the iPhone, what works, automated results, and a checklist of iPhone checks. The owner merges it.
- UI work is done by Claude Opus 5.5 at medium effort. No simulators. Visual quality, performance and device behaviour are only claimed after they are seen on the device.

## Milestone 1: offline Chinese reader (first iPhone gate)

Goal: an installable app for judging the native reading experience.

| Slice | Content | PR |
| --- | --- | --- |
| 01 foundation | Xcode project, `AcquiroCore` package, verify script, signed install, docs. | #12 |
| 02 bible-data | Book metadata, CUV and BSB parsing, references, integrity tests against the Flutter app's data. | #14 |
| 03 dictionary | CC-CEDICT lookup, offline index built at build time, overrides, frequency, pinyin and tones. | #15 |
| 04 settings-store | Reading position, preferences, theme and font data model, persistence. | #13 |
| 05 identity | The Swift app uses the Acquiro Dev identity; verify guards the production ID. | #16 |
| 06 reader-shell | Book and chapter navigation, the reader with Chinese and English, remembered position. | #17 |
| 07 word-lookup | Tap to look up, definition sheet, pinyin and tone colours. | #19 |
| 08 reader-settings | System and reading themes, accent, fonts, text size, accessibility. | #18 |
| 09 gate-1 | Build, install, checklist ([swift-gate-1.md](swift-gate-1.md)). Left open for the owner. | this PR |

Included in Milestone 1: offline Chinese reading, book and chapter navigation, remembered position, English alongside Chinese, tap-to-lookup definitions, pinyin and tone colours, a System theme and the existing reading themes, the system font by default plus reader font choice (including Chinese fonts), text size and Dynamic Type.

Not in Milestone 1 (these exist in the Flutter app and are still to come): search, saved verses, other languages (Greek, Latin) and English versions beyond the first, audio, transcription and the Listen tab, AI features, external dictionary links, character components, word frequency views, images, settings beyond the reader's.

## Milestone 2: migration

Prove early that saved verses, positions, settings and credentials can carry over. Test a real upgrade from the Flutter Dev build to the Swift build, which share `com.dyox.acquiro.dev`, and repeat it under the production identity in a controlled scenario before any cutover. Never touch the daily TestFlight app during ordinary testing. If Keychain credentials cannot move reliably, document why and provide a re-entry path.

Contract and proposed slices: [swift-migration.md](swift-migration.md).

| Slice | Content | PR |
| --- | --- | --- |
| 12 migration-research | Persistence inventory, Keychain evidence, fixtures and rehearsal protocol. | #23 |
| 13 migration-models | Saved verses, study tabs, history and remaining settings stores before their Milestone 3 UI. | #25 |
| 14 credentials-store | Legacy Keychain reader and explicit failure states. | #24 |
| 15 migration-runner | Recoverable import, checkpoints, conflict handling and transcript adapter. | #26 |
| 16 migration-status | Inspect counts, unresolved records, retry and credential presence without secrets. Runs at launch; the reader writes only changed settings. | #27 |
| 17 gate-2 | Owner-run Dev upgrade and rollback; controlled production rehearsal before cutover. Checklist: [swift-gate-2.md](swift-gate-2.md). Rehearsal waived by the owner (no data to keep); not proved on a phone. | this PR |

## Milestone 3: remaining functionality

Grouped milestones, each with its own iPhone gate. Likely groups after group A: other languages and versions; audio and Listen; AI and external lookup; the rest of More.

Slice numbers below follow the old branch names (`swift-rewrite/NN-name`); the PR number is the source of truth. New branches are `feature/<name>` or `fix/<name>`. The proposed grouping for the word panel comes from [swift-definition-panel.md](swift-definition-panel.md).

Group A: search, saved verses and More. Gate 3, checks in [swift-gate-3.md](swift-gate-3.md).

| Slice | Content | PR |
| --- | --- | --- |
| 18 search-engine | `SearchKit`: Flutter's verse search over a prebuilt index. Package only. | #29 |
| 19 saved-verses-ui | Hold a verse to save, remove, copy or share it; a saved mark in the reader. | #31 |
| 20 search-ui | The Search tab: results with highlighted matches, recent searches, the match highlighted in the opened verse. | #32 |
| 21 more-tab | The More tab: app version, Saved Verses list, Reader settings, Data from the old app, Acknowledgements, Privacy Policy. | #30 |
| 22 gate-3 | Checklist and install. | #33 |
| 23 tab-order | Search second in the tab bar as in Flutter, with its field under the title. | #35 |

English versions. The owner needs only the CUV and the KJV.

| Slice | Content | PR |
| --- | --- | --- |
| 26 kjv-parser | `KJVParser` in `BibleKit`, tested against the Flutter parser's output (identical except Mal 4:6, which drops a stray heading). Licence notes in [licenses/kjv-text.md](data-sources/kjv-text.md). | #37 |
| 30 english-versions-ui | Bundle `kjv.txt`; English version picker in reader settings (KJV default, BSB the alternative); reading and search with the chosen version. One English version at a time; Flutter can show several. | #43 |

Group B: word study, offline. Gate 4: the build is installed and the checks are in [swift-pending-checks.md](swift-pending-checks.md).

| Slice | Content | PR |
| --- | --- | --- |
| 24 definition-panel-research | Inventory of the Flutter word panel and a grouping of what is left. Documentation only. | #36 |
| 27 components-data | `ComponentsKit`: character components from the bundled Make Me a Hanzi data (LGPL, shipped unmodified; the public-build assessment is still open). | #40 |
| 28 word-audio-core | `WordAudioKit`: Mandarin voice rules, a speaker protocol and the `AVSpeechSynthesizer` adapter. | #39 |
| 29 study-links | External dictionary links (Pleco, Wiktionary, MDBG) and the `plecoapi` query scheme. | #38 |
| 31 panel-sections | Section state in `LookupModel`, Save verse in the sheet header, External sources under Meaning. | #42 |
| 32 characters-ui | The Characters section and the Meaning/Characters picker. | #44 |
| 33 word-audio-ui | The pronounce button and More → Audio. | #45 |
| 34 gate-4 | Install and the group B device checks. | this PR |

Group C: AI tools in the panel. Details in [swift-definition-panel.md](swift-definition-panel.md) section 3.2.

| Slice | Content | PR |
| --- | --- | --- |
| 35 ai-text-parsers | `AIKit`: labeled sections, sentence breakdown and example pair parsers, and inline bold segments, tested against the Dart output. No provider or network code. | #47 |
| 36 ai-core | `AIKit`: prompts, OpenAI and DeepSeek requests over an `AITransport`, error messages, the 128-entry cache with shared in-flight requests, keys read through `CredentialsKit`, and `AISettingsEditor` for provider, models and the premium flag. Tested against the Dart request bodies. No UI, no Apple model. Privacy facts in [swift-ai-privacy.md](swift-ai-privacy.md). | #48 |
| 37 apple-ai | `AppleOnDeviceGenerator` over FoundationModels, and in `AIKit` the availability text, the 360-token cap and a queue that runs one generation at a time. Not wired into the app yet. | #49 |
| 38 ai-settings-ui | More → AI API: the AI Powered switch, provider, model, key entry into the Swift Keychain service, the explicit "Use the key from the old app" action, a privacy note, and `AIReadiness` for the panel. The Apple row shows slice 37's availability. | #50 |
| 39 ai-panel-ui | The AI section in the definition sheet: Flutter's tool picker, each tool's answer with bold kept, loading, errors with Retry, setting hints with a way to More → AI API, cancellation when the word, tool or section changes or the sheet closes (`AIAnswerLoader`), the AI-off note in Meaning, and the app's one `AIService` with the Apple model. Keys are read again whenever the app becomes active. | #51 |
| 40 hold-peek | Hold a word in the reader for a small floating dictionary card (Flutter's `WordDefinitionOverlay`): haptic, the word marked, slide to other words, gone on release. A UIKit long press on the verse text; the verse menu moves to the verse number's column and the English line. Placement maths and the hold's state (`PeekCardPlacement`, `PeekHold`) in `SettingsKit`, tested. | #55 |
| 41 ai-defaults-retry | From the owner's first phone test of the AI section. AI Powered features is on by default with the Apple on-device model when that model can be used (computed when settings are read, never saved; a saved value always wins; Flutter's default is off, the one deliberate difference). Examples: the on-device model is asked once more by itself when the first answer has no example sentence, `ExampleSentences.parseTolerant` reads the shapes models give instead of `Source:`/`English:` lines (the strict port of Flutter's parser stays for the Dart fixtures), and the failure shows "Could not generate example sentences." with Retry instead of Flutter's "Switch tabs and return to try again." | #54 |
| 42 accent-palette | From the owner's round 1: sixteen more accents, eight standard and eight pastel, after Flutter's five (unchanged). Each accent has a text shade per page kind that reaches 4.5:1 on every surface it is drawn on, and a picker swatch; a pastel is its own text on dark pages and is deepened on light and sepia ones (`ReaderAccent`, tests over every accent and theme). The picker groups Classic, Standard and Pastel, draws each chip as it shows on the current page, marks the choice with a ring, checkmark and bold name, and has a live preview. No free colour wheel, since contrast could not be guaranteed. | #56 |
| 43 in-app-safari | From the owner's round 1: Wiktionary and MDBG (and MDBG as Pleco's fallback) open in an in-app `SFSafariViewController` sheet over the definition sheet, dismissed with Done, instead of leaving for Safari. Pleco still opens the Pleco app when it is installed. `ExternalSourceLink.opensInApp` in `DictionaryKit` lets only `http` and `https` through, tested; a plain `.sheet` presents it so the definition sheet below is not disturbed. No bar or control tint, which iOS 26 deprecates. | #57 |
| 44 kjv-fallback | From the owner's round 1: the BSB follows the critical text and leaves out 16 verses the CUV has (Matt 17:21 and others), which read "BSB verse unavailable." under the Chinese. With a chosen version that lacks a verse, the reader now shows the KJV's text for that verse only (13 of the 16; Mark 9:44, Mark 9:46 and Romans 16:24 stay unavailable because the CUV and KJV number that text differently, `EnglishBibles.versificationMismatches`), tagged KJV (italic, and also when Show English is off and the verse is opened by a tap); a verse the chosen version has is untouched, choosing the KJV never falls back to the BSB, and a verse neither has keeps the old text. `EnglishBibles` in `BibleKit` does the pairing, `EnglishVersion.fallback`, `lineText` and `tag(for:underEveryVerse:)` in `SettingsKit` the text and tag; the app holds the KJV beside the BSB and loads both together. Search covers the chosen version only, and Copy, Share and Save carry the Chinese alone, so none of them changed. Flutter has no fallback. | #59 |
| 45 missing-parts | From the owner's screenshot of 要有: the dictionary writes `？` for a part with no Unicode character, so 有 showed a bare ？. 60 Bible characters (有 友 右 左 布 灰, 自 用 向 门 万 力 刀, 先 於 羊 ... 33,572 occurrences) get a hand-checked decomposition in the app's own `CharacterOverrides`, laid over the parsed dictionary; `dictionary.txt` stays unmodified, a test fails when an override's record stops having a `？`, and every part is checked against PingFang SC. Parts that stay unknown are drawn as a muted chip of the same size and shape, with the note "Some parts are not in the dictionary's data." and a tap that explains the gap. See [licenses/character-component-overrides.md](data-sources/character-component-overrides.md) for the list and what stays unknown. | #58 |
| 46 pastel-wash | From the owner's round 1: on Light and Sepia pages a pastel accent marks the selected word and the selected chapter with the pastel itself (its picker chip), not its deepened text shade at 12%. `AccentWash` in `SettingsKit` holds the colour and opacity for every accent and page, and the reader's verse view and `ReaderColors` both read it. Pastel opacity is 0.4 on Light and 0.7 on Sepia: the strongest that keeps every tone colour and the muted pinyin at least as readable as on the classic and standard washes and the accent text at 4.5:1, and on Sepia the least that keeps butter apart from a search match's gold. Classic and standard accents, and dark and black pages, are unchanged; the underline stays the accent text shade. | #62 |

Not built from the word panel: slow playback (declined), example sentences (Flutter has none offline; "verses with this word" is an optional offline answer, not started).

Group E: Listen and audio. Research and the full slice notes: [swift-listen.md](swift-listen.md). Logic slices: Claude Sonnet 5.5 at high effort; UI slices: Claude Opus 5.5 at medium effort. Flutter has no Bible or chapter audio, so this group is live transcription; word audio was done in group B.

| Slice | Content | PR |
| --- | --- | --- |
| 47 listen-research | Inventory of Flutter's Listen, transcription and translation, privacy facts and this slice list. Documentation only. | #63 |
| 48 listen-model | Logic. `ListenKit`: transcript session and segment in Flutter's JSON shape, status labels, passage splitting ported from `transcript_chunks.dart`, `m:ss` and session-date formatting; `TranscriptSettingsEditor` in `SettingsKit` for the six transcript settings. | #64 |
| 49 listen-store | Logic. `TranscriptStore` in `ListenKit` for a caller-chosen folder (the app passes `Application Support/Listen`, never `Transcripts`): final text only, UUID ids, unfinished sessions marked interrupted, included in backups. `importLegacySessions` copies readable Flutter sessions byte for byte, originals untouched, with a report. | #65 |
| 50 listen-session | Logic. `ListenSession`, a `@MainActor` recording state machine over a `SpeechEngine` protocol (the seam slice 51 implements), with a fake engine and tests for every transition and failure: prepare, start, pause, resume, stop with the 15 s finalize timeout, failure keeping text, result merging, save before publishing, interruptions and route changes, refusing to delete the active session. `TranscriptStoreHandle` calls the store off the main actor. | #66 |
| 51 speech-adapter | Logic. `SpeechAnalyzer`/`SpeechTranscriber` engine, model download, microphone permission, one audio-session coordinator shared with word audio; microphone usage text and background audio in `project.yml`. Implemented with issue #69. | #82 |
| 52 listen-tab-ui | UI. The Listen tab before More: start, pause, stop, locale menu, preparing and errors, the live transcript with following and Return to live. Implemented with issue #69. | #82 |
| 53 transcript-lookup | UI. Tap and hold lookup on transcript words; the selection gets a transcript source (no Save verse, "spoken Mandarin" for AI). `WordSource` and `AISelection(_:)` in LookupKit; the AI context is the passage the word is in. Implemented with issue #72. | #84 |
| 54 recording-bar | UI. A tab bar accessory while recording elsewhere: status, Return to transcript, Stop (`RecordingBar` in ListenKit). Implemented with issue #70. | #83 |
| 55 saved-transcripts-ui | UI. Saved Transcripts (list button in the Listen toolbar): saved sessions newest first with date, length, passages and an Interrupted label, the active session hidden; open one to read it with word lookup, Copy, Delete with confirmation (swipe or toolbar), Retry on load failure. Rows, delete availability and copy text in `SavedTranscripts` (ListenKit), tested. Implemented with issue #71. | #87 |
| 56 translation-core | Logic. `TranscriptTranslationQueue` in ListenKit over a `Translator` protocol: one request at a time, a 128-entry LRU cache by script and text (cleared on setup and on a mode change), the 250/800 ms wait for provisional text, cancellation, errors per passage. `TranslationReadiness` for the settings status row. `AppleTranslator` in the app over `LanguageAvailability` and `TranslationSession`, Fast and Fluent; setup is a hook for slice 57's `.translationTask`. Implemented with issue #73. | #88 (first opened as #86) |
| 57 transcript-settings-ui | UI. Transcript Settings sheet from the Listen and saved transcript toolbars (text sizes, Tone colouring, Pinyin, English translation, Fast or Fluent, the readiness row with Download or Retry setup through `.translationTask`); success turns English translation on. The English line under each passage, live and saved, keeps its English while provisional text is revised. `TranscriptSettingsModel` and `TranscriptEnglishLine` in ListenKit, tested; settings apply live, replacing slice 53's read at launch. Includes slice 56 (#86). Implemented with issue #73. | #88 |
| 58 gate-5 | Install and one owner checklist for issues #69–#74: [swift-gate-5.md](swift-gate-5.md). Left open for the owner. Implemented with issue #74. | #89 |
| 60 peek-above-thumb | Logic. Issue #76 (drag to select words) checked against Flutter: hold-and-slide from slice 40 already matches it. `PeekCardPlacement` now puts the hold card above the finger whenever 96 pt fit there, shortened, so the right thumb no longer covers the word and its frequency pills; below only near the top of the page. Implemented with issue #76. | — |

Group F: Chinese reading parity (issue #67). UI slices: Claude Opus 5.5 at medium effort.

| Slice | Content | PR |
| --- | --- | --- |
| 59 paragraph-reading | Reader settings → Layout: Verse or Paragraph, saved as `readingMode` (the Flutter key). Paragraph runs a chapter's Chinese verses together with small raised numbers inline (a saved verse's number in the accent), with tap and hold lookup per verse, pinyin, tone colours and the search match. The CUV has no paragraph marks, so `ParagraphLayout` in `BibleKit` cuts a chapter into blocks after a verse ending in 。！？ once a block passes about 150 characters, and caps a block so it stays under about 4,000 pt tall (one view each; Flutter draws the whole chapter as one). Chinese only, as in Flutter: Show English is hidden in Reader settings and keeps its value for the verse layout, and a search result that matched only the English opens its chapter in the verse layout. The remembered chapter, opening a verse and scrolling a word clear of the sheet work in both layouts, to the block holding the verse. No verse menu in Paragraph; Save verse stays in the definition sheet. Implemented with issue #75. | |
| 61 word-images | Issue #79, group D in one slice. The Images section beside AI: Apple's on-device model plans a 1–3 word English search (`ImageQueryPlanner` in AIKit, Flutter's prompt and validation); a plain dictionary meaning is the fallback; Bing first, then Wikipedia and Wikimedia Commons (`ImageSearchService` in the new `ImageSearchKit`, ported with Flutter's 13 tests); errors that say offline, timed out or unavailable, with Retry; two columns with the site under each picture, a zoomable viewer and View source in the app's Safari sheet. Details, privacy facts and a live provider check: [swift-images.md](swift-images.md). Implemented with issue #79. | |
| 66 study-tab-fixes | Issue #105, first of two slices. Dragging a study tab more than one slot now lands it there and the tabs between shift (`StudyTabs.move` accepted only one slot). `StudyTabs.replace` refuses the active tab, and Reading's hold menu disables it as the verse menu did. Host tests for both; drag and menus await [pending checks](swift-pending-checks.md). | #106 |
| 67 reader-place | Issue #105, second of two slices. `ReadingContexts` in `LibraryKit` is now the one owner of Reading, the study tabs, every place, the scroll target, undo and saving; it replaces `StudyTabsModel` and the place logic in `AppModel`, the tab strip and the verse menu ([design](swift-study-tabs-design.md)). `readingPosition` becomes a read-once seed. Undoing a replace on the tab that is now active moves the reader, Go to Pinned Tab is disabled on that tab, and a place the Bible lacks is never overwritten by scrolling or pinned. Host tests; device checks in [pending checks](swift-pending-checks.md). | #107 |
| 69 preferences | One `Preferences` module in `SettingsKit` replaces the nine flat reader keys, `settings.extended.v1`, `ExtendedSettings` storage and the AI, Listen and English-version editors. One observable record, `preferences.v1`, where a missing field means never chosen; AI settings, Listen settings, word audio and the reader read it and keep no copy, so the reloads after the import are gone (a retried import no longer leaves Listen settings stale). Unreadable data is set aside and named on the import status screen; a failed save shows one message on the settings screens. Flutter decoding moves to `MigrationKit` and fills only never-chosen fields. The `readingPosition` seed is dropped. Dev preferences reset once. Host tests. | #109 |
| 70 reader-place-reporting | Candidate 2 of the architecture review. `ReadingContexts.reportScroll(_:top:)` takes the laid-out rows (`ReaderRow`) and works out the place itself, so the top-row and offset maths is tested on the Mac. Both layouts share one `ReaderScrollPage` for the scroll container, target arrival, the offset marker and reveal scrolling. Paragraph block sizing moves to `ParagraphLayout.blocks(for:pointSize:lineHeight:)` and the Chinese line rule to `ChineseLine` in SettingsKit. A single-verse paragraph block now keeps its offset like a verse row. Host tests. | #110 |
| 71 reader | Candidate 3 of the architecture review. The new `ReaderKit` target holds `Reader`, which takes over from `AppModel` and `ReaderView`: the reading contexts, the English choice with its loading, KJV fallback, revert on failure and search index, the search match and when it clears, the layout a chapter is shown in (verse when the match is only in the English), one `open` for a chapter, saved verse or search result, and the toolbar's show and hide rule. Bible texts load through `BibleTexts` (the bundle, or a folder in tests). The English now follows the stored choice, so a retried import needs no English reload. `AppModel` keeps setup, navigation, migration status, the lookup and the fade. Host tests. | #111 |
| 74 reference-search | Issue #117 (spec #114). Typing a passage reference into Search shows a Go to row above the text matches: Chinese short and full book names, English names, OSIS codes and a fixed table of common abbreviations, numbered books, `:` or `：`, any case and spacing, chapter-only references at the chapter top. `PassageTarget` in SearchKit recognises it against the reading Bible, so a missing chapter or verse and a range such as `John 3:16-18` give none and the query is searched as text. A Go to with no text matches is a results phase. `Reader.open(.passage(_:))` opens it in Reading and records the query in search history. Host tests; the row's look is a device check. | |
| 68 no-comments | Comment sweep across `swift/` and `scripts/`: narration, `// MARK:` banners, Flutter-port notes and test comments that restate assertions are removed. Kept: public API contracts, Apple, vendor and data-format facts, licence notices and issue links. No code changes; flags for code that needed a comment to be understood are listed in the PR. Host tests. | #108 |
| 73 reader-load-recovery | Issue #115, the first slice of the personal release scope (#114). `ReaderLoad` in `ReaderKit` owns loading the Bible and Try Again: one load at a time, nothing read or written until the Bible has loaded, so a failed attempt changes no store and a retry opens at the stored places. `AppModel` keeps what it does once the reader exists. Host tests. | |
| 75 capped-search-label | Issue #116, personal release scope (#114). `SearchResults.isCapped` is true only when either Bible has more matches than `SearchIndex.matchLimit` (the index looks for one more than it keeps), and the results footer then reads "First N results" with a hint to narrow the search. Host tests; the footer is a device check. | |
| bilingual-share | Issue #118, personal release scope (#114). The verse menu adds Copy with English and Share with English beside Copy and Share, which are unchanged. `ReaderVerse.bilingualText(english:)` gives the Chinese reference and verse, a blank line, the verse from the reader's English, then its English reference and version ("Genesis 1:1 (KJV)"). It uses the loaded English whether or not English is shown, and is nil for a verse that Bible lacks, so the actions are hidden there rather than showing filled-in KJV text under another label. Host tests; the menu is a device check. | |

AI and Images are implemented. Chinese and Listen parity and the remaining owner checks are recorded in [swift-parity-audit.md](swift-parity-audit.md). Greek and Latin remain deferred.

### Before any release

The privacy policy now describes Swift persistence, Keychain credentials, Listen, AI and Images. Production archives use `scripts/build-testflight`; this does not approve distribution. Owner parity acceptance and physical-device release checks remain open. Flutter stays until that acceptance.

## Later milestones

3. **The rest of Milestone 3.** The groups after group A, each with its own iPhone gate.
4. **Parity and release readiness.** Feature parity, offline behaviour, accessibility, migration and release checks before proposing to retire the Flutter app.
5. **iPad.** Before App Store 1.0 and after the iPhone device checks: adaptive shell, readable width, definition side panel and side-by-side verses, by size class. Keyboard shortcuts, Pencil, multi-window and a Mac app wait until after 1.0. See the iPad section of [personal-release-scope.md](personal-release-scope.md).

## Slice 63: Flutter retirement

On 22 November 2026 the owner said "ok we are at parity" after Dev `5096c9e` was installed. This clears the source-retirement acceptance gate. It does not turn unrun device checks into passes. Issues #96–98 remain open as accepted post-parity follow-ups.

The cleanup removes Flutter code, platform projects and build tools while preserving shared assets, licences, migration fixtures and `archive/flutter-build`. See [the parity audit](swift-parity-audit.md) for hash and verification evidence. Release signing/export carries forward in #100.
