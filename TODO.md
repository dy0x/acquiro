# Acquiro To-Do

## Liquid Glass overhaul

Work happens on the `glass-overhaul` branch, never `master`. Plan: [docs/liquid-glass-plan.md](docs/liquid-glass-plan.md). Decisions: [ADR 0001](docs/adr/0001-flutter-host-with-glass-bridge.md), [ADR 0002](docs/adr/0002-ios-26-minimum.md). Terms: [GLOSSARY.md](GLOSSARY.md). Check each slice off when it is done and verified; device checks remain until the owner has tried them on an iPhone.

- [x] 1. Dependencies and imports: moved to `material_ui` and `cupertino_ui` and upgraded go_router 14 to 18 (needed so routes keep their iOS push animation), with `caseSensitive: false` and `notifyRootObserver: false` to keep current behaviour. Analyzer 105 to 9 issues, 266 tests pass, iOS build compiles. **iPhone checks remain**: push animation and swipe-back on each tab, reader deep link, back gesture from nested screens, tab bar and glass buttons hiding under popups.
- [x] 2. iOS 26 floor: deployment target raised to 26.0 in all 9 Xcode settings, the Podfile and `AppFrameworkInfo.plist`; removed the now-dead iOS 26 guards in the Swift plugins (the Android fallbacks stay). Analyzer 9 issues, 266 tests pass, unsigned iOS build compiles with Xcode 27.2. **iPhone check remains**: install on a device running iOS 26 or later, launch, confirm the tab bar and glass buttons render and Apple AI, transcription and translation still start.
- [x] 3. Decision docs: GLOSSARY.md, the ADRs and the plan are committed; PRODUCT.md, `docs/agent-conventions.md` and `AGENTS.md` (read as `CLAUDE.md`) now describe iOS 26, the live Android target, the new imports and the Bridge.
- [x] 4. **Gate: proof of concept on iPhone (passed).** An anchored menu from a Flutter sheet and a destructive alert from a branch route. Check navigating away, cancelling, an open keyboard, large text and repeated presentation. If it fails, stop and fall back to Flutter-only styling. **Built and compiles** on the throwaway branch `glass-overhaul-poc` (More → Developer → Bridge proof); **iPhone log received**: alerts and the platform-view menu button work from routes and a sheet; opening a menu from code does not (no public API), so dropdowns become menu buttons. Owner confirmed the keyboard, largest text, dark and sepia passes; VoiceOver was skipped by the owner. Steps: [docs/bridge-proof-checklist.md](docs/bridge-proof-checklist.md).
- [x] 5. Bridge foundation: popup inventory in [docs/popup-inventory.md](docs/popup-inventory.md), a thin native presenter (`GlassPresenter`) and `NativeMenuButton` with one shared Flutter fallback for Android. Compiles, 272 tests pass; intentionally unused until slice 6 wires it in, so the iPhone checks come then.
- [x] 6. Convert menus: the 5 dropdowns are now `NativeMenuButton`s and the 2 action sheets and 3 simple alerts go through `GlassPresenter`, with the old Flutter popups deleted; the verse action sheet shows the verse in the system font, cut to 120 characters. Analyzer 9 issues, 272 tests pass, iOS build compiles. **iPhone checks remain**: each alert and action sheet in light, sepia and dark with the accent colour; tapping the control again while its alert is open; leaving a route mid-alert; each menu button, including the one in transcript settings with the keyboard open and at the largest text size; the checkmark on the selected item and the title updating after a choice; the model menu updating after a provider change; the language and voice menus greyed out while listening starts or audio plays; Delete and Clear shown as destructive.
- [x] 6b. Moved iOS from CocoaPods to Swift Package Manager: deleted `ios/Podfile` and `Podfile.lock`, the two `Pods` xcconfig includes and the Pods workspace reference (net -185 lines). Unsigned debug, Dev release and production release builds pass and the CocoaPods notice is gone. **Owner steps**: install the Dev release with `./build-local`, confirm `./build-testflight` still produces an IPA, and delete the sentence "CocoaPods maps both variants to their matching debug/release settings." from `docs/ios-testing.md` line 46 (that file has your uncommitted edits, so I left it).
- [x] 7. Easy real sheets: saved verses, acknowledgements and the voice list are one native SwiftUI list sheet on iOS (`NativeListSheet`, channel `acquiro/native-sheet`), with the Flutter sheets kept for Android. Analyzer 9 issues, 274 tests pass, iOS build compiles. **iPhone checks remain**: each sheet in light, sepia and dark with the accent colour; Saved verses and Acknowledgements at the medium and large detents, the voice sheet at medium only; swipe to delete a saved verse, then Undo within 5 seconds; tapping a saved verse opens it in the reader; the row comes back in place after Undo (that is the live update; the sheet is modal, so the reader cannot save a verse while it is open); the empty Saved verses message; the Make Me a Hanzi license row opens the licence page; all three at the largest text size; the voice sheet's checkmark on the selected voice and choosing another voice.
- [x] 8. Platform skin (iOS) for the remaining Flutter surfaces; the reader and definition panel are excluded. One shared `lib/widgets/platform_skin.dart` (`SkinGroup`/`SkinTile` inset grouped rows, capsule `SkinButton`, `SkinIconButton`, `SkinSpinner`) is used by More, Search, Listen and its recording bar, AI API, Privacy, the pickers and the settings, transcript settings and grammar sheets. Android keeps its Material look. After the owner's iPhone check: titles are inline everywhere (large titles dropped), the Bible book list is flat again, search history chips are smaller, Listen has a gap between Pause and Stop, and the native list sheets set an explicit colour scheme (unverified, Swift not compiled here). Analyzer 8 issues, 313 tests pass, iOS build not run. **Departures from the plan, for you to accept or reject at slice 9**: icons stay `CupertinoIcons` (true SF Symbols stay on Glass surfaces); Search keeps its inline bar and `TextField` because the stock Cupertino search field's clear button cannot reach 44 pt; the definition panel's audio tab keeps its original code (it shares `word_audio_view.dart`); SnackBars, the API key dialog and the 'How to read' dialog stay Material; the global sheet theme and `app_theme.dart` are untouched. **iPhone checks remain**: each screen in all four themes with an accent (grouped cards must be visible on the settings and transcript sheets in sepia, dark and black); left-edge back swipe on every pushed screen; Acknowledgements and Saved verses readable in dark with the phone in light mode and in dark mode; the recording capsule at the largest text size and while recording on another tab; 44 pt targets on the clear, close and settings buttons; dark appearance and increased contrast; Reduce Motion; the book list separators.
- [ ] 9. **Gate: acceptance matrix.** Four themes by five accents, large text, reduced transparency, Chinese word taps, offline reading. **Reached; the owner chose to proceed on 2026-11-20 without running the checklist.** The checklist in [docs/slice9-acceptance.md](docs/slice9-acceptance.md) is still unrun, so this is a skip, not an acceptance: every item stays open and the slice 8 departures were not formally accepted. Build `4060a1f` compiles and is installed on the owner's iPhone (analyze 8 issues, 313 tests pass). After the slice 8 follow-up the owner reported everything passing except the reader swipe bug below.
- [ ] 10. Android: flavors, signing, Kotlin plugins, Material 3 skin, Play bundle size.
- [x] 11. Cleanup sweep: deleted the unused grammar sheet, `GrammarService`, `LoadingScreen`, `languageProvider` and `buildSearchResultGroups`; the settings buttons on More and Search, the Listen and saved transcript bar buttons, the transcript font size steppers and the 'How to read' button now use the Platform skin, and Listen's pull to refresh is `RefreshIndicator.adaptive` (Android keeps Material). Fixed every lint, including the `axisAlignment` and test deprecations. Analyzer 0 issues, 313 tests pass, Dev release iOS build compiles. Left alone: `definition_sheet.dart` (unused, but `docs/agent-conventions.md` points to it and it belongs to the definition panel), the reader and definition panel controls, the Listen transcript list's `ListTile` and progress bar, and the English versions reorder list's `ListTile` and `Checkbox`. **iPhone checks remain**: More and Search settings buttons; Listen bar buttons, pull to refresh on the saved transcripts list and the saved transcript screen's settings, copy and delete buttons; the transcript settings font size steppers, including disabled at 14 and 32; the 'How to read' button in reader settings.
- [ ] 12. Revisit: medium sheets, the Swift migration, word-data conversion.
  - Plan (not started, open questions for the owner): [docs/slice12-plan.md](docs/slice12-plan.md).

