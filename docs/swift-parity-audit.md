# Chinese and Listen parity audit

Source audit for #80 against origin/master 75a7bde, 22 November 2026. Dependencies #74, #75, #76, #78 and #79 are closed. This does not establish owner acceptance. No simulator, installation, upload or phone interaction was used.

## Behaviour map

Paths are relative to the repository root. Swift package tests are under `swift/Packages/AcquiroCore/Tests`, grouped by the package named below. Implemented means source exists, not that device quality has passed.

| Flutter reference | Swift disposition and evidence | Remaining evidence |
| --- | --- | --- |
| `lib/screens/reader_screen.dart`, `lib/data/bible_repository.dart` | `swift/App/Reader/ReaderView.swift`, BibleKit implement bundled CUV, KJV and BSB. Other English versions, Greek and Latin are deferred by #67. | Airplane-mode cold launch. |
| `lib/widgets/paragraph_view.dart`, `verse_widget.dart` | `swift/App/Reader/ParagraphPage.swift`, `ChapterPage.swift` implement both modes. Swift splits long paragraphs into blocks. English-only search opens verse mode. | Long chapters, scrolling and restored position. |
| `lib/widgets/tappable_chinese_text.dart`, `definition_sheet.dart` | `swift/App/Lookup/LookupModel.swift`, LookupKit and DictionaryKit implement tap, hold, slide, definitions, pinyin and tones. | Matthew 10 失丧 reproduction in #97; phone hold/slide. |
| No iPad-specific layout: Flutter stretched the phone layout across the iPad. | Deliberate difference (spec #124). At regular width, from the size class and window width, never the device: a floating top tab bar with no sidebar (`swift/App/Shell/AppShell.swift`), a readable-width reader column and side-by-side verses (`swift/App/Reader/ReaderView.swift`, `ChapterPage.swift`), a definition panel on the chosen side (`swift/App/Lookup/DefinitionSheet.swift`), with the verse order and panel side in Reader settings (#173), the live transcript beside the reader or a floating recording island in place of the recording bar (`swift/App/Listen/TranscriptColumn.swift`, `RecordingAccessory.swift`, #174) and readable width on other screens (`swift/App/Theme/ReadableWidth.swift`). SettingsKit `ReaderLayout` decides compact or regular width, caps and arrangement, host-tested; compact width is the iPhone layout unchanged. | The iPad lists in `docs/swift-pending-checks.md`, including the portrait reflow when the panel opens. |
| `lib/widgets/study_tabs.dart` | `swift/App/Reader/StudyTabsStrip.swift` and LibraryKit (`ReadingContexts`) implement eight persisted tabs with separate positions. | Force-quit restoration and closing active tab. |
| `lib/widgets/settings_sheet.dart`, `lib/data/preferences.dart` | `swift/App/Settings/ReaderSettingsSheet.swift`, SettingsKit implement fonts, sizes, themes, tones and layout. Deliberate accent and English fallback differences are in the rewrite plan. | Largest text and themes. |
| `lib/screens/search_screen.dart`, `lib/data/search_history_provider.dart` | `swift/App/Search/SearchTab.swift`, SearchKit and LibraryKit implement substring search and persisted history. Only selected English version searched. | Search-to-reader navigation. |
| `lib/data/saved_verses_provider.dart`, `lib/widgets/definition_panel.dart` | `swift/App/More/SavedVersesView.swift`, `swift/App/Reader/VerseActions.swift`, LibraryKit implement copy/share/save. Swift saved verses persist beyond the session. | Relaunch and share destination. |
| `lib/services/word_audio_service.dart` | `swift/App/Audio/AVSpeechWordSpeaker.swift`, WordAudioKit implement Mandarin speech and voice choice. Slow playback declined. | Headphones and recording interaction. |
| `lib/services/character_components.dart`, `lib/widgets/word_frequency_view.dart` | `swift/App/Lookup/CharactersSection.swift`, ComponentsKit and DictionaryKit implement components and frequency. Missing-part overrides have a licence/provenance note. Deliberate difference (#149): Pleco-style Radical and Components rows with each part's pinyin and meaning from the components file, in place of Flutter's chips and CC-CEDICT alerts. | Device readability. |
| `lib/services/ai_service.dart`, `apple_ai_service.dart` | `swift/App/Lookup/AISection.swift`, AIKit implement Explain, Examples, Sentence and Translate. Apple defaults on where supported; Flutter defaulted off. No silent cloud fallback. | Model accuracy and usability. |
| `lib/services/image_search_service.dart` | `swift/App/Lookup/ImagesSection.swift`, ImageSearchKit implement Bing then Wikipedia/Commons search fallback, enlargement and source links. | #96 dictionary senses; #98 failed image hosts; relevance on phone. |
| `lib/screens/listen_screen.dart`, `lib/services/transcription_service.dart` | `swift/App/Listen/ListenTab.swift`, `AppleSpeechEngine.swift`, ListenKit implement locale, prepare/start/pause/resume/stop, provisional/final text and following. Deliberate differences (#142, #143): pause and stop sit in the recording bar, which also shows on Listen; no "Listen" title; the start button always says "Start listening" (Flutter said "New session" after a session); Return to live is a floating button, and following stops after a scroll of about 24pt rather than any touch and resumes at the bottom. A recording with no finished text is deleted instead of saved as "0 passages", with the notice "Nothing was transcribed, so no transcript was saved.", and empty transcripts already saved are deleted at launch (#147). Lines skip leading punctuation and spaces, a line of two characters or fewer is shown at the end of the line before it, and Saved Transcripts says "N lines" for the lines shown, where Flutter said "N passages" for engine segments; the saved file is unchanged (#146). The definition sheet for a transcript word has previous and next arrows across the transcript's lines, which Flutter's did not (#151). Transcript settings offers Recognition (#144): Faster, the default, asks Apple for fast results, which Flutter never did; More accurate uses Flutter's options. A recording shows as a Live Activity with Pause/Resume and Stop (#150); Flutter had none. | Permission, installed model and actual speech checks. |
| `lib/widgets/app_shell.dart`, `lib/data/transcription_provider.dart` | `swift/App/Listen/RecordingAccessory.swift`, `swift/App/Audio/AudioSessionCoordinator.swift`, ListenKit implement recording elsewhere, return, stop and interruption recovery. | Locked/background, long recording, audio routes. |
| `lib/screens/listen_screen.dart` saved sessions | `swift/App/Listen/SavedTranscriptsView.swift`, ListenKit implement history, copy, confirmed deletion and interrupted recovery. | Force quit during recording and relaunch. |
| `lib/data/transcript_translation_provider.dart`, `lib/widgets/transcript_settings_sheet.dart` | `swift/App/Listen/AppleTranslator.swift`, `TranscriptSettingsSheet.swift`, ListenKit implement Fast/Fluent, readiness/setup, sizes, pinyin, tones and English lines. | Installed fast-model readiness and gate-5 fixes. |
| `lib/screens/more_screen.dart`, credential and legal screens | `swift/App/More/MoreTab.swift`, AboutKit and CredentialsKit implement legal text and Keychain credentials. | Migration rehearsal waived only for owner's personal data. |

## Privacy comparison

The shared bundled policy now describes Swift. Do not publish it as a claim about an older installed Flutter version.

| Data | Source and flow | Comparison |
| --- | --- | --- |
| Preferences, position, tabs, saved verses and searches | `swift/App/AppModel.swift` uses UserDefaults-backed SettingsKit and LibraryKit stores. ListenKit saves final transcript JSON under Application Support/Listen. OS backups may include it. | Saved verses now persist; legacy transcript import copies originals. |
| API keys | `CredentialsKit/CredentialsKit.swift` uses Keychain. | Current Flutter `lib/services/credential_store.dart` also uses secure storage. Policy's preferences claim was stale for both. |
| Microphone | `swift/App/Listen/AppleSpeechEngine.swift` uses SpeechAnalyzer on device. `swift/project.yml` declares microphone permission and background audio. Saved sessions contain text rather than audio. | Cloud AI selection does not change transcription. Runtime behaviour requires iPhone proof. |
| Translation | `swift/App/Listen/AppleTranslator.swift` uses Apple Translation and model downloads. | Separate from cloud AI. No new Apple retention claim made. |
| Cloud AI | AIKit sends selection, bounded passage, dictionary meanings, pinyin, instructions and model with the chosen provider's key. Opening a tool or changing words can start requests. OpenAI payload sets `store: false`. | `docs/swift-ai-privacy.md` records fields and memory-only answer caching. The flag does not establish provider retention. |
| Images | `swift/App/AI/AppleImageQueryResponse.swift`, ImageSearchKit and `swift/App/Lookup/RemoteImage.swift` plan locally with word/context/meanings, send search terms to Bing/Wikimedia services and fetch images from their hosts. | Search fallback does not imply image-host fallback. Image addresses may be HTTP. Hosts receive connection metadata. |
| Dictionaries and sharing | Lookup actions and `swift/App/Lookup/InAppSafari.swift` send selected words to chosen destinations; share sends chosen text. | Bundled definitions require no network. |

No external retention promise was added. The policy describes requests controlled by code and refers readers to provider terms.

## Host and device evidence

`python3 scripts/test-build-testflight.py` passed. Fake tools verify production identity, build/version forwarding, export-only destination, unsigned mode without export and invalid input rejection before tool invocation. This is command verification, not signing proof.

`swift/verify` passed on the final run, including all package targets and the unsigned iOS device build. The AboutKit policy parser expectation was updated to the new effective date. Shell syntax and `git diff --check` passed.

The first real unsigned archive and `swift/verify` attempts failed with disk-full errors. Only this checkout's generated package `.build` directory was removed to recover space. An unsigned retry hit a disk I/O error in the existing Xcode archive database. A subsequent signed archive succeeded at `/tmp/acquiro-parity-signed/Acquiro-20261122.xcarchive`. `codesign -dv` confirmed `com.dyox.acquiro`, arm64 and team HB9AQ5KD6B. Export then failed with `No Accounts` and no `iOS Distribution` certificate with private key for that team. An Xcode account and distribution signing credentials are required before an upload-ready IPA can be produced. No IPA exists and nothing was uploaded. Logs are `/tmp/acquiro-parity-signed.log`, `/tmp/acquiro-parity-archive-retry.log` and `/tmp/acquiro-parity-verify-final.log`. The archive is a temporary local artifact, not release acceptance.

Static resource review of `swift/project.yml` found CUV, BSB, KJV, four Noto fonts, generated dictionary, privacy text, OFL text and the unmodified character-component folder. AboutKit acknowledgements cover the texts, CC-CEDICT, frequency lists, Noto and Make Me a Hanzi. Dictionary generation produced 197,925 terms. No data or licence was removed.

Static accessibility review found labelled Images controls and source values, lookup verse accessibility actions, labelled reader settings, Dynamic Type in paragraph/transcript layout and Reduce Motion in the peek card. The peek card is accessibility-hidden; verify equivalent word actions through the definition sheet. Static review does not prove VoiceOver or large-text usability.

Historical pre-acceptance status: keep #80 open. `docs/swift-gate-5.md` records partial owner results, not whole-app acceptance. Remaining iPhone checks include airplane-mode cold launch and lookup, saved-state restoration, VoiceOver navigation/word actions, largest text, all themes, microphone denial/setup, translation readiness, locked/background recording, interruptions, audio routes, long recording and image relevance/failure handling. Recheck the gate-5 fixes. Production signing and export validation remain separate release checks.

Follow-up slices are #96 for 井 and 狮子 dictionary senses, #97 for Matthew 10 失丧 segmentation and #98 for image-host failures. These were identified before final owner acceptance. UI changes require Opus and Impeccable.

## Removal plan after acceptance

1. Record explicit whole-app owner acceptance, build and accepted deferrals. Complete or explicitly defer device gates. Closed feature issues do not imply acceptance.
2. Preserve `archive/flutter-build`, which exists locally and on origin at this audit base, and Git history.
3. Use a separate reviewed cleanup slice to remove `lib/`, `test/`, `ios/`, Flutter-only platform folders, pubspec/lock files and Flutter-only build/test tools after checking tracked consumers. Preserve `assets/`, `docs/data-sources/`, legal text and every Swift resource/build input.
4. Update CI, README and agent guidance for Swift. Retain historical ADRs and archive references. Keep root wrappers forwarding to `scripts/`.
5. Run full `swift/verify`, release command tests and resource/licence checks. Archive/export with unused version/build, inspect signing and IPA contents and obtain release approval before distribution. Do not install production during ordinary testing.

The plan above records the pre-acceptance gate. Owner acceptance and cleanup are recorded below.

## Owner acceptance and source retirement (22 November 2026)

The owner said "ok we are at parity" after Dev `5096c9e` was installed, as relayed by the parent task. This is owner acceptance, not automated device proof. Issues #96, #97 and #98 remain open as post-parity follow-ups. Unchecked device items above retain their historical status. No device installation, simulator, upload or production interaction was performed for this deletion-only slice.

Cleanup base is `5096c9e098c3014629e69769470dcf86a46c2806`. Local and origin `archive/flutter-build` both point to `875004bf550244b0b114a86e6ab83db6ce36c987`; neither was changed. Removed components are `lib/`, `test/`, `ios/`, `android/`, pubspec files, analyzer config, Flutter device scripts, and generators whose outputs were Dart/platform code. Shared data import utilities, icon vector sources, KJV reconciliation ledger, all existing assets/licences, historical docs and Swift migration fixtures remain. No Flutter CI workflow existed.

The only Swift consumer of Dart was the dictionary generator's override file. Its entries now live in `assets/data/chinese_dictionary_overrides.json`. The generated SQLite SHA-256 is identical before and after: `d2db1219724f9e4200423de8600b81cbda9ac8b186b15f9e9d745fbb65efa760`. All 418 existing tracked assets, licence and Swift files except that generator were compared byte-for-byte with the base and were unchanged. This includes app source and resource specifications. The local evidence manifest `/tmp/acquiro-retirement/preserved-inputs.json` has SHA-256 `1ce929080e9411abbdb9d6352b24752d828e6514bf80e424fb61ea82531af415`. No source snapshots were committed.

`scripts/check-resource-inputs.py` validates all declared native resource paths, dictionary banks/indexes, override data and retained source/licence notices. It fails on missing or empty files. Remaining Flutter/Dart mentions in Swift are migration keys, compatibility models, reference test provenance or historical documentation. Active scripts have no Flutter/Dart command or source dependency. Historical documents point to the archive.

Production export remains blocked by the previously observed missing Xcode account and distribution certificate/private key. [#100](https://github.com/dy0x/acquiro/issues/100) carries that work forward. No new archive or IPA was produced in this cleanup. The existing signed archive is historical evidence only.

Cleanup validation passed: full `swift/verify` (all host package targets and a new unsigned iOS device compile), `python3 scripts/test-build-testflight.py`, `python3 scripts/check-resource-inputs.py`, shell syntax and `git diff --check`. Logs are `/tmp/acquiro-retirement/verify.log`, `release-tests.log`, `dictionary-before.log` and `dictionary-after.log`. No new device evidence is claimed. The unsigned build emitted Xcode's generic-device operating-system-version warning and completed with `OK`.
