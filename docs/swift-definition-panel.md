# Swift definition panel: what is left

Slice 24 of the [Swift rewrite](swift-rewrite-plan.md). This is research and planning only. It maps everything the Flutter word definition panel does, what the Swift definition sheet already does, and how to group the rest into Milestone 3 gates. Nothing here is built.

Written 2026-11-20 against `swift-native-rewrite` at `12bd92f`. Everything below was read from source. Nothing was run on a device, and no behaviour was checked against the Flutter app at runtime.

Sources read: `lib/widgets/definition_panel.dart`, `definition_overlay.dart`, `definition_sheet.dart`, `word_audio_view.dart`, `word_frequency_view.dart`, `character_components_view.dart`, `lib/data/definition_panel_controller.dart`, `lib/models/reader_selection.dart`, and the services `word_audio_service`, `character_components`, `example_sentences`, `image_search_service`, `ai_service`, `apple_ai_service`, `external_dictionary_links`, `labeled_ai_sections`, `sentence_breakdown` and `reader_selection_context`. Also `ios/Runner/WordAudioPlugin.swift`, `AppleAiPlugin.swift`, `ios/Runner/Info.plist`, `docs/character-components-*.md`, `docs/image-search-research.md`, `docs/popup-inventory.md` (on `archive/flutter-build`), and the matching tests under `test/`.

Effort labels used below. S is a small diff that one PR covers in a few hours. M is about a day. L is more than a day or likely to need review rounds.

## 1. The Flutter panel

### 1.1 How the panel is reached

| Flow | What happens | In Swift today |
| --- | --- | --- |
| Tap a word | Opens the panel straight away. A tap off any word falls through to the verse's own tap (reveals the English). | Yes |
| Long press a word | Haptic, the word highlights, and a floating card appears (`WordDefinitionOverlay`, at most 320 by 220 points): the word in tone colours, the reading, one frequency pill per source, numbered meanings. Dragging while held moves to other words and updates the card. Letting go hides it. Tapping the card, or swiping it up, opens the full panel. | Partly (slice 40). Hold, slide and release as Flutter; the card takes no taps or swipes, so tap the word for the panel. |
| Previous and next | Steps through every word with a dictionary entry in the chapter, crossing verses. | Yes |
| Close | The close button, or dragging the sheet down. | Yes |
| Sheet size | A draggable sheet with snap points at 42%, 58% and 92% of the screen. The header is a drag handle. | Partly. Two native detents (45% and large), reader stays live behind the resting detent. |
| VoiceOver | A "Look up X" custom action for each word. | Yes |
| Transcripts | The Listen tab reuses the panel for spoken Mandarin. The label reads "Transcript context", and there is no Save verse button. | Not applicable yet. Listen is not built. |
| Greek and Latin | The same panel with different external links, no copybook squares, no Characters section, audio limited to Mandarin, and different AI prompts. | Not applicable yet. Other languages are not built. |

The `definition_overlay.dart` card also exists in Flutter only for long press. The panel itself, not the card, carries every section below.

### 1.2 Everything inside the panel

The section strip is shown only when there is more than one section. Today that means Meaning always, Characters for Chinese, and Images and AI when "AI Powered features" is on in More → AI API. Word audio has no chip. Examples, Sentence breakdown and Translate sit behind the single AI chip. External links sit at the bottom of Meaning.

