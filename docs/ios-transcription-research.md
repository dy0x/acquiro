# Live Mandarin transcription in Acquiro

Historical Flutter reference. Commands and source paths below refer to `archive/flutter-build`. For current development use `swift/verify` and docs/swift-conventions.md. Existing unchecked device results remain historical, not passes.

Research date: 3 October 2026. These historical feasibility notes predate the implementation. See [iOS transcription validation](ios-transcription-testing.md) for current testing guidance.

## Recommendation

Build a small iOS prototype inside Acquiro, using Apple's SpeechAnalyzer with SpeechTranscriber. Proceed to a polished Listen feature only after it works from the user's normal seat during a real Mandarin lecture or sermon.

The personal-use case is strong: hear Chinese, read Chinese, consult individual words, and move to scripture without stopping the listening session. The dictionary interaction is already largely implemented. Commercial demand and willingness to pay remain unvalidated; existing transcription tools mean that transcription alone is unlikely to distinguish Acquiro.

The main risk is inaccurate source text, particularly unfamiliar words that a learner cannot independently verify. A plausible wrong character can produce a convincing but irrelevant dictionary definition. Good captions for general comprehension are not automatically good vocabulary-learning material.

## What the evidence establishes

Apple introduced SpeechAnalyzer in iOS 26, and describes its SpeechTranscriber model as suitable for long-form speech and distant speakers, including lectures. This is the relevant public framework to integrate; Acquiro would capture its own microphone audio rather than read another app's live transcript. [Apple WWDC overview](https://developer.apple.com/videos/play/wwdc2025/277/)

Apple documents live Voice Memos transcription in Simplified and Traditional Chinese on iPhone 12 or later, with regional restrictions. This supports the plausibility of the use case, but is not a substitute for checking public API capabilities. Do not equate Voice Memos availability with Acquiro's exact hardware/locale support. [Voice Memos guide for iOS 26](https://support.apple.com/en-gb/guide/iphone/iph00953a982/26/ios/26)