Reviewed against the working tree on 2026-11-10. Implementation status below does not establish physical iPhone validation.

## Daily-use milestone

Prioritise reliable Chinese Bible reading and listening for personal use. Keep other supported languages functional. Fix issues that interrupt or mislead reading and listening before major new features.

- [ ] Test the current working-tree build on iPhone: open and navigate passages, look up Chinese words, inspect definitions, use English translation, check audio, and assess AI explanations with real examples and providers in use. Record each failure with an example, expected and observed behaviour, and reproduction context.
- [ ] #3 Verify Israeli lookup with representative uses of 以色列 and 以色列人. Automated bundled-data checks pass for Gen 32:28 and Exod 1:1 (以色列 → Israel), and Exod 14:29 (以色列人 → an Israelite), including segmentation and readings. Original failure remains unspecified; check tap/hold and the displayed definition on iPhone before closing.
- [ ] #6 Verify Apple Mandarin speech playback and voice selection on iPhone. Image quality is tracked separately below.
- [ ] #7 Verify AI explanation quality and the original failure on iPhone. Explain, Breakdown, Translate, and bilingual Examples are wired to the selected Apple/OpenAI/DeepSeek provider.
- [ ] #26 Fix incorrect Chinese segmentation using concrete examples encountered while reading. Biblical name/material overrides are implemented and tested. Added a standalone 行 → xíng override after reproducing háng in Mic 6:8 行公义; 银行 retains yínháng. Fixed variant-reference entries masking ordinary meanings (以), Unicode token boundaries, and punctuation classification. General polyphonic/context-sensitive segmentation remains unresolved; defer KJV comparison until examples demonstrate a need.
- [x] Verify 圣经 in Matthew 22:29 on iPhone. User reported that the header showed “the Confucian classics”; Bible-context ordering now puts “the holy scriptures” first while retaining the other sense. Bundled-data regression and 22 focused tests pass; user confirmed the updated display looks good on iPhone.