| Feature | What it shows or does | Data or service it needs | Offline | Network, permissions, keys | Platform API |
| --- | --- | --- | --- | --- | --- |
| Copybook header | Up to four characters in 田字格 squares, otherwise plain 24 pt text. | Selected text | Yes | None | None |
| Reading line | Pinyin, each syllable in its tone colour when tone colouring is on. | Dictionary entry, tone data | Yes | None | None |
| Frequency line | "Bible #558 · Daily life #4,909". | Frequencies in the entry | Yes | None | None |
| Previous, next, close | Chapter-wide stepping and dismissal. | Chapter segmentation | Yes | None | None |
| Pronounce button | A speaker icon beside the reading, Chinese only. Speaks the word with the saved Mandarin voice and is disabled while playing. If speech fails, it switches to the Audio section, which explains why. | Installed Mandarin voice, saved voice id | Yes | None. Voices come from iOS Settings. | `AVSpeechSynthesizer`, `AVAudioSession` |
| Meaning | Numbered meanings. 圣经 leads with its scriptural sense. Other readings and other entries get a heading ("Another reading", with the pinyin, or "Another dictionary entry"). "No dictionary meanings available" when empty. | Dictionary entry | Yes | None | None |
| Verse context | The verse with the selected word shaded, bold and underlined. Falls back to a text search when the stored offsets are bad. | Verse text and the word's range | Yes | None | None |
| Save verse | A button in the verse context header. Toggles the verse in Saved Verses and reads "Saved" when set. Hidden for transcripts and anything without a Bible reference. | Saved verses store | Yes | None | None |
| External sources | Pleco (deep link `plecoapi://x-callback-url/s?q=`, falling back to MDBG when it cannot open), Wiktionary and MDBG. Each row shows its host. Pleco opens the Pleco app; Wiktionary and MDBG (also Pleco's fallback) open in an in-app Safari sheet (slice 43). | Selected text | The list is offline. The pages are not. | Network in Pleco or the in-app Safari sheet. Pleco needs `plecoapi` in `LSApplicationQueriesSchemes`. | `UIApplication.open`, `canOpenURL`, `SFSafariViewController` |
| AI-off hint | A grey note at the bottom of Meaning telling the reader to add a provider in More → AI API. | Premium flag | Yes | None | None |
| Characters | For each Han character in the selection, in order: the character, its reading and first meaning (when the selection has several), then a chip for each component with the dictionary radical marked. Tapping a chip opens an alert with that component's standalone dictionary entry and a caution that its meaning may not explain its role. Unknown parts show as ？. (The Swift app, issue #149, follows Pleco instead: each character large, a Radical row, then a row per component, each with its pinyin and meaning from the components file's own `pinyin` and `definition`, so there are no chips or alerts. A ？ part says "Not in the dictionary's data."; a part with neither field says "No reading or meaning in the dictionary's data.") (The Swift app, slice 45, draws ？ as a muted chip and fills 61 Bible characters from its own overrides, see [licenses/character-component-overrides.md](data-sources/character-component-overrides.md).) Missing, unknown-only or malformed decompositions show "unavailable". No semantic, phonetic or origin claims. | Make Me a Hanzi `dictionary.txt` (2,570,140 bytes, 9,574 records), the dictionary for the per-character lookup | Yes | None | None |
| Word audio section | Play word, a Voice row opening a voice list, "No Mandarin voice installed", and an "Add more voices" alert (Settings › Accessibility › Read & Speak › Voices › Chinese). Voices are rechecked when the app returns to the foreground. | Voices, saved voice id | Yes | None | `AVSpeechSynthesisVoice` |
| More → Audio | The same voice picker plus "Preview voice", which speaks 你好，很高兴认识你。 and a note that it plays offline. | As above | Yes | None | As above |
| Images | A two-column grid of results for the word, a viewer with pinch zoom and a "View source" link. Needs AI on. An Apple on-device model first turns the word and verse into a one-to-three word English query (12 second timeout). If that fails, an unqualified first meaning is used as the query. Search goes to Bing's image page (scraped HTML), then Wikipedia page images, then Wikimedia Commons. Eight results at most, cached in memory. | Network, Apple model | No | Network, no key. The query and the reader's address go to Bing and Wikimedia. | `FoundationModels` |
| AI: Explain | "Meaning", "Grammar", "Context" cards, at most about 65 words. | Provider, verse context | No for cloud, yes for Apple | Cloud needs an API key | `FoundationModels` or HTTPS |
| AI: Examples | Three newly written sentences in Chinese with English beneath. Duplicates and the bare word are dropped. These are not a stored corpus. | As above | As above | As above | As above |
| AI: Sentence breakdown | Two to four phrases of the verse with meaning and a grammar note each. A tolerant parser handles several label spellings. | As above | As above | As above | As above |
| AI: Translate | "Word", "Verse" and "Note" cards. | As above | As above | As above | As above |
| AI behaviour | Providers are Apple on-device, OpenAI (`/v1/responses`) and DeepSeek (`/chat/completions`). Keys live in the Keychain. Selections over 600 characters are refused, context is clipped to 1,000 characters around the word, requests time out at 45 seconds, results are cached (128 entries) and shared between identical in-flight requests, and Apple generations are cancelled when the selection or section changes, the sheet closes or the app backgrounds. Errors map to plain messages with Retry. | As above | As above | Selected word and verse text leave the device for cloud providers | As above |
| Locked view | A lock message if an AI section is set while AI is off. Not reachable from the strip. | Premium flag | Yes | None | None |

