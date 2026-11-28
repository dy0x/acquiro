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

The scripted engine prepares immediately, so Recognition locking during model preparation was not exercised. Recognition choice persistence, actual microphone capture, Faster versus More accurate quality/latency, offline recognition, interruptions and audio routes remain device checks. These runs do not validate transcript previous/next word navigation or reveal scrolling (#151), Characters rows, or reader settings. Live Activity Lock Screen/Dynamic Island controls, force-quit cleanup and phone-call behavior were not exercised; no Springboard or private API assertions were made. Keep those pending checks open.
