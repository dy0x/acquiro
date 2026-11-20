# Slice 12 plan: Revisit

Plan only; nothing here is implemented. Slice 12 in [liquid-glass-plan.md](liquid-glass-plan.md): "The medium sheets one at a time, the Swift migration, and the word-data conversion." Inventory taken on `glass-overhaul-skin` at `ca15f74`, 2026-11-20.

None of the three terms is defined anywhere else in the repo. Each section below gives the evidence, the most defensible reading and the question that settles it.

## Scope verdict

| Part | Belongs in slice 12? | Recommendation |
| --- | --- | --- |
| A. Medium sheets | Yes. It is overhaul work ([ADR 0001](adr/0001-flutter-host-with-glass-bridge.md): "Further native exceptions are allowed one surface at a time") | Keep. Do the smaller sheet first |
| B. Swift migration | Only as a decision. ADR 0001 defers it: "Revisit after an Android build exists on a real device." Slice 10 (Android) is still open | Defer until slice 10 is done. No code |
| C. Word-data conversion | **No.** "Settled" says "The word-data conversion is out of this overhaul." Slice 12 contradicts that | Split it out into its own branch and plan. Keep the inventory below so that work can start from it |

## A. Medium sheets

**What it is.** [popup-inventory.md](popup-inventory.md) uses "medium sheet" for exactly two rows, both marked "Stays Flutter: medium sheet". Slice 7 already made the three easy sheets SwiftUI (`NativeListSheet`). The reading here is to decide, sheet by sheet, whether each medium sheet becomes a real SwiftUI sheet, with a gate on each one. The Flutter version stays for Android, so each converted sheet is maintained twice (ADR 0001, Consequences).

**Inventory of every sheet**

| Sheet | Site | Inventory verdict | Slice 12? |
| --- | --- | --- | --- |
| Transcript settings | `lib/widgets/transcript_settings_sheet.dart:12` (290 lines), opened from `listen_screen.dart:62,561` | Medium sheet | **Yes, first** |
| Settings (+ Languages page) | `lib/widgets/settings_sheet.dart:11` (1134 lines), opened from book list, More, Search and reader | Medium sheet | **Yes, second** |
| Saved verses, Acknowledgements, Voice list | `more_screen.dart:165,256`, `word_audio_view.dart:146` (Flutter); `NativeListSheet` on iOS | Easy; done in slice 7 | No |
| Definition panel, full definition | `definition_panel.dart:48`, `definition_sheet.dart:11` | Stays Flutter (ADR 0001) | No |
| Passage picker | `lib/app.dart:49` (`SheetPage` route) | Stays Flutter: has its own route | No |

**What each medium sheet holds**

| | Transcript settings | Settings |
| --- | --- | --- |
| Controls | `NativeMenuButton` (translation mode), font size steppers (14–32), translation readiness check with preparing and error states | Font and English sizes, font style, reading mode (segmented), 4 switches (parallel, blur, pinyin, tone colouring), words of Jesus, theme and accent pickers, a two-page Languages stack, an English versions `ReorderableListView` with `Checkbox`, and the 'How to read' `showDialog` |
| State | Preferences plus an async native readiness call | About 15 Riverpod providers, all live-updating the reader behind the sheet |
| Bridge needs beyond `NativeListSheet` | Typed form schema (menu, stepper), async status push, value-changed events | Everything on the left, plus switches, segmented controls, swatches, reorder, a nested page and live two-way updates |

**Entry gates:** Owner answer to Q2 is required before A1–A3 or any implementation. Settings work that affects the reader also waits for the daily-use audit (`liquid-glass-plan.md:35`): the reader opens it at `reader_screen.dart:411` and its providers drive reader state.

**Steps** (each is one commit; stop after any failed gate)