Use a separate longer listening session when practical; it need not block the initial reading audit. Require it before closing listening-related issues or releasing meaningful listening changes. Other changes receive focused checks. Close items only after their user-facing behaviour has been checked, including on iPhone where needed; if the original failure cannot be reconstructed, record the representative checks performed.
- [ ] Reader: on a book's title page, swiping back to the previous book glitches the animation the first time only (owner, slice 8 iPhone check). Not reproduced; the reader is outside slice 8 and I changed nothing. What the code does: the swipe lands on page 0, which shows the previous book's last chapter, then `settleChapter` calls `context.go` to that book. go_router's `pageKey` is the route template, so every book shares one page and gets no route transition; `ReaderScreen` keys `_BookReader` by book, so a fresh state and `PageController` are built in one frame, and the new `_segmentCache` is empty, so that chapter is segmented again in that frame. Leading guess: a one-frame hitch on a cold segmenter or dictionary the first time. To confirm, profile the first swipe in a profile build and look at the frame after `settleChapter`. Likely fix if so: share the segment cache across books, or segment the preview chapter ahead of time.

## Investigate after urgent reading fixes

- [ ] #17 Evaluate the merged offline Components view on iPhone. It offers per-character radicals and structural parts from the selected word; check usefulness, definitions, missing data, layout and offline behavior. An engineering inventory of licensing questions is in docs/character-components-license-review.md; obtain a distribution assessment before public iOS release. The alternative Pleco character-info handoff was estimated but not implemented.

