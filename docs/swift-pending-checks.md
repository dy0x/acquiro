# Pending device checks

The owner tests when convenient, not at every gate. This file is the running list of what has been built but not yet seen on a phone, newest first. Agents add to it when a slice or gate ships; the owner ticks items off (or says "checked") and agents remove them. A gate checklist in `docs/swift-gate-N.md` has the full steps; this page only says what is still open.

Nothing in the Swift app has been checked by an agent on a screen. Automated checks cover logic only.

## Open

The phone has the build from commit `43a5d4d` (everything below, installed as Acquiro Dev; the TestFlight app is untouched). Nothing below has been tried on it.

### Hold a word: small dictionary popup (slice 40, branch `swift-rewrite/40-hold-peek`)
Nobody has seen the card or tried the gesture; the gesture choices below are reasoned from the code, not tested.
- [ ] Hold a Chinese word for about a third of a second: one medium haptic, the word gets the same mark a tap draws, and a card appears just above the finger with the word, its pinyin, the frequency pills (e.g. "Bible #19", "Daily life #1,896") and numbered meanings. It fades and grows in quickly; it does not slide in from somewhere else. A short entry gives a short card (it hugs its content, up to 220 pt).
- [ ] Keep holding and slide along the line, then down onto the next line and into the next verse: the card and the mark follow each word, with a light tick per new word and no second heavy haptic. The page does not scroll or change chapter while sliding.
- [ ] Slide onto punctuation or a gap mid-hold: the card and the mark both hide; slide back onto a word and they return. (Flutter kept the card up here.)
- [ ] Hold still on a word, then release, with Show English off and again with it on: the card and the mark vanish at once, the sheet does not open, and the English does not toggle. No word stays marked.
- [ ] Hold punctuation, a gap, the blank end of a short verse, or a character with no dictionary entry, then release: no card, no haptic, and the release behaves as an ordinary tap there did before (with Show English off, it reveals the English). Dragging from there scrolls the page as normal.
- [ ] After each kind of hold above, scroll the chapter and swipe to the next chapter: both still work.
- [ ] Hold a word in the top lines: the card goes below the finger. Hold near the bottom, the left edge and the right edge: the card stays fully on screen, 12 pt from the sides, clear of the navigation bar, the tab bar and the chapter buttons.
- [ ] With the definition sheet open at its resting height, hold a word in the reader: the card appears, stays above the sheet (shorter if it has to), and the sheet keeps its own word; after release the sheet's word is marked again.
- [ ] Each theme (System light and dark, Sepia, Dark, Black): the card reads as a raised surface with a soft shadow; on Black it is visibly lighter than the page.
- [ ] Largest text size (Settings → Accessibility → Larger Text, maximum): the card stays at most 220 pt tall and long meanings fade out at the bottom rather than overflowing. Note whether the header leaves enough room for meanings.
- [ ] Tone colours on: the word in the card is tone-coloured; off: plain. Pinyin on and off in the reader: the card shows the reading either way.
- [ ] Hold the verse number, or anywhere in the column under it beside the Chinese text: Copy Verse, Share…, Save Verse (or Remove) still appear, with the reference preview. Holding the English line also gives the menu. Holding the Chinese text never does.
- [ ] Tap a word: the sheet opens as before. Tap off a word: the English toggles as before. Tap a word straight after a hold: it opens the sheet (the hold only swallows its own release).
- [ ] Scroll quickly through a chapter and swipe between chapters, starting on Chinese text: both work as before and never show a card.

### Definition sheet: AI section (slice 39, branch `swift-rewrite/39-ai-panel-ui`)
Nobody has seen this section, and no answer has been asked for from it. Use throwaway keys only.
- [ ] AI Powered features off: the picker shows Meaning and Characters only, and Meaning ends with "Explanations, example sentences and translations are available after you add an AI provider in More → AI API."
- [ ] Turn it on: AI joins the picker, the note in Meaning goes. Choosing AI starts on Explain and asks straight away (a spinner, then the answer).
- [ ] Apple on-device with Apple Intelligence on: Explain on 神 gives Meaning, Grammar and Context cards. Note the quality of answers about Mandarin words, and whether any request fails with "AI could not complete this request".
- [ ] OpenAI, then DeepSeek, each with a throwaway key and a model: Explain answers. A wrong key shows "Check your API key and access in More → AI API." with Retry and Open AI API.
- [ ] Each tool's layout: Explain (Meaning, Grammar, Context), Examples (up to three Chinese sentences in the reader font with English beneath, lines between), Sentence (phrases in bold-weight Chinese with meaning and a grey note), Translate (Word, Verse, Note). Bold words in answers show bold, with no asterisks. Long answers scroll at the resting height and at large text sizes.
- [ ] Stepping while loading: start Explain, then press next or tap another word before it answers. The old word's answer never appears; the new word's does. Same when changing tool mid-answer, switching to Meaning and back, and closing the sheet.
- [ ] One request per word and tool: open AI on a word with a missing or wrong key, or in airplane mode. Exactly one error shows and stays; the section does not flicker between the spinner and the error or keep retrying by itself. With a good answer it stays on the answer.
- [ ] Choose Sentence, step to the next word: Sentence stays chosen. Go to Meaning and back to AI: back on Explain, as in Flutter.
- [ ] Airplane mode with a cloud provider: "Could not connect to AI. Check your connection, then tap Retry." Turn airplane mode off, tap Retry: it answers.
- [ ] Settings hints: no key saved shows "Add your OpenAI API key in More → AI API." with Open AI API and no request. Open AI API closes the sheet and opens More → AI API; back returns to More.
- [ ] With Apple on-device chosen and Apple Intelligence off: the hint reads "Enable Apple Intelligence in your device settings." Turn it on in Settings, come back, tap Retry: the request runs.
- [ ] Launch while locked: with a cloud key saved, lock the phone, launch the app from a notification or Shortcuts if possible, unlock, open AI on a word. It should answer, not say "Could not read your saved API key" (the keys are read again when the app becomes active).
- [ ] Themes (System, Sepia, Dark, Black) on the AI section, its buttons and the tool picker.