1. A1 Bridge spike, kept off the user path: a `NativeFormSheet` contract (typed rows, a value-changed event, explicit dismiss and error), modelled on `NativeListSheet`'s sealed results. Dart side and unit tests only, with no call sites.
2. A2 Swift side of A1 in `GlassPresenterPlugin.swift` (or a new file), add a temporary `kDebugMode`-only “Bridge proof” entry in More (no Developer route exists here; TODO slice 4 refers to `glass-overhaul-poc`). On iPhone, check opening, editing, dismissal and repeated presentation from that entry before A3. Remove the entry after the proofs and cutovers finish.
3. A3 Transcript settings on iOS through A1/A2. The Flutter sheet stays for Android behind `useNativeSheets`. **iPhone gate.**
4. A4 Decide on Settings using what A3 taught: convert the complete Settings surface or keep it as a skinned Flutter surface. Before conversion, prove a separate Settings prototype on iPhone through the debug entry, including live reader updates, navigation, dismissal and large text; record the pass required for this individual exception by ADR 0001. A3 does not satisfy this Settings gate. Record the decision in the plan or in a new ADR.
5. A5 (only after A4 and both Settings gates pass) Build Settings behind a debug-only flag in sub-steps: switches and segmented rows, sizes and fonts, theme and accent, Languages, then English versions reorder. Every commit leaves the complete Flutter Settings surface on the normal user path; all controls not yet migrated remain reachable there through the existing Settings buttons. The incomplete native prototype is accessible only through the debug entry. Each stage gets an **iPhone gate**. Cut over all Settings entry points only when the native surface is complete and verified; retain Flutter for Android and fallback.

**Verification per unit:** `flutter analyze` at 0 issues; `flutter test`, with new tests for request and result mapping (as for `NativeListResult.fromMap`); an unsigned iOS build compile (`flutter build ios --no-codesign`), because Swift does not compile otherwise. iPhone checks for the owner: all four themes with an accent; medium and large detents; swipe to dismiss mid-edit; the reader updating live behind the sheet; the largest text size; the keyboard (transcript); reopening repeatedly.

**Risks and rollback.** A live two-way binding is the new thing, since slice 7's sheet was modal and almost read-only. The Settings sheet drives the reader while it is open, so dropped or late events show up as stale reading state. Popup hiding (`popupRouteDepth`) must still cover native sheets. Rollback: before cutover, disable the debug flag or revert the individual prototype stage (and its dependent stages if necessary); normal users retain Flutter Settings. After cutover, revert the routing/cutover commit at every entry point to restore Flutter. That routing revert does not undo later implementation stages; revert those separately in reverse dependency order when required.

**Do not:** convert the definition panel, the full definition sheet, the passage picker or the reader; delete any Flutter sheet (Android needs them); fake glass with `BackdropFilter`; start A5 before the A3 gate passes; host a Flutter view inside a UIKit sheet (rejected in ADR 0001).

## B. Swift migration

**What it is.** ADR 0001: "We are deferring the move to Swift… Revisit after an Android build exists on a real device." Its first rejected option is "Swift becomes the Shell, Flutter becomes content." The most defensible reading is to revisit that decision: should the Shell, or more of it, move to Swift? Another possible reading, the CocoaPods → Swift Package Manager move, is already done (slice 6b, `529d7a1`).

**Inventory: the platform code today**

| Feature | Swift (`ios/Runner/`) | Dart side | Channel |
| --- | --- | --- | --- |
| Tab bar, glass buttons | `AppDelegate.swift` (203) | `native_tab_bar.dart` (106), `glass_icon_button.dart` (137), `app_shell.dart` (310) | `acquiro/native-tab-bar/<id>`, `acquiro/glass-button/<id>` (platform views) |
| Alerts, action sheets, menus, list sheets | `GlassPresenterPlugin.swift` (408) | `glass_presenter.dart` (189), `native_menu_button.dart` (135), `native_list_sheet.dart` (115), `popup_route_observer.dart` (46) | `acquiro/presenter`, `acquiro/menu-button/<id>`, `acquiro/native-sheet` |
| Transcription, translation | `TranscriptionPlugin.swift` (629) | `transcription_service.dart` (96), `transcript_translation_provider.dart` (115) | `acquiro/transcription` (+ `/events`), `acquiro/translation` |
| Apple on-device AI | `AppleAiPlugin.swift` (90) | `apple_ai_service.dart` (52) | `acquiro/apple_ai` |
| Word audio (TTS) | `WordAudioPlugin.swift` (99) | `word_audio_service.dart` (56) | `acquiro/word_audio` |
| Scene lifecycle | `SceneDelegate.swift` (6) | — | — |
| Android | `MainActivity.kt` (5 lines, no plugins) | — | — |