SpeechTranscriber exposes `isAvailable`, `supportedLocales`, and `installedLocales`. Query these on the actual device and select an explicitly supported Mandarin locale. Do not infer Mandarin, Cantonese, script, or mixed-language recognition from a generic Chinese label. [SpeechTranscriber](https://developer.apple.com/documentation/speech/speechtranscriber)

SpeechAnalyzer transcription does not send voice audio to Apple servers. Apple's speech-recognition authorization flow is specifically for SFSpeechRecognizer; microphone permission still applies. [Speech authorization](https://developer.apple.com/documentation/speech/asking-permission-to-use-speech-recognition?language=objc), [microphone permission](https://developer.apple.com/documentation/avfaudio/avaudioapplication/recordpermission-swift.property)

Models are downloaded and managed by the system, shared across apps, and subject to locale reservations. Setup needs an explicit asset preparation step and a retryable failure state. Recheck readiness before each session rather than assuming a previous download makes the feature permanently ready. [AssetInventory](https://developer.apple.com/documentation/speech/assetinventory?changes=_7)

Google Translate already documents near-real-time transcription for lectures, original-text display, and saved transcripts on iOS. Acquiro's value would be the combined reading/lookup workflow, not an unprecedented transcription capability. The user's reported app-switching limitation has not been independently reproduced. [Google Translate transcription](https://support.google.com/translate/answer/9724492?co=GENIE.Platform%3DiOS&hl=fr)

## Background behavior: separate the cases

| Situation | Intended behavior | Evidence or remaining work |
| --- | --- | --- |
| Listen to Bible tab | Capture and analysis continue | App architecture controls this; recording must not belong to a screen |
| Dictionary popup open | Capture continues; scrolling pauses | App architecture controls this |
| Another app foregrounded | Continue recording and attempt live analysis | Background audio recording is supported; verify the complete analysis pipeline |
| Screen locked | Same as above; disk writes continue | Validate analysis and protected-file access on hardware |
| Call, Siri, input route change | Show an interruption or gap; recover where possible | Handle session notifications and rebuild audio input as needed |
| Force quit, crash, reboot | Stop; recover previously persisted transcript | Do not promise recording survives process termination |

Apple explicitly documents `UIBackgroundModes = audio` for recording through backgrounding and screen lock. Calls, alarms, and competing audio sessions can still interrupt it. This is a supported audio use case; a timer, Live Activity, or background isolate is not the recording mechanism. [Recording category](https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/record?changes=_1)

The documentation reviewed does not provide an unconditional guarantee that every SpeechAnalyzer configuration continues producing live results throughout a locked, hour-long Flutter recording. Make that a device-test gate. Keeping capture and persistence native allows recorded audio to be retranscribed if analysis fails, provided audio retention is enabled.

## Findings from this repository

- `lib/services/segmentation_service.dart` takes arbitrary text and returns dictionary-backed segments. It can be reused for modern spoken Mandarin, but longest-match segmentation is context-blind and capped at six characters. Test ambiguous boundaries and names rather than assuming Bible performance transfers perfectly.
- `lib/widgets/tappable_chinese_text.dart` already supports tap-to-panel, long-press-and-drag lookup, pinyin, tone coloring, and selection highlights.
- `ReaderSelection` requires Bible coordinates and uses them in cache identity. Generalize identity before using it for transcript text; fabricated book references would contaminate selection and cache behavior.
- `definition_panel.dart` supplies Bible coordinates to grammar features. `ai_service.dart` labels Chinese as Biblical/Classical and prompts around a verse. These features need transcript-specific context or should be unavailable in the first Listen version.
- `app.dart` uses StatefulShellRoute, which is suitable for a Listen branch that preserves independent navigation history.
- `app_shell.dart` hides the navigation bar inside the reader. Add an active-recording shortcut in the reader or expose navigation while a session is active, so returning to Listen is easy.
- iOS currently targets 15.0. Its plist has no microphone purpose string or background audio mode. Keep Bible reading compatible with the existing deployment target and gate the new service with iOS availability checks; compile with an SDK that includes the APIs.
- The project already uses UIScene and FlutterImplicitEngineDelegate. Register channels through the implicit-engine/plugin registrar path, rather than accessing a root FlutterViewController in the old launch callback. [Flutter UIScene guidance](https://docs.flutter.dev/release/breaking-changes/uiscenedelegate)
- The current code includes optional network services, despite the older project overview describing everything as local. The new transcription path can be on-device; make privacy descriptions specific to that path and distinguish optional AI actions.

## Proposed architecture

```text
iPhone microphone
    -> native capture service
        -> optional audio journal
        -> audio conversion -> SpeechAnalyzer + SpeechTranscriber
            -> native transcript journal and session snapshot
                -> Flutter channel -> app-level Riverpod controller
                    -> Listen paragraphs -> segmentation -> existing dictionary UI
```

Create a retained native session owner, not a widget-owned recorder. It owns AVAudioSession, AVAudioEngine, converter, analyzer, stream tasks, persistence, and interruption handling. Flutter controls the session and displays its state. Native capture must not wait for Flutter to acknowledge each buffer or result.

A MethodChannel can carry commands and an EventChannel can deliver updates. Send native-to-Flutter events on the main thread, but do audio and journal work away from it. Flutter's background-isolate channel support does not accept unsolicited host events, so a Dart background isolate is not the solution for this stream. [Platform channels](https://docs.flutter.dev/platform-integration/platform-channels?tab=ios-channel-objective-c-tab), [isolate limitations](https://docs.flutter.dev/perf/isolates)

Suggested commands: capabilities, prepareLocale, startSession, stopSession, getSnapshot, listSessions, readSession, deleteSession. Suggested events: stateChanged, transcriptDelta, interruption, routeChanged, modelProgress, error. Add monotonically increasing sequence numbers so Flutter can request a snapshot when it reconnects or misses updates.

Session state should distinguish idle, preparing, recording, interrupted, stopping, completed, and failed. Also distinguish capture health from analysis health: an active microphone does not necessarily mean the transcript is current.

## Native implementation sequence

1. Check OS availability, transcriber hardware support, and supported locales. Let the user choose the recognized language independently of the selected Bible language. Keep the actual resolved locale visible in settings.
2. Create the configured transcriber and prepare its assets. Display download progress before the first lecture and test operation in airplane mode after setup.
3. Add `NSMicrophoneUsageDescription`; request recording permission after the user initiates Listen. Add the audio background mode. Do not add the legacy server-recognition permission flow unless actually introducing a legacy backend.
4. Start with `playAndRecord` and a measured choice of audio mode. Apple's record-only category silences output; `mixWithOthers` may allow other apps' playback, but it does not confer microphone sharing or access to their internal audio. Compare default and measurement modes on the same room audio. [Audio mixing](https://developer.apple.com/documentation/avfaudio/avaudiosession/categoryoptions-swift.struct/mixwithothers?changes=_10_8&language=objc), [measurement mode](https://developer.apple.com/documentation/avfaudio/avaudiosession/mode-swift.struct/measurement?language=_1)
5. Determine the supported input format with SpeechAnalyzer, then convert microphone buffers explicitly. Do not hardcode a sample rate or assume the analyzer resamples automatically. [Audio format API](https://developer.apple.com/documentation/speech/speechanalyzer/bestavailableaudioformat%28compatiblewith%3Aconsidering%3A%29?changes=_5)
6. Feed an AsyncSequence of AnalyzerInput and consume the transcriber's result sequence concurrently. Preserve a coherent audio clock through pauses and route rebuilds. Use a bounded capture queue; if processing falls behind, signal a gap or analysis lag rather than silently growing memory without limit.
7. Save finalized results before emitting UI updates. If the Flutter listener disconnects, keep the native session running and later supply an authoritative snapshot.
8. On Stop, cease capture, complete the input stream, finalize pending analysis, drain final results, persist completion, and release audio resources. A fatal analyzer error requires recovery with a new analyzer, not indefinite reuse of the finished object. [Analyzer lifecycle](https://developer.apple.com/documentation/Speech/SpeechAnalyzer)
9. Observe interruptions, route changes, and audio service resets. Persist an explicit gap if audio is lost; do not invent continuity. [Interruption handling](https://developer.apple.com/documentation/AVFAudio/handling-audio-interruptions)

The widely used `speech_to_text` package describes its scope as short commands and phrases rather than continuous listening. A small Acquiro-specific native bridge is the more appropriate starting point for a lecture-length feature. [Package documentation](https://pub.dev/packages/speech_to_text/versions/7.4.0)

## Results, dictionary selections, and accuracy

Start with `.volatileResults` enabled and `.audioTimeRange` attributes. Evaluate confidence attributes as a diagnostic aid. Avoid `.fastResults` initially: it explicitly trades accuracy for responsiveness, and Apple's progressive presets enable it. Compare configurations on identical recordings before choosing a default. [Reporting options](https://developer.apple.com/documentation/speech/speechtranscriber/reportingoption), [preset configurations](https://developer.apple.com/documentation/speech/speechtranscriber/preset), [result attributes](https://developer.apple.com/documentation/speech/speechtranscriber/resultattributeoption?changes=_3)

Persist session ID, segment ID, text revision, audio start/end, finalized status, locale, and optional alternatives/timed spans. Volatile results replace hypotheses for their audio ranges; do not append every update. Use time ranges and finalization boundaries to reconcile updates when phrase boundaries change. [Result semantics](https://developer.apple.com/documentation/speech/speechtranscriber/result)

Render finalized paragraphs as dictionary-enabled text and a changing provisional tail beneath them. By default, allow lookup only on stable text. If that produces too much delay, support lookup on a frozen copy of provisional text and identify it as provisional. Never move a definition to a different word because the recognizer revised its output.

Use UTF-16 offsets when bridging text ranges into Dart selection logic. Apple's attributed-string indices cannot be passed directly as Dart string offsets. Audio token boundaries also need not match dictionary word boundaries; derive a dictionary word's playback span from intersecting timed runs.

Pause automatic following on lookup or manual scrolling; keep recording running. Preserve scroll position as new paragraphs arrive. Offer Return to live and a count of new passages. For long sessions, use a lazily built list and segment-level caches, not one ever-growing Text.rich block.

Generalize ReaderSelection with a source identity that can represent either Bible coordinates or transcript session/segment/revision coordinates. Keep text context and its selected range source-neutral. Audit cached AI results and grammar/reference features as part of that change. Do not change Bible order or canonical metadata.

Apple documents contextual phrase biasing and custom language models specifically for DictationTranscriber. The reviewed documentation does not establish the same behavior for SpeechTranscriber. Do not promise a sermon vocabulary list will fix the new model; test names and theological words without relying on that feature. [Contextual strings](https://developer.apple.com/documentation/speech/analysiscontext/contextualstrings?changes=_1)

Confidence is an estimate, not proof that the text is correct. Consider subtle low-confidence indication after testing calibration. Leave user corrections and alternative selection for a later phase; avoid automatic AI rewriting of the source transcript.

## Persistence and recording controls

Use app-private files or a database for sessions, rather than SharedPreferences for an hour of transcript/audio. A native append-only journal plus periodic atomic metadata snapshots is a reasonable prototype. Recover completed segments after a crash and label unfinished sessions as interrupted.

Audio retention is a product choice: saving it helps replay and recovery but increases storage. An optional short rolling buffer can support recent replay without retaining a full recording. Any retranscription fallback requires sufficient retained audio.

Test writes during lock, including file rotation and creation of new journal files. Apple's complete file protection prevents locked reads/writes; choose a documented protection class suitable for the required recording behavior while retaining encryption. [File protection](https://developer.apple.com/documentation/foundation/urlfileprotection?changes=l_9)

Show clear recording status across Listen and Bible, including duration, capture interruption, and analysis lag. User-initiated recording with a clear indicator fits the intended background-audio purpose; Apple requires recording consent and an indication. These are product requirements, not a request for additional approval to conduct this research. [App Review guidelines, 2.5.4 and 2.5.14](https://developer.apple.com/app-store/review/guidelines/)

## Validation gates and delivery order

First milestone: a native-backed Listen screen with Mandarin text and diagnostic logs. Before dictionary refactoring, test a full 45–90 minute session on the actual iPhone, including Bible navigation, another app, and lock/unlock.

Measure first-result delay, finalization delay, missing/duplicated passages, character error rate on manually checked excerpts, unfamiliar-word correctness, battery drain, temperature, memory growth, and interruption recovery. Character error rate is more useful than space-delimited word error rate for Chinese. Include church names, Bible names, theological terms, numbers, and a Chinese-English passage.

Suggested initial targets, not claimed engine performance: median provisional delay below two seconds, most finalized passages within five seconds of a natural phrase boundary, and no unexplained gaps during a one-hour uninterrupted test. Accuracy needs a task-based gate: can the user follow the lecture and trust selected unfamiliar words without repeatedly being misled? Adjust latency targets after observing natural continuous speech.

Test at the normal seat and a closer seat, with the phone on a desk versus in hand. Compare the same captured excerpts across configurations. If speech is poor only at distance, improve placement or audio input before adding model complexity. A direct lecture-system feed is an optional future input, not a dependency for the prototype.

Then deliver in order:

1. Native capture, asset setup, transcript results, and background validation.
2. Listen navigation, global status, stable paragraphs, dictionary reuse, and Return to live.
3. Durable session recovery, optional retained audio, export/deletion, and interruption polish.
4. Replay, vocabulary bookmarks, corrected selections, optional Live Activity, and possible scripture-reference detection.

Keep Latin/Greek speech recognition, simultaneous speaker labeling, automatic translation, and summaries outside the first version. They do not resolve the core risk of reliable Mandarin text from room audio.

## Open questions requiring hardware or user testing

- The user's iPhone model, OS, supported Mandarin locales, and available model assets.
- How output script behaves for the supported locale and whether Taiwanese-accented or mixed-language speech meets the need.
- Live analysis continuity during long background/locked sessions and low-power/thermal conditions.
- Real-room recognition quality, especially unfamiliar domain terms.
- Whether stable-only lookup feels timely enough during continuous speech.
- Whether the integrated workflow is sufficiently useful to become a habit; broader paid demand remains a separate validation exercise.

No iOS implementation or device benchmark was performed as part of this research. The recommended next action is the native feasibility prototype, with background transcription and room accuracy as explicit gates.