Two details matter for planning.

- Slow playback exists in `WordAudioPlugin.swift` (rate 0.35) and in `WordAudioView._play(slow)`, but the only call passes `false`. No Flutter control reaches it.
- Images always use the Apple model for planning, whichever AI provider is selected. On a device without Apple Intelligence the only path is the fallback query, and only for a plain first meaning.

### 1.3 Flutter code and data that can be reused

| Piece | Where | How it carries over |
| --- | --- | --- |
| Word audio | `ios/Runner/WordAudioPlugin.swift` (99 lines) | Almost line for line. Drop the Flutter channel, keep the voice filter (languages `zh-CN`, `zh-TW`, `zh-SG`, `cmn-CN`, `cmn-TW`, skipping identifiers containing "eloquence"), the sort (quality descending, then identifier), the audio session setup (`.playback`, `.spokenAudio`, `.duckOthers`, deactivated with `notifyOthersOnDeactivation`) and the error texts. |
| Apple AI | `ios/Runner/AppleAiPlugin.swift` (90 lines) | Almost line for line. Keep the availability messages, the `supportsLocale` check for both the source locale and English, serialized generations, the 360 token cap and cancellation on backgrounding. |
| Components | `lib/services/character_components.dart` | The IDS prefix-tree parser is about 40 lines of pure logic. Port it with its tests. |
| Links, parsers, prompts | `external_dictionary_links.dart`, `labeled_ai_sections.dart`, `sentence_breakdown.dart`, `example_sentences.dart`, `ai_service.dart` | Pure functions over strings. Port with their tests. |
| Image search | `image_search_service.dart` | Query cleaning and topic matching are pure. The Bing scrape is the part to reconsider (see 5). |

The Flutter tests worth porting: `character_components_test` (5), `external_dictionary_links_test` (2), `example_sentences_test` (3), `sentence_breakdown_test` (4), `labeled_ai_sections_test` (1), `ai_service_test` (16), `image_search_service_test` (13), and the voice-ordering cases in `word_audio_test` (6, mostly widget tests that do not transfer).

## 2. What the Swift sheet has

`swift/App/Lookup/DefinitionSheet.swift` and `LookupModel.swift` cover the Meaning section and the reader integration.