There are 1,435 Swift lines and 10 channel names or name patterns (including `acquiro/transcription/events`). Routes, reading state, Bible logic, search, dictionaries and segmentation are all Dart.

**Steps**

1. B1 Wait for slice 10 to produce an Android build on a real device. That is the revisit trigger ADR 0001 names.
2. B2 Write ADR 0003, which re-scores ADR 0001's options with measured inputs: the Android build's state, the cost of maintaining each SwiftUI sheet twice (from part A), and popup-hiding bugs seen so far.
3. B3 If ADR 0003 accepts any move, write a separate plan. Do not extend this slice.

**Verification:** documents only. The owner accepts or rejects ADR 0003.

**Risks:** deciding before Android exists repeats the trade-off without the data ADR 0001 waits for.

**Do not:** write Swift Shell code, move routes or state out of Flutter, or change go_router deep links under this slice.

## C. Word-data conversion (split out; inventory kept)

**What it is.** The only "word data" in the repo is the words-of-Jesus speech annotations. Two generators write them as Dart constants:

| | BSB | KJV |
| --- | --- | --- |
| Generator | `tool/generate_bsb_words.py` (93) | `tool/generate_kjv_words.py` (92) + `tool/kjv_reconciliation.json` + `tool/package_kjv_source.py` |
| Source | Publisher USFM v5.19 `BSB_usfm.zip`, SHA-256 pinned; **not in the repo**, so it needs a download (URL in `docs/investigations/bsb-words-of-jesus.md`) | CrossWire `kjv.osis.xml`, SHA-256 pinned; a copy is inside `assets/legal/kjv-speech-source.zip` |
| Output | `lib/data/bsb_words_data.dart`: 2,047 verses, about 359 KB | `lib/data/kjv_words_data.dart`: 2,026 verses, about 363 KB |
| Entry shape | `"Abbr C:V": [verseText, [[start,end],…]]` | same |
| Offsets | Code-point index, with an assertion that every character fits one UTF-16 unit | UTF-16, computed directly |
| Pins bundled text hash | No | Yes (`kjv.txt`) |
| `assert __debug__` guard | No | Yes |
| Licence | Public domain | GPL; generated data must also be re-zipped into `kjv-speech-source.zip` |

The runtime consumer is `lib/data/words_of_jesus.dart`, which does a synchronous lookup and fails closed when the verse text differs. It is used at `verse_widget.dart:352,402`. Tests: `test/words_of_jesus_test.dart` (2,047 and 2,026 entries, ranges checked against the parsers).

The repo does not say what the data should be converted *to*. The most defensible reading is to move the annotations out of Dart constants into a bundled data asset, with both generators producing one shared format. "Inventory every Bible version's format" then means making sure that format can serve any version later. That reading is a guess, and the owner should confirm it (Q1).

**Inventory of every Bible version**

| Version | Asset | Format | Parser | Speech data |
| --- | --- | --- | --- | --- |
| CUV (Chinese) | `CUVS.txt` | `Gen.1:1 字 字 …` (space between characters, header block) | `BibleParser` (strips spaces) | None |
| KJV | `kjv.txt` | Project Gutenberg prose, book titles + `C:V` inline, ends at Gutenberg marker | `KjvParser` | `kjv_words_data.dart` |
| BSB | `bsb.txt` | TSV `Genesis 1:1<TAB>text`, header rows | `BsbParser` | `bsb_words_data.dart` |
| ASV | `eng-asv_vpl.txt` | eBible VPL `GEN 1:1 text` | `VplParser` | None (source XML has no speech markup) |
| Douay-Rheims | `engDRA_vpl.txt` | eBible VPL, includes deuterocanon | `VplParser` | None (same) |
| Vulgate | `vulgate.txt` | TSV `Gen<TAB>1<TAB>1<TAB>text` | `VulgateParser` | None |
| Greek NT (Majority) | `grcmt_vpl.txt` | eBible VPL, unaccented | `VplParser` | None |
| Greek OT (Brenton LXX) | `grcbrent_vpl.txt` | eBible VPL | `VplParser` | None |

