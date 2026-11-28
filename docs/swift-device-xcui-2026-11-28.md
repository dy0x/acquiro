# Focused iPhone XCUI results, 2026-11-28

Source: integration `feature/personal-release-scope`, app HEAD `e21b77fa17a7dc14281474fe1d790e4dedbb4c9f`, plus the Recognition UI test in this commit. Signed Debug Acquiro Dev (`com.dyox.acquiro.dev`, version 0.1.0 build 1), team HB9AQ5KD6B, Apple Development identity. Production was not installed or launched.

Device: Dylan’s physical iPhone 17, UDID `00008150-000C09C92693401C`, iOS 27.2.1 (24B156). Paired, Developer Mode enabled, passcodeRequired false before the run. No simulator was booted.

## Executed on the iPhone

- `ListenUITests.testReturnToLiveFollowsStopsAndResumes`: passed, 1 test, 0 failures. Scroll-up stops following; new lines appear in the return control; tapping it follows again; flinging at the bottom keeps following; scrolling back to the bottom while paused resumes following. Inspected the exported “Return to live with new lines” screenshot.
- `RecognitionUITests.testRecognitionLocksDuringRecordingAndPauseThenUnlocks`: passed, 1 test, 0 failures. Recognition is enabled before start, disabled while recording and paused with the explanatory footer, then enabled after stop.

Both used `-ListenScriptedSpeech`, whose transcript store is a unique temporary folder. No microphone, user recording deletion, preference change, uninstall or container reset was used. Teardown stops scripted recording and returns to Bible. No chapter navigation was performed.

Result bundles (ignored build artifacts, retained locally):

- `swift/build/ListenFollow-device.xcresult`
- `swift/build/Recognition-final-device.xcresult`

Logs have the corresponding names ending in `.log`. An initial Recognition run failed because the medium settings sheet virtualizes the offscreen Recognition row; the test now scrolls to it. `Recognition-device.xcresult` retains that failure. `Recognition-scrolled-device.xcresult` records a test compile error, corrected before the successful final run. App assertions were not weakened.

## Host results

`swift/verify --fast` passed: 882 Swift Testing tests and six XCTest tests, plus resource-input and build-script checks. The signed device test build compiled app, extension and UI tests. `git diff --check` passed.

Full `swift/verify` stopped at its storage gate: 7.5 GiB available versus 8 GiB required. Before building, the documented cleanup removed only disposable checkout caches while no builds were active, raising available space from 7.4 to 8.6 GiB. Archives and source data were retained.

## Still unverified

The scripted engine prepares immediately, so Recognition locking during model preparation was not exercised. Recognition choice persistence, actual microphone capture, Faster versus More accurate quality/latency, offline recognition, interruptions and audio routes remain device checks. The first two runs did not validate transcript previous/next word navigation or reveal scrolling (#151), Characters rows, or reader settings; the follow-up below covers a focused subset. Live Activity Lock Screen/Dynamic Island controls, force-quit cleanup and phone-call behavior were not exercised; no Springboard or private API assertions were made. Keep those pending checks open.

## Follow-up: transcript navigation and read-only settings

App base `268a1fa`, same physical iPhone and Dev identity as above. Only UI tests and this evidence document changed; no application identifiers or implementation changes were needed. Existing DerivedData was reused. Final bundle: `swift/build/TranscriptReader-final-device.xcresult`; log: `swift/build/TranscriptReader-final-device.log`.

Final physical-device run: **2 tests passed, 0 failures**, 75.911 seconds:

- `ListenUITests.testTranscriptPreviousNextAndReveal` (60.601 s): starts scratch scripted speech, pauses after transcript growth, scrolls to the first line and taps its first word. Previous is disabled at the first word. Next selects 神; Previous returns to 起初. Next traverses 神 → 创造 → 天地 → 地 across the line boundary; Previous returns to 天地. Closing the sheet leaves Return to live available and the first line hittable. Characters opens and exposes Radical content for 天地. Teardown stops scratch recording and returns to Bible.
- `ListenUITests.testReaderSettingsAndAccentReadOnly` (15.309 s): opens Reader settings, asserts Reading aids and Pinyin, opens Accent and asserts its navigation title. No switch, swatch, chapter or reading-place control is changed.

Exported screenshots and attachment manifest: `swift/build/TranscriptReader-final-attachments/`. Inspected the settings first section, Accent page and Characters screenshot. Also inspected all three reveal screenshots from the earlier successful navigation-only run (`swift/build/TranscriptNavigation-selector-device.xcresult`, exported to `swift/build/TranscriptNavigation-attachments/`): 起初, 地 on line two and 天地 on line one are highlighted above the open sheet. This establishes same-line selection/reveal and cross-line reveal in both directions for these short lines; it does not establish long wrapped-line horizontal-position cases or initially occluded distant-line reveals.

The first focused attempt failed because transcript accessibility elements are `Other`, not `StaticText`. Its tree explicitly contained the expected first line. The selector was corrected without relaxing the word or navigation assertions. Retained failure: `swift/build/TranscriptNavigation-focused-device.xcresult`, with exported failure attachments. An initial command before the test was added selected no matching test (`swift/build/TranscriptNavigation-device.xcresult`) and is not counted as a pass.

Host check: `git diff --check` passed; signed device build compiled the changed UI tests. Full `swift/verify` was intentionally not repeated for this test-only follow-up.

Remaining limits: the scripted source is unbounded and this focused test pauses it for a stable expected word sequence, so navigation at a growing final-word boundary remains unverified. No deterministic end/growth control was added to the app. Characters is a first-visible-content smoke, not full component-row coverage. Live Activity public Springboard controls were not attempted in this focused follow-up; no Lock Screen, force-quit, real microphone or phone-call claims follow from these scripted runs. No simulator, production app, uninstall, reset, user recording deletion or preference edit was used.
