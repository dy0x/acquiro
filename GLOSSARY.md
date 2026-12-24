# Acquiro

Historical Flutter reference. Commands and source paths below refer to `archive/flutter-build`. For current development use `swift/verify` and docs/swift-conventions.md. Existing unchecked device results remain historical, not passes.

An iOS-first Bible reader for language learners, with bundled lookup that works offline. This glossary covers the language used to talk about how the interface is built. The Glass, Flutter and Bridge terms describe the Flutter app; the Swift rewrite has no Bridge ([ADR 0003](docs/adr/0003-native-swift-rewrite.md)).

## Language

**Glass surface**:
A control or bar drawn by iOS itself as Liquid Glass, such as the tab bar, a floating button, a menu or an alert.
_Avoid_: Native control, native widget, glass effect

**Flutter surface**:
Anything drawn by Flutter, including content that matches the look of a Glass surface without being one.
_Avoid_: Dart UI, custom widget

**Platform skin**:
The per-platform styling of Flutter surfaces: matching Liquid Glass on iOS, Material 3 on Android. Layout, type and reading themes are shared.
_Avoid_: Theme (that means the reading themes), adaptive style

**Shell**:
The part of the app that owns navigation: the tab bar, navigation bars, sheets, menus and alerts. Content screens sit inside it.
_Avoid_: Chrome, scaffold, frame

**Bridge**:
The contract through which Flutter asks iOS to show a Glass surface and receives its events back.
_Avoid_: Plugin, platform channel, native plugin

**Slice**:
A branch-sized piece of the Swift rewrite with its own PR into `swift-native-rewrite`.
_Avoid_: Task, ticket

**Gate**:
The end of a milestone: a build on the owner's iPhone, a checklist, and a PR left open for the owner to merge.
_Avoid_: Release, checkpoint

**Core**:
The `AcquiroCore` Swift package: domain logic with no UI imports.
_Avoid_: Backend, model layer

**Deuterocanon**:
The books the 1662 Book of Common Prayer reads "for example of life": 1 and 2 Esdras, Tobit, Judith, the Rest of Esther, Wisdom, Sirach, Baruch with the Letter of Jeremiah, the Song of the Three Children, Susanna, Bel and the Dragon, the Prayer of Manasses, and 1 and 2 Maccabees. They sit between the Old and New Testaments.
_Avoid_: Apocrypha (except as a source's own title), deuterocannon, 次经 in English text

**Word lookup**:
Inspecting a word from reading text in the bundled dictionary, with the surrounding text kept as context. In the Bible reader, previous and next move between known words in the chapter.
_Avoid_: Translation (that means showing text in another language)

**Lookup text**:
A piece of reading text Word lookup can act on: a verse, a paragraph, or a transcript line.
_Avoid_: Passage (that means a transcript line in older code), lookup session

**Reader**:
What shows the Bible once it is loaded: its reading contexts, the English beside the Chinese, the search match it highlights, the layout a chapter is shown in, and its toolbar.
_Avoid_: Reader session (session is avoided for reading contexts), reader view (that means the screen)

**Reading context**:
One of the places the reader can be showing: Reading, or one study tab. Exactly one is active at a time.
_Avoid_: Session, window

**Reading**:
The permanent main reading context, which cannot be closed. Search results and saved verses open here.
_Avoid_: Main tab, default tab

**Study tab**:
A pinned reading context that keeps its own place. Pinning one never moves the reader.
_Avoid_: Tab on its own (that means the tab bar), bookmark

**Preferences**:
The reader's stored choices: how the reader looks, the English version, Listen settings, AI choices and the word-audio voice. Saved verses, search history and study tabs are not preferences.
_Avoid_: Settings on its own (too many settings types), config

**Place**:
Where a reading context is: a book's title page, or a chapter with its top verse and how far that verse is scrolled.
_Avoid_: Position, anchor, location

**Transcript**:
The text of one Listen recording, live or saved.
_Avoid_: Session (in the UI and docs)

**Line**:
One piece of a transcript, ending at a sentence break or after a long clause. A line never starts with punctuation, and a piece of two characters or fewer is shown at the end of the line before it. The saved transcript keeps the text exactly as it was heard.
_Avoid_: Passage, entry, chunk, verse

**Live**:
The transcript following the newest speech as it arrives. Return to live brings it back.
_Avoid_: Auto-scroll, tail

**Active recording**:
The transcript the microphone is writing to, from when its file is created until it is completed, failed or dropped. It is left out of saved transcripts and cannot be deleted.
_Avoid_: Current session, live session

**Saved word**:
A vocabulary entry for a word and pronunciation, with its definition and the verses or transcript lines where the reader saved it. A saved word can have several of them and is distinct from a saved verse.
_Avoid_: Saved verse, flashcard (that means a review card exported to Anki)

**Regular width**:
A window wide enough for the iPad layout: the iPad full screen, and Split View or Slide Over when the app's share is wide. Narrower windows, and the iPhone, are compact width. Layout follows width, never the device.
_Avoid_: iPad mode, tablet layout

**English-only reading**:
Reading with the Chinese hidden, so the English is the reading text. Word lookup is off; search, sharing and saved verses use the English. It is a view: nothing stored changes.
_Avoid_: English mode, Chinese off

**Side-by-side verses**:
At regular width with Show English on and the Verse layout, each verse shows its Chinese on the leading side and its English on the trailing side, in one scroll. At compact width the English sits under the Chinese.
_Avoid_: Split view, parallel panes, two-pane reader