## Deferred ideas

- [ ] #9 Anki export — deferred; Bible sentence mining is not a current workflow.
- [ ] #13 Resize compact popup — revisit if the iPhone audit finds it difficult to use. The expanded sheet is draggable; the compact popup remains constrained.
- [ ] Consider World English Bible (WEB) — existing offline English translation meets current needs.
- [ ] Internet features setting — not a milestone priority. Default enabled; when disabled, prevent in-app network requests, cancel active requests where possible and discard late results, and hide affected controls where practical. Keep on-device AI available; temporarily use Apple AI where available. Preserve settings and downloads. External links remain available with confirmation; Apple language-resource downloads require approval for each download without changing the setting. Verify request blocking and confirmation flows. Exact implementation depends on platform capabilities.

## iOS daily-use verification pending

- [ ] Romans 14:10 / CUV data — 574 corrupt placeholders repaired across 507 verses, including 神的台前; verify rendering on iPhone. The parser skips 70 empty source records; their numbering/content consolidation has not been reinterpreted. Segmentation round-trip checks cover the 31,031 nonempty parsed verses, not missing verse content.
- [ ] Live listening — pause/resume implemented; verify microphone indicator, long pauses, resumed recognition, interruptions, and stop/save on iPhone. Buffered recognition and translation can finish while paused; no new audio is captured.
- [ ] Translation latency — smaller sentence chunks, serialized requests, obsolete-queue skipping, bounded result cache, and reused native translation sessions implemented. Controlled test with identical text and a simulated 30 ms translator: 830 ms before / 280 ms after for punctuation-complete provisional text. Measure actual recognition/translation/display latency on iPhone; unstable text retains the 800 ms debounce.
- [ ] Dictation accuracy — removed Apple's speed-biased fastResults option while retaining provisional results. Compare the same Mandarin recording/locale before and after; first results may arrive later.
- [ ] Apple AI heat/battery — obsolete generation is cancelled on panel selection/section changes, dismissal, and backgrounding; native generations are serialized. Profile the same device/workload before and after; no thermal or battery improvement established.
- [ ] Large transcript blocks — display chunks split at sentence punctuation and at clause boundaries after 40 UTF-16 units, preserving original text and session storage. Unpunctuated speech can still form a long block. Check long-session readability and translation context on iPhone.

## Local verification — 2026-11-10

- 2026-11-11: Fixed a transcript translation cache race where an in-flight request could repopulate the cache after it was cleared. A regression test reproduces that ordering; 21 focused listening and translation tests passed. iPhone behaviour remains unverified.
- 2026-11-11: Fixed AI context clipping for long passages with leading whitespace: selection offsets now stay aligned with the original text. A regression test and focused AI tests passed; explanation quality still needs iPhone validation.
- 2026-11-11: Fixed reused verse rows retaining revealed translation state after the verse reference changes. A widget regression and 12 focused reading/navigation tests passed; full navigation on iPhone remains unverified.
- 2026-11-11: Fixed a transcript-history race that could redisplay a deleted session after a stale refresh. A regression test and 16 focused listening tests passed; native listening behaviour remains unverified.
- 2026-11-11: Updated the English-version settings test for the collapsed language section. Full `flutter test --no-pub --reporter expanded` passed (129 tests), and `flutter analyze --no-pub` reported no issues. These checks do not establish device behaviour.

- Reproduced failing regressions before fixing: 以 returned only an old-variant cross-reference; Mic 6:8 行 returned háng; unknown supplementary characters were split into surrogate halves; fullwidth letters/digits were classified as punctuation while ASCII punctuation/whitespace were not.
- `test/chinese_reading_reliability_test.dart`: real-passage Israel/Israelite checks, Mic 6:8 pronunciation, 银行 compound preservation, and lossless segmentation of all parsed CUV text. Round-trip success establishes text preservation, not correct boundaries or definitions for every verse.
- `flutter test --no-pub --reporter expanded`: **123 tests passed**, including Chinese, Latin, Greek, reading selection, AI settings, listening lifecycle, and translation regression coverage.
- `flutter analyze --no-pub`: **No issues found**. `plutil -lint ios/Runner/Info.plist`: **OK**. `git diff --check`: **passed**.
- `flutter build ios --release --no-codesign --no-pub`: **built Runner.app** (unsigned; no device validation).
- Existing uncommitted changes retained; no commit or device deployment performed.

