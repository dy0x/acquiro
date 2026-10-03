# iOS transcription validation

## Build requirements

Build with Xcode 26 or newer and an SDK containing SpeechAnalyzer and SpeechTranscriber. The application deployment target remains iOS 15; Listen checks iOS 26 and hardware availability at runtime. The Flutter toolchain and CocoaPods must be installed on the Mac.

From the repository, run `flutter pub get`, then `flutter build ios --no-codesign` to check native compilation. Open `ios/Runner.xcworkspace` in Xcode, select the Runner scheme and a supported physical iPhone running iOS 26 or later, configure signing, and build/run. Run RunnerTests in Xcode to check transcript storage, interrupted-session recovery, path validation, and deletion.

Linux validation cannot compile AVFoundation, Speech, Flutter's iOS bridge, or run XCTest. Native compilation and hardware validation are required before treating this feature as production ready.

Local validation completed with Flutter 3.47.6 / Dart 3.13.5: `flutter analyze --no-pub` reports no issues and `flutter test --no-pub` passes all 64 tests. Coverage includes recording across tab changes, the reader shortcut, transcript lookup, live-follow controls, saved history, source identity, finalized text stability, and stale snapshot ordering. No dependencies were added and `pubspec.lock` is unchanged.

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