**Found during the inventory (fix on its own branch, whatever happens to C):** `assets/legal/kjv-speech-source.zip` is out of date. Its `lib/data/kjv_parser.dart` predates `fe7681e` (the Gutenberg end-marker fix). Every other file in it matches. `docs/licenses/kjv-speech.md` says to rebuild the archive when inputs change. No annotation is affected: Rev 22:21 has no entry.

**Steps (for the split-out plan)**

1. C0 Pin equivalence first. Hash canonical parsed verse keys and text for **all** BSB verses and **all** KJV verses separately, plus separate hashes of each complete annotation dataset (keys, text and ordered ranges). Define sorted keys, UTF-8 canonical JSON and range ordering explicitly. Commit fixed baseline digests and the canonicalization helper before changes; retain them after C5. Annotation assertions must read the data the runtime actually loads at each stage, including the new assets after C4, never depend on deleted constants.
2. C1 Inventory doc: the table above plus verse counts per parser, committed with the plan.
3. C2 Make the generators match each other. BSB gains the bundled `bsb.txt` hash pin, the `__debug__` guard and direct UTF-16 offsets. Both regenerate their current Dart files byte for byte (the BSB investigation records an exact SHA match).
4. C3 Add the new output format to both generators beside the old one. A test asserts that new == old for every key, text and range.
5. C4 Switch `words_of_jesus.dart` to the new data (async load at startup, still failing closed), keeping the C0 digests green. Update `tool/package_kjv_source.py`’s explicit manifest for the new asset and retained constants, and update distribution/licence documentation (`docs/licenses/kjv-speech.md` and affected notices) with the format change. Rebuild `kjv-speech-source.zip`; verify extracted bytes and SHA-256 hashes against every intended input/output file, including upstream sources.
6. C5 Delete the old Dart constants once C4 has passed on iPhone. Remove their manifest entries, retain the new asset entry, update distribution/licence documentation together, rebuild the archive and repeat extracted-content/hash verification against the intended manifest (including absence of removed files).

**Verification:** C0 digests unchanged through C5; `flutter test test/words_of_jesus_test.dart` and the full suite; both generators rerun with assertions on (needs the BSB download); startup-loading, load-failure (fail closed) and eventual-colouring tests, including rebuilding an already visible verse when loading completes; extracted archive contents and hashes verified after both C4 and C5; `flutter analyze`; an iOS build compile. iPhone checks for the owner: red and blue speech colouring in BSB and KJV, both English layouts, with the app launched offline.

**Risks:** an async load can show a verse uncoloured on the first frame; GPL corresponding source can drift (already happened once); the BSB source needs network access and is not archived.

**Do not:** change any Bible text asset (`assets/data/*.txt`); fuzzy-match text or offsets; extend annotations to other versions (none have a source); run generators with `python3 -O`; ship the new format without rebuilding the GPL source zip.

## Recommended order

1. Rebuild the stale `kjv-speech-source.zip` (small fix, own branch, any time).
2. Owner answers Q2 before any implementation; then A1 → A3 (transcript settings) → its iPhone gate.
3. Daily-use audit gates Settings work affecting the reader; A4 decision and separate pre-conversion Settings iPhone proof gate A5.
4. B waits for slice 10. Carry B as a follow-up if Android is pending. Slice 12 stays open until all applicable iPhone checks pass; deferring B does not waive those gates.
5. C is dropped from the overhaul and planned separately, starting with C0 and C1.

## Open questions for the owner

1. **Word-data conversion:** convert from Dart constants to what, and why (bundle size, build time, editing, sharing with Android)? And do you agree to take it out of slice 12, as "Settled" says?
2. **Medium sheets:** does "revisit" mean making the transcript settings and Settings sheets real SwiftUI sheets? Or is a review of their Flutter skin enough?
3. **Swift migration:** does it mean ADR 0001's "Swift becomes the Shell" revisit, which waits for an Android device build? Or something narrower you have in mind?