### Apple on-device AI (slice 37, branch `37-apple-ai`)
Reachable from the AI section (slice 39) once it is installed.
- [ ] With Apple Intelligence on: Explain on a Chinese word gives an English explanation with Meaning, Grammar and Context lines, with no network (try airplane mode).
- [ ] Mandarin support on the owner's phone: if every request fails while Apple Intelligence is on, the model may not support zh-Hans there. Note the phone's language and region settings.
- [ ] The availability row reads each of the plugin's texts where it can be produced: "Available · Runs on this device"; "Enable Apple Intelligence in your device settings." with it turned off; "Apple AI is still preparing. Try again after the model downloads." right after turning it on. "This device does not support Apple on-device AI." needs an older iPhone.
- [ ] Cancelling while it generates: step to the next word, close the sheet, or start another tool mid-answer. The old answer never appears under the new word, and the new request answers.
- [ ] Send the app to the background mid-answer and come back: the request shows the failure message with Retry, and Retry works.
- [ ] Heat and battery over five to ten requests in a row: note whether the phone gets warm and how long each answer takes. Instruments' AppleAI "Generation" signpost marks each one.

### More → AI API (slice 38, branch `38-ai-settings-ui`)
- [ ] The AI API row sits first under Learning tools, above Audio, with the chosen provider beneath it.
- [ ] Turn AI Powered features on and off; quit and reopen: the switch is kept.
- [ ] Choose each provider and, for OpenAI and DeepSeek, a model from the menu and one through "Enter another model ID"; quit and reopen: the choices are kept. An empty model ID is not saved.
- [ ] Save a throwaway key (not a real one): the field empties and "Key saved" shows. Quit and reopen: still "Key saved". Remove key, confirm: "Not set". OpenAI and DeepSeek keep separate keys.
- [ ] "Use the key from the old app" shows only if the Flutter app had a key for that provider and this app has none. Using it shows "Key saved", and the Flutter app still has its key afterwards.
- [ ] Nothing on the screen ever shows a key, including after leaving the screen and coming back with text half typed.
- [ ] Apple on-device shows its note and the availability row: "Available · Runs on this device", or with Apple Intelligence turned off "Enable Apple Intelligence in your device settings." Turn it on in Settings, come back and tap the refresh button: the row updates.
- [ ] Themes (System, Sepia, Dark, Black) on the screen and its alerts.

### Word audio (slice 30, branch `33-word-audio-ui`)
- [ ] With a Mandarin voice installed: the speaker button beside the pinyin speaks the word, animates while it plays, and goes still when it ends. Try a one-character word, a long word and 圣经.
- [ ] Tap the button twice quickly: the second tap stops the word. Tap a third time: it plays again from the start.
- [ ] While a word plays: step to the next word, close the sheet, drag it down, and switch tabs. Each stops the sound at once.
- [ ] With another app playing (Music or a podcast): its sound dips while the word plays and comes back to full volume afterwards.
- [ ] With no Mandarin voice installed: the button shows "No Mandarin voice installed" with "Download a Mandarin voice in Settings → Accessibility → Read & Speak → Voices.", and More → Audio says "No Mandarin voice installed" with no Preview.
- [ ] Download a voice in Settings, return to the app without relaunching: More → Audio lists it and the sheet's button plays it.
- [ ] More → Audio: the Audio row sits under Learning tools. Every Mandarin voice is listed, best quality first, labels like "Lilian (Premium) · zh-CN · Female". Tap one: the check moves, and the sheet's button uses it. Quit and reopen: the choice is kept.
- [ ] Preview voice speaks 你好，很高兴认识你。 with the checked voice; the row reads "Stop" while it plays and stops it. Leaving the screen stops it. "Add more voices" shows the Settings path.
- [ ] Themes (System, Sepia, Dark, Black) on More → Audio, and the button's colour on the sheet.
- [ ] The tone glitch on 圣 reported in `TODO.md` (2026-11-11): listen for it with two or three voices and note which one, if any.

