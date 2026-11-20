# Pending device checks

The owner tests when convenient, not at every gate. This file is the running list of what has been built but not yet seen on a phone, newest first. Agents add to it when a slice or gate ships; the owner ticks items off (or says "checked") and agents remove them. A gate checklist in `docs/swift-gate-N.md` has the full steps; this page only says what is still open.

Nothing in the Swift app has been checked by an agent on a screen. Automated checks cover logic only.

## Open

The phone has the build from commit `618beef` (everything in "Verified by the owner" and below, installed as Acquiro Dev; the TestFlight app is untouched).

### Queued fixes from the owner's round 1 (not built yet unless a slice says so)
- Hold a word for the small dictionary popup: slice 40.
- AI Powered on by default with Apple on-device on iOS 26 or later, and Examples failing on the first try: slice 41.
- More accent colours, standard and pastel, and a better picker.
- External sources open in an in-app Safari sheet instead of leaving the app (Pleco still opens Pleco).
- Verses a version leaves out (Matthew 17:21 and others in the BSB) show the KJV text, tagged KJV, instead of "BSB verse unavailable."

### Still to try
- [ ] Examples tool on several words with Apple on-device: it should answer the first time (it failed once, then worked). Slice 41 changes this.
- [ ] The Characters tab: the owner found a problem with a character while stepping through words. Say which character and what looked wrong.
- [ ] Tap a chip in the Characters tab: a small alert names the part, says "Standalone dictionary entry. Its meaning may not explain its role in this character." and gives that part's reading and meanings. Strokes with no entry say "No dictionary entry available for this component." Close dismisses it.
- [ ] One request per word and tool: with Apple on-device there is no error to provoke, so this only matters with a cloud key. Skip it unless you add a key.
- [ ] Cancelling while it generates: close the sheet or step to the next word mid-answer; the old answer never shows under the new word.
- [ ] Download a Mandarin voice in Settings, return to the app without relaunching: More → Audio lists it and the sheet's button plays it.
- [ ] The tone glitch on 圣 reported in `TODO.md` (2026-11-11): listen with two or three voices and note which one, if any.
- [ ] More: Saved Verses list (open, swipe to remove, Undo), Reader settings, Data from the old app, Acknowledgements and the font licence, Privacy Policy.

### Waived or not possible for now
- OpenAI and DeepSeek with a key, key entry and removal, "Use the key from the old app", airplane mode with a cloud provider, and "launch while locked" with a cloud key: the owner has no key and it is not a priority.
- Apple Intelligence off or "model still preparing" texts, and "This device does not support Apple on-device AI": needs turning Apple Intelligence off or an older iPhone.
- No Mandarin voice installed: the phone has one.
- Migration (gate 2): the owner does not care to test the Flutter import or the Keychain read of the old app's keys. Run `swift-gate-2.md` before anyone else's data matters.
- Supplementary-plane characters in the Characters tab: the bundled data has none, so this cannot be seen. A unit test covers it.

### Release blockers (not device checks)
- [ ] Privacy Policy text is the Flutter app's and is wrong for the Swift app.

## Verified by the owner

- Round 1 on the group C build (2026-11-21):
  - AI section: off state, turning it on, Apple on-device quality (acceptable), Explain, Sentence, Translate and Examples layouts, stepping while loading, Sentence staying chosen, backgrounding mid-answer, the settings hint and Open AI API, themes. A little warm over several requests, not much.
  - More → AI API: the menu and screen look right. Key entry not tried.
  - Word audio: speaker button, double tap, stopping on step, close, drag and tab switch, ducking other audio, Preview voice, themes.
  - Characters: picker and layout, 神, 圣灵, 面, 人, stepping keeps Characters chosen, no delay on first open, largest text sizes, rare glyphs (光).
  - External sources and Save verse in the sheet, and the sheet scrolling at large sizes.
  - English versions: switching KJV and BSB, KJV search, choice kept after quit, Acknowledgements.
  - Group A: Search, holding a verse for Save, Remove, Copy and Share, themes, and the tab order Bible, Search, More.
- Gate 1: reading and navigation, remembered position, English alongside, word lookup and the definition sheet, offline use, pinyin and tone colours, themes, fonts, text sizes, book list on a clean install. Found and fixed: two-digit chapter tiles, and the settings sheet keeping its old theme.
- Gate 1 not checked by the owner: Dynamic Type at the largest accessibility sizes (waived).
- Decided by the owner: back from a search result stays on the book list; the Search tab keeps the previous query and results.