### Focused iPhone checks

- 2026-11-11: User confirmed that tapping and holding 以色列 in Gen 32:28 and 以色列人 in Exod 14:29 worked and their definitions were correct; Romans 14:10 displayed 神的台前. Reading mode and other cases below were not specified and remain to be checked.
- 2026-11-11: User reported Mandarin word-audio voices all played and were mostly clear after changing voices. They occasionally heard a tone glitch resembling a voice crack on 圣. Voice, reproduction frequency and cause were not identified; normal/slow playback and persistence still need focused checks. The audio tab and voice-selection flow were also reported as confusing.
- 2026-11-11: After the audio tab revision, the user confirmed it works and looks better on iPhone. The intermittent 圣 audio glitch remains open.
- 2026-11-11: User reported the Micah 6:8 check looked OK, covering 行 in 行公义 (xíng), opening the English translation, and previous/next verse controls. Reading mode was not specified.

- [ ] In verse and paragraph modes, tap/hold 以色列 (Gen 32:28, Exod 1:1), 以色列人 (Exod 14:29), and 行公义 (Mic 6:8). Check definitions, xíng pinyin/tone colour for 行, previous/next controls, and English translation.
- [ ] Check 以 in a passage and confirm ordinary meanings rather than only an old-variant reference; check cedar/material terms already covered by overrides. Record further wrong splits with exact references.
- [ ] Confirm Romans 14:10 renders 神的台前; navigate across chapters/books and bookmarks, and check pinyin/layout at preferred font size.
- [ ] With Pleco installed, use Links → Pleco and confirm the selected Chinese text arrives; without Pleco, confirm MDBG fallback.
- [ ] Test Mandarin normal/slow playback and persisted voice selection; evaluate Explain/Breakdown/Translate/Examples with the providers actually used.
- [ ] Run a longer listening session: pause/resume, interruptions, stop/save, recognition accuracy, real translation latency, long-text readability, heat, and battery. Automated mocks cannot establish these results.

## Completed

- [x] #25 Improve image search — merged in PR #1. Bing image search is the primary source, with Wikimedia fallback; real-result relevance and iPhone interaction remain unverified.
- [x] #5 Explore glass bottom nav — native iOS UITabBar is registered and used by AppShell; physical appearance still needs device verification.
- [x] #10 Search both languages — searches target text and selected English translation, merges matching verse references, and preserves English-only matches.
- [x] #12 Add Pleco integration — definition panel Links includes an encoded Pleco deep link with MDBG fallback; added missing `plecoapi` to `LSApplicationQueriesSchemes` on 2026-11-10 because the Links action uses `canLaunchUrl`. [Apple requires scheme declarations for detection](https://developer.apple.com/documentation/uikit/uiapplication/canopenurl%28_%3A%29); app handoff and MDBG fallback still need device verification.

- [x] #2 Fix popup next controls — arrows move between verses within the chapter in verse and paragraph modes

- [x] #11 Add pinyin toggle

- [x] Add optional Migaku-style Chinese tone colouring in verse and paragraph readers

- [x] #1 Add bookmark tabs
- [x] #4 Hide top bar on scroll
- [x] #8 Improve frequency list
- [x] #14 Add side hold gesture
- [x] #15 Stabilize frequency boxes
- [x] #16 Update frequency badges
- [x] #18 Design bookmark tabs
- [x] #19 Expand verse long-press area
- [x] #20 Fix verse gutter long press
- [x] #21 Enable bookmark tab reorder
- [x] #22 Fix bookmark navigation
- [x] #23 Animate cross-book bookmarks
- [x] #24 Fix cross-book bookmark switching