### Definition sheet: Characters (slice 29, branch `32-characters-ui`)
- [ ] The Meaning and Characters picker shows above the sheet's content for Chinese words, at the resting height, and the reader stays live behind the sheet.
- [ ] A simple word (神): chips 礻 · radical and 申. A word of several characters (圣灵): each character with its reading and first meaning under it. A partial character (one with a muted ？ chip and "Some components are unknown."). Characters with no usable parts: 面 (every part unknown) shows "Component breakdown unavailable."; 人 shows "Components unavailable in this dataset." and "Dictionary radical: 人".
- [ ] A word with a supplementary-plane character, if one turns up in the CUV: it gets its own breakdown, not two halves.
- [ ] Choose Characters, then step through words with previous and next: Characters stays chosen, and the breakdown and reading lines always belong to the word shown, never the one before. Close and reopen: back to Meaning.
- [ ] Tap a chip: the alert's title is the part, the body starts "Standalone dictionary entry. Its meaning may not explain its role in this character." and then the part's reading and meanings, or "No dictionary entry available for this component." for strokes. Close dismisses it.
- [ ] The first open of Characters after launch: a short spinner at most, then the breakdown. In airplane mode it works the same.
- [ ] Largest text sizes: chips wrap onto new rows and stay tappable; the notes wrap.
- [ ] Rare glyphs: find a chip from the CJK Radicals Supplement (U+2E80 to U+2EFF) or the strokes block (U+31C0 to U+31EF): 光 has ⺌, 上 has ⺊, 争 has ⺈. It should draw as a glyph; if no font has it, it reads "U+XXXX" instead of an empty box. Check with the System, Noto Sans and Noto Serif reader fonts.
- [ ] Supplementary-plane parts draw as glyphs, not "U+XXXXX". The pinned Make Me a Hanzi file has none today (no record's decomposition uses a part above U+FFFF, and 𠂉 is not in it), so this cannot be seen yet. A unit test covers the check with 𠮷 in PingFang SC. Recheck if the data is ever updated.

### Definition sheet: Save verse and External sources (slice 28, branch `31-panel-sections`)
- [ ] External sources: Pleco opens in Pleco when it is installed, and MDBG opens in Safari when it is not.
- [ ] Wiktionary and MDBG open in Safari on the selected word.
- [ ] Save verse in the sheet matches the hold menu: saving in one shows as saved in the other (bookmark under the verse number, "Saved" in the sheet), and a second tap removes it.
- [ ] The sheet scrolls to External sources at the resting height and at the largest text sizes, and the Save verse button stays readable beside the heading.

### English versions (slice 30)
- [ ] Reader settings → English version: switch between King James Version and Berean Standard Bible; the English lines and their tag (KJV, BSB) change without a relaunch.
- [ ] A verse missing in one version: Matthew 17:21 with the BSB reads "BSB verse unavailable." with Show English on, and "Verse unavailable." when tapped with it off. With the KJV every Chinese verse has English.
- [ ] Search finds KJV wording ("only begotten Son") after switching to the KJV, and the result's tag says KJV.
- [ ] Quit and reopen the app: the chosen version is kept.
- [ ] The KJV entry in More → Acknowledgements.

### Group A: Search, saved verses, More (gate 3, `swift-gate-3.md`)
- [ ] Search tab: results, highlighting, recent searches, opening a result, query kept when switching tabs.
- [ ] Holding a verse: Save, Remove, Copy, Share; the bookmark mark; the confirmation; feel next to tap-to-lookup and chapter swiping.
- [ ] More: Saved Verses list (open, swipe to remove, Undo), Reader settings, Data from the old app, Acknowledgements and the font licence, Privacy Policy.
- [ ] Themes on the new screens (System, Sepia, Dark, Black).
- [ ] Tab order is Bible, Search, More, with Search's field under its title (fix in slice 23, PR #35).
- Decided by the owner: back from a search result stays on the book list; the Search tab keeps the previous query and results.

### Migration (gate 2, waived)
- [ ] Not tested on a phone, by the owner's choice: the Flutter import and whether the Swift app can read Keychain API keys the Flutter app saved. Run `swift-gate-2.md` before anyone else's data matters.

### Release blockers (not device checks)
- [ ] Privacy Policy text is the Flutter app's and is wrong for the Swift app.

## Verified by the owner

- Gate 1: reading and navigation, remembered position, English alongside, word lookup and the definition sheet, offline use, pinyin and tone colours, themes, fonts, text sizes, book list on a clean install. Found and fixed: two-digit chapter tiles, and the settings sheet keeping its old theme.
- Gate 1 not checked by the owner: Dynamic Type at the largest accessibility sizes (waived).