| Present | Notes |
| --- | --- |
| Tap to look up, off-main segmentation with a text cache, a single selected word | `WordLookupSession` in LookupKit, over a `LookupText` (a verse, a paragraph or a transcript line), through the `LookupBlock` of each text view. `LookupModel` only measures where the finger is. |
| Copybook header, tone-coloured reading, frequency line | Reading and frequency are one `ViewThatFits` line pair. |
| Meaning list, other readings and entries with headings, the 圣经 override | From `WordDefinition` in `DictionaryKit`. |
| Verse context with the word marked | By UTF-16 range, no text-search fallback. |
| Previous and next across the chapter, close button | Same behaviour as Flutter. |
| One sheet per host | The reader and Listen each host a definition sheet. `WordLookupSession` decides which presents (`isPresented(in:)`, from the selection's `WordLookupHost`), closes and clears a word whose host leaves the screen, and runs `dismiss(then:)` work at once or when that host's sheet closes. Each host shows it as a bottom sheet at compact width and a side panel at regular width (`ReaderLayout.definition`, issue #127), on the edge chosen in Reader settings under Wide screen (issue #173): on the right the stock `.inspector`, on the left a column of its own before the host's content, since the inspector is trailing only. Moving the panel to the other side leaves the word open, decided from the size class and the whole window, with the open panel counted back in; the reader follows the same answer. The sheet or panel that stops showing a word when the window crosses between the two reports closing, which the session ignores while the word is still open, and a sheet or panel hidden that way never dismisses the word. Before the first measurement the size class alone decides, so a full-screen iPad opens with the panel. |
| Resting detent with the reader live behind it, scroll-into-view for low taps | Native detents replace the Flutter drag sheet. At regular width the panel sits beside the page, so there is no scroll-into-view and no bottom reserve, and the hold card is bounded by the narrowed page instead of the sheet's top. |
| VoiceOver look-up action | `LookupBlock.words` and `lookUp(_:)`. |
| Calm states for "no definition", "dictionary opening" and "dictionary unavailable" | Swift only. |
| Saved verses store, a save action on verse hold | In `LibraryKit` and `Reader/VerseActions.swift`, but not in the sheet. |
| Stored preferences for AI provider, models, premium flag and Mandarin voice id | `ExtendedSettings` holds them. There is no UI yet. The voice id has a typed write (`saveMandarinVoiceID`, slice 26); the provider, models and premium flag have one in `AISettingsEditor` (slice 36). |
| Keychain store and legacy key reader | `CredentialsKit`. No UI. |

Not present: the section strip, the pronounce button and everything audio, Characters, Save verse in the panel, external sources, the long-press card, Images, all AI sections, the AI-off hint, transcripts, and Greek and Latin. The Swift app also has no `LSApplicationQueriesSchemes` entry, so Pleco detection would fail today.

## 3. Recommended grouping

The reader is a Chinese learner and the product principle is that reading and bundled lookup work offline. So the offline panel features come first and the network and AI features come after, each group with its own iPhone gate. Slice numbers from 25 are proposals. Branch names show slice 22 as group A's gate and 23 as a tab order change, and neither is in the plan table yet.

### 3.1 Group B, word study (offline)

Everything here runs with no network, no key and no new permission. It is also where the existing Swift code is closest to done: the sheet has Meaning, and three small logic slices unlock the rest.

| Slice | Content | Type | Model | Size | Risk |
| --- | --- | --- | --- | --- | --- |
| 25 components-data | New `ComponentsKit` target: the IDS parser, a lazily loaded index over the bundled Make Me a Hanzi file, `selectedHan`, and per-character results (parts, radical, partial, unavailable). Adds the resource, notices and an Acknowledgements entry. Tests port the five Flutter cases and add the coverage check below. | Logic | Sonnet 5.5 | M | Licence (see 4). Parse time for 9,574 JSON lines is unmeasured on a phone. Bundle resource names are flat, so a bare `dictionary.txt`, `COPYING` and `GPL` could collide with later files; ship the folder as a folder reference. The Acknowledgements test fails until an entry exists, which is the intent. |
| 26 word-audio-core | New `WordAudioKit` target: the voice model, the filter and ordering rules, the label cleanup, saved-voice resolution, a `WordSpeaker` protocol with Flutter's error messages, and a typed write path for `mandarinVoiceId`. The `AVSpeechSynthesizer` adapter lives in the app target as a port of the plugin. | Logic, with a small device-only adapter | Sonnet 5.5 | M | The adapter cannot be tested on the Mac in a way that proves phone behaviour. Audio session category will conflict with Listen's `playAndRecord` later. The intermittent tone glitch on 圣 in `TODO.md` (on `archive/flutter-build`) is unexplained. Voice lists change after a download in Settings, so recheck on foreground. |
| 27 study-links | External source rows built in `DictionaryKit` (Pleco with its MDBG fallback, Wiktionary, MDBG), with strict percent-encoding that matches `Uri.encodeComponent`. Adds `plecoapi` to `LSApplicationQueriesSchemes` in `project.yml`. | Logic plus one config line | Sonnet 5.5 | S | Encoding differences from Dart for punctuation. Pleco handoff and fallback only prove out on a phone with and without Pleco. |
| 28 panel-sections | The section strip (shown only when there are two or more sections), a Save verse button in the verse context header, the External sources list, and the state that holds the active section in `LookupModel`. | UI | Opus 5.5, medium | M | Section strip design inside the native sheet and glass style. Needs the saved verse toggle from `LibraryKit` wired through `AppModel`. |
| 29 characters-ui | The Characters section on slice 25's results: component chips, radical marker, the standalone-entry alert, and every unavailable and partial state in the Flutter wording. | UI | Opus 5.5, medium | M | Rare component glyphs (for example in the CJK Radicals Supplement block) may be missing from the bundled Noto subsets. With the system font default they fall back to PingFang, so check both. |
| 30 word-audio-ui | The pronounce button beside the reading, the audio failure and voice-guidance flow, a voice picker, and More → Audio with a preview. | UI | Opus 5.5, medium | M | The Flutter flow sends a failed play to a hidden section. Swift needs a simpler answer, such as an alert from the button, which is a design call for the slice. |
| 31 gate-4 | Build, install, checklist. Left open for the owner. | Gate | n/a | S | n/a |

Order. Run 25, 26 and 27 first. They touch separate files except `Package.swift`, `project.yml` and Acknowledgements, so merge them one at a time. Then 28, because 29 and 30 both plug into the section state it creates. Then 29 and 30, one at a time, since both edit `DefinitionSheet.swift`. Slice 31 last.

Gate 4 device checks to list: Characters on a sample of simple, nested and partial words including a supplementary-plane character, in airplane mode and with large text; audio with an installed voice, with none installed, after downloading one, and with another app playing; Pleco installed and not installed; Save verse state matching the verse hold menu. The owner has asked for no VoiceOver items in checklists.

Optional addition for group B, not in the Flutter app. "Verses with this word": search the bundled CUV for the selected word using `SearchKit`, show a few other verses with their English. It is offline, needs no new licence, and answers the same need as example sentences without AI. Size S for logic and S for UI. It adds a feature the reference does not have, so it needs the owner's yes (question 6).

### 3.2 Group C, AI tools in the panel

These need keys, a provider choice and the network, so they come after group B. Start with the on-device model, which needs no key and works offline.

| Slice | Content | Type | Model | Size | Risk |
| --- | --- | --- | --- | --- | --- |
| 32 ai-text-parsers | `AIKit` target part one: labeled sections, sentence breakdown, example pairs. Port the eight tests. | Logic | Sonnet 5.5 | S | Low. Pure string handling. |
| 33 ai-core | `AIKit` part two: tasks, the prompt builder with context clipping and the 600 and 1,000 character limits (careful with surrogate pairs), output limits, OpenAI and DeepSeek request and response handling, error messages, the 128-entry cache with in-flight sharing, a transport protocol over `URLSession` for tests, keys read through `CredentialsKit`. Typed write path for provider, models and the premium flag. Port the 16 tests. | Logic | Sonnet 5.5, with an independent review | L | Keys and network. A key must never reach a log or a cache key (Flutter's cache key contains the key itself, so do not copy that). Model names such as `gpt-5.4-mini` and `deepseek-flash` change, so they must stay editable. |
| 34 apple-ai | `FoundationModels` adapter: availability text, locale check, serialized and cancellable generation, 360 token cap, cancel on background. | Logic with a device-only adapter | Sonnet 5.5 | M | Needs a phone with Apple Intelligence on. Mandarin support on the owner's device is unconfirmed. No simulator. Heat and battery were never profiled in Flutter either. |
| 35 ai-settings-ui | More → AI API: the AI Powered switch, provider menu, model menu, key entry into the Swift Keychain service, the explicit "use the existing key" action, Apple availability row. | UI | Opus 5.5, medium | M | Never show or log a key. The legacy item must stay untouched for rollback ([swift-credentials.md](swift-credentials.md)). |
| 36 ai-panel-ui | The AI chip, tool picker, structured cards with inline bold, loading, error and Retry, cancellation on selection change, and the AI-off hint in Meaning. | UI | Opus 5.5, medium | L | Many states per tool. Cancellation races when stepping through words. Output quality needs real sessions on the phone. |
| 37 gate-5 | Build, install, checklist. Left open for the owner. | Gate | n/a | S | n/a |

Order. 32 and 33 first, then 34, then 35, then 36. Slice 35 can move ahead of 34 if the owner wants cloud providers first, but the Apple path is the one with no key and no cost.

### 3.3 Group D, images

Last, because it depends on slice 34 for query planning, uses the network, and has the least certain value and the most fragile source.

| Slice | Content | Type | Model | Size | Risk |
| --- | --- | --- | --- | --- | --- |
| 38 image-search-core | Query cleaning from meanings, the validator for the planned query (one field, one to three English words, 80 characters), Wikipedia and Commons clients, ranking and topic matching, result cache. The Bing scrape only if the owner decides to keep it. Port the 13 tests. | Logic | Sonnet 5.5 | M | The Bing path scrapes an undocumented page and may break or be refused. Result relevance has never been checked on rendered images. Licence and attribution per file are not shown in Flutter. |
| 39 images-ui | The grid, the viewer with zoom, "View source", empty, error and retry states. | UI | Opus 5.5, medium | M | Thumbnail loading and memory on the phone. |
| 40 gate-6 | Build, install, checklist. Left open for the owner. | Gate | n/a | S | n/a |

### 3.4 Things outside these groups that the panel depends on

- Other languages (Greek, Latin): links, prompts, copybook and Characters rules differ by language. The slices above are written for Chinese. Keep the link builder and prompt builder keyed by language so that group can fill it in.
- Audio and Listen: the transcript variant of the panel and the `playAndRecord` audio session belong there. Slice 26 should leave the session handling in one place so Listen can take it over.
- The rest of More: More → Audio is placed in slice 30 because it shares the voice code. It could move if the owner wants it with the rest of More.
- The Privacy Policy rewrite already flagged in the plan matters more for groups C and D, which send text and queries off the device.

## 4. Data and licences to carry

Already bundled in the Swift app: CUV and BSB text, `dictionary.sqlite` (generated from CC-CEDICT and the two frequency lists), the four Noto fonts, `privacy_policy.txt`.

| Item | Needed by | Source in `assets/data` or elsewhere | Licence and what to carry |
| --- | --- | --- | --- |
| Make Me a Hanzi `dictionary.txt` | Slice 25 | `assets/data/character_components/dictionary.txt`, plus `COPYING`, `LGPL`, `GPL` and `SOURCE.txt` in the same folder | LGPL-3.0-or-later for the dictionary, citing Unihan and cjklib. Pinned to commit `bddc96d4`, SHA-256 `744bb05d…364d203`. Ship the file unmodified with its notices and add an Acknowledgements entry. `Licence` in `AboutKit` has no LGPL case, so slice 25 adds one with bundled text. `graphics.txt` is not used and must not be added, since it has a separate licence. [character-components-license-review.md](character-components-license-review.md) says an informed distribution assessment is still needed before public release, and that stays open. |
| Unihan and cjklib | Slice 25 | Referenced by the Make Me a Hanzi notice | Covered by the notice. Name them in the acknowledgement text. |
| CC-CEDICT | Already in | Already acknowledged | CC BY-SA 4.0. No change. |
| BLCU frequency list | Already in | Already acknowledged with no licence field | The Flutter index records attribution only. Carry that forward. |
| Apple system voices | Slice 26 | iOS | No bundled data. Voices are the user's own downloads. |
| External sites | Slice 27 | Pleco, Wiktionary, MDBG | Links only, no data. |
| Example sentences | Not planned | None in the repo | Flutter has none. A corpus such as Tatoeba would need its licence, per-sentence attribution and size checked, none of which has been done. The "verses with this word" option avoids this. |
| Image providers | Slice 38 | Wikipedia and Commons APIs | File licences vary by image. Flutter links to the source page but shows no licence or credit line. Decide whether Swift should. |
| AI providers | Slice 33 | OpenAI, DeepSeek, Apple | No data to bundle. Provider terms and the Privacy Policy apply. |

Coverage, checked by a test in slice 25 (`ComponentsKitTests`). `CUVS.txt` has 3,059 distinct Han characters, 18 of them absent from the Make Me a Hanzi file, and 203 present with an unknown marker (25 of those have no parts at all, 7 have only unknown parts). The Flutter prototype's 3,058 and 17 count only U+3400 to U+9FFF; one character outside that range accounts for the difference.

Bundling for group B, concretely: add the five files above to `swift/project.yml` as one folder reference so they land together, and read them. Do not copy or edit them, as [swift-conventions.md](swift-conventions.md) requires. Nothing else from `assets/data` is needed for group B.

## 5. Questions for the owner

Each has a recommended answer and the reason.

1. Is the order B (word study), then C (AI), then D (images) right? Recommended yes. B is offline, small and unlocks the most reading value. C and D add keys, network and privacy cost.
2. Should the long-press floating card come back? Recommended no. The Swift sheet already rests at 45% with the reader live behind it, so the card's job (a quick look without leaving the text) is done. It is the largest unmapped Flutter flow, so a no needs your confirmation.
3. How should sections be laid out in the sheet: a segmented picker (Meaning, Characters, later AI) above one scroll, or all sections stacked in one scroll? Recommended the picker, as Flutter does, because Characters and AI results are tall and would push the verse context off screen. It is a UI call for slice 28.
4. May Dev builds carry the LGPL Make Me a Hanzi data before the distribution assessment in `TODO.md` (on `archive/flutter-build`) #17 is done? Recommended yes for Dev builds, and no for any public build. The data ships unmodified with its notice, which is the least risky form. Should it stay unmodified, with the app parsing it at runtime, rather than a smaller generated file? Recommended unmodified, because a derived file may count as a modified version and the parse cost is likely small. Slice 25 measured it: about 48 ms to parse on an M-series Mac in a release build (79 ms the first time), with 2 to 3.5 MB added to the process. It stays unmodified and is parsed off the main thread on first use.
5. Should slow playback exist in Swift? It is in the Flutter plugin but no control reaches it. Recommended add a slow option only if you want it, since it is untested in Flutter. Also, should the voice list include every Mandarin voice, or only Enhanced and Premium? Flutter's history mentions filtering by quality, but the current plugin lists all, sorted best first.
6. Do you want "verses with this word" as the offline answer to example sentences? Recommended yes, as a small optional slice in group B. Flutter's examples are AI only, so without it there are no examples at all until group C. It is not 1:1 with Flutter, so it is your call.
7. Is the "AI Powered features" switch still needed? In Swift it is a preference, never proof of purchase (the comment in `ExtendedSettings`). Recommended keep it for 1:1 and revisit at parity, because dropping it changes what a migrated user sees.
8. Which AI providers at the start of group C? Recommended Apple on-device and one cloud provider first, because each cloud provider adds a key flow, tests and a privacy statement. DeepSeek is a third-party service whose hosting and data terms were not checked here, so decide before it goes in the Privacy Policy.
9. Do you use Images? Recommended ask before building group D. It needs Apple Intelligence for good queries, the Bing path scrapes an undocumented page, and relevance was never confirmed on rendered pictures. If you do not use it, drop group D. If you do, recommended Wikipedia and Commons only.
10. Should group C and D wait for the planned "Internet features" off switch in `TODO.md` (on `archive/flutter-build`)? Recommended no, but build every network call behind one client so the switch can be added later.
11. Do you want a Greek and Latin panel in the first pass of the other-languages group, or Chinese only? Recommended Chinese only, as in the Swift app now. The links and prompts are keyed by language so nothing blocks it.

## 6. What is still unknown

- Parse time and memory for the components file on an iPhone. The Mac figures are in question 4.
- Whether rare component glyphs render in the bundled Noto fonts and in the system fallback.
- Whether the owner's iPhone supports Mandarin in the Apple on-device model.
- Whether Pleco's deep link and the MDBG fallback behave as in Flutter on the current iOS.
- Image relevance and the Bing path's reliability today.
- The licence position on the Make Me a Hanzi data in a signed App Store build.

Transcript word stepping reads `WordLookupSession.shownTranscript`. `AppModel` reports it from navigation together with `visibleHost`: the reader when the Bible tab shows it, Listen when it shows the live or a saved transcript, otherwise none. A word whose host is no longer visible closes and is cleared, so switching tabs or leaving the reader or a transcript needs no dismissal of its own. A host's sheet reports closing with `sheetClosed(by:)`, which clears the word only if it belongs to that host. Views read the selection, presentation and stepping from `LookupModel.session`; a sheet over reading text uses `.sheet(coveringLookup:)`, which closes the definition first and suspends lookup while open. Its `LookupTranscript` shares the transcript’s `TranscriptLines` and lookup texts with the visible rows; hidden transcripts no longer offer stepping.
