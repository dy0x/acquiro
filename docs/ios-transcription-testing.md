# iOS transcription validation

Historical Flutter reference. Commands and source paths below refer to `archive/flutter-build`. For current development use `swift/verify` and docs/swift-conventions.md. Existing unchecked device results remain historical, not passes.

## Build requirements

Build with Xcode 26 or newer and an SDK containing SpeechAnalyzer and SpeechTranscriber. The application deployment target is iOS 26 ([ADR 0002](adr/0002-ios-26-minimum.md)); Listen still checks hardware and Apple Intelligence availability at runtime. The Flutter toolchain must be installed on the Mac.

From the repository, run `flutter pub get`, then `flutter build ios --no-codesign` to check native compilation. Open `ios/Runner.xcworkspace` in Xcode, select the dev scheme and a supported physical iPhone running iOS 26 or later, configure signing, and build/run. Run RunnerTests in Xcode to check transcript storage, interrupted-session recovery, path validation, and deletion.

Linux validation cannot compile AVFoundation, Speech, Flutter's iOS bridge, or run XCTest. Native compilation and hardware validation are required before treating this feature as production ready.

## Current behavior

Acquiro owns the microphone capture and SpeechAnalyzer session in a retained native service. Changing Flutter screens, navigating to Bible, or disconnecting the event listener does not stop recording. Mandarin locales are read from Apple's supported locale list. Hardware availability is checked separately.

The first model preparation may require a network download managed by Apple. Speech processing runs on-device after preparation; there is no cloud fallback. Only finalized transcript text is saved, not audio. There is no replay or retranscription recovery. Provisional text is displayed but excluded from saved session files.

An interruption, microphone route change, or audio-service reset stops the microphone, attempts to finalize pending analysis, and marks the session interrupted. Start a new session to resume. Acquiro does not automatically reactivate the microphone after a call. Bounded audio queues stop with a visible error if analysis cannot keep up; audio gaps are not silently discarded. A force quit or crash cannot keep recording; on next launch, unfinished stored sessions are marked interrupted.

## Device checks

1. Deny microphone permission and confirm an actionable error. Grant it through Settings and retry.
2. Confirm the actual Mandarin locales shown by the public API. Prepare the desired model, then enable airplane mode and record a new session.
3. Read Chinese speech for several minutes. Confirm provisional text is revised rather than duplicated and final paragraphs remain stable. Stop during speech and confirm final text is drained and saved.
4. Switch to Bible, navigate into a reader, and open dictionary definitions while speaking. Return to Listen and confirm no missing text.
5. Record while using another app and while the screen is locked for at least ten minutes. Check continuity and saved text after unlocking. Repeat over a full 45–90 minute lecture.
6. Receive a call or invoke an audio interruption. Confirm recording ends clearly, the interrupted flag is retained, final text survives, and a new session can start afterward.
7. Change wired/Bluetooth microphone routes. Confirm the session stops and reports the interruption. Start a new session on the new route.
8. Force quit during recording. Relaunch and confirm finalized saved text is recoverable and the session is labeled interrupted; provisional text may be lost.
9. Delete a saved session and confirm other sessions survive. Confirm deletion of the active recording is rejected.
10. Evaluate normal-seat room audio, names, theological terms, accent variation, and mixed Chinese/English against manually checked excerpts. Track transcription delay, battery consumption, thermal behavior, and memory over a full session.

Check screen-lock file writes as well as analysis: files use complete-until-first-user-authentication protection so writing can continue after the first unlock. This deliberately supports user-started locked-screen recording; validate on the target phone.

## Transcript recovery and translation resources

Saved transcript load failures offer Retry. Retry reads the same session without starting, stopping, or deleting a recording. Saved-history refresh failures keep the existing list and offer Retry.

Transcript settings check Apple's installed language resources when opened. They show whether Chinese–English needs a download or is ready offline. Setup shows preparation/download activity, then readiness or a failure with Retry setup. Apple controls download prompts; no percentage progress is available in Flutter.

On a physical iPhone, check installed and missing resources, cancel setup, interrupt the download, and retry. Reopen settings to confirm the installed status. Repeat while listening and confirm recording and finalized text continue. Simulate a saved-transcript read failure and retry the same session; confirm other saved sessions, reading preferences, and the live session survive. Check the status announcements with VoiceOver and large text in both themes.


## Swift physical-device automation

The native Swift target includes `AcquiroUITests`. With the owner's paired, unlocked iPhone and development signing available:

```sh
cd swift
xcodegen generate --quiet
xcodebuild -project AcquiroSwift.xcodeproj -scheme Acquiro \
  -destination 'id=00008150-000C09C92693401C' -configuration Debug \
  -derivedDataPath build/DerivedData -allowProvisioningUpdates \
  -resultBundlePath /tmp/acquiro-listen-device.xcresult \
  -only-testing:AcquiroUITests/ListenUITests/testRealMicrophonePauseResumeStop test
```

`ListenUITests/testRecordingBarAndBackground` (issue 70) records, checks the recording bar on Bible, sends the app to the Home Screen for 20 seconds, then uses Return to transcript and Stop from the bar.

`ListenUITests/testReturnToLiveFollowsStopsAndResumes` (#143) needs no speech. It launches with `-ListenScriptedSpeech`, which in Debug builds swaps the microphone for `ScriptedSpeechEngine` (a Chinese line every 0.6 s, saved to a scratch folder, so Saved Transcripts is untouched). It checks that a scroll up stops following and shows Return to live with a count, that the button jumps back and hides, that a fling at the bottom keeps following, and that scrolling back to the bottom resumes it. Use the same switch for any test that needs a live transcript to scroll.

Use a fresh result-bundle path for each run. This installs and launches `com.dyox.acquiro.dev`, handles the first microphone prompt, waits for real model preparation, records for ten seconds, pauses, resumes, changes tabs and stops. It saves screenshots as test attachments and leaves any transcript it creates intact. It does not revoke permissions, reset the container, delete existing transcripts or touch production. Speak Mandarin during the capture window to inspect actual recognition; the test asserts control transitions, not recognized wording. A missing model may require a network connection. A denied microphone needs Settings; the test fails with the app's accessibility description if preparation never reaches recording.

All interruption, offline, lock-screen, lecture-length and recognition-quality checks above still apply to Swift. Flutter's method-channel and RunnerTests commands are reference-only for Swift work.
