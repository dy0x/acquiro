# Pending device checks

The owner tests when convenient, not at every gate. This file is the running list of what has been built but not yet seen on a phone, newest first. Agents add to it when a slice or gate ships; the owner ticks items off (or says "checked") and agents remove them. A gate checklist in `docs/swift-gate-N.md` has the full steps; this page only says what is still open.

Nothing in the Swift app has been checked by an agent on a screen. Automated checks cover logic only.

## Open

### Transcript settings and translation (slices 56 and 57, branch `swift-rewrite/57-transcript-settings`, not installed)
Host tests cover the queue, readiness, the settings model and the English line's states.

- [ ] Listen toolbar → Transcript Settings opens at half height with the transcript still visible; Done closes it. The same button is on a saved transcript.
- [ ] Chinese and English size, Tone colouring and Pinyin change the transcript behind the sheet at once and are kept after a relaunch.
- [ ] Before setup the row says "Chinese–English download required." with Download Chinese–English. Download shows Apple's prompt; accepting it reads "ready offline" and turns English translation on; passages already on screen translate without restarting the app.
- [ ] Cancelling Apple's prompt reads "Setup cancelled…" with Retry setup, and English translation stays off. Closing the sheet during the prompt leaves no spinner when it is reopened.
- [ ] English translation on before setup: each passage shows the quiet "Download Chinese–English in Transcript settings…" line, not a crash or a blank.
- [ ] While speaking: provisional passages show "Translating…" once, then English that updates in place as the recognizer revises them, without flashing back to "Translating…". Saved transcripts show English too.
- [ ] Airplane mode after setup: Simplified (zh-CN) and Traditional (zh-TW) passages both translate.
- [ ] Fast and Fluent both translate; switching retranslates what is on screen; Fluent with Apple Intelligence off still gives English.
- [ ] Largest Dynamic Type and dark mode: the sheet's rows and the readiness text wrap without clipping.

### Word lookup coordination (not installed)
The lookup rules now run in Core; touch geometry and sheet presentation stay in the app. Host tests cover delayed taps, dismissal, suspension and chapter changes, shared segmentation, and previous/next after cache eviction. A device build still needs these checks:
- [ ] Tap words near punctuation and at line breaks: the same word is selected as before, with its highlight, definition and pinyin.
- [ ] Rapidly tap another word, close the sheet (button and swipe), or change chapter while lookup is loading: an old definition never reopens or replaces the current one.
- [ ] Previous/next crosses verses, skips unknown words, and scrolls the destination clear of the sheet; switching words keeps the chosen section, while reopening starts on Meaning.
- [ ] VoiceOver word lookup, hold-to-peek and opening Reader settings while a definition is visible still behave as before.

The phone has the build from commit `cd171f0` (everything below, installed as Acquiro Dev; the TestFlight app is untouched). The install's launch step failed because the phone was locked; open the app by hand.

### Built from the owner's round 1, to try on the phone
Every fix from round 1 is built and installed. The sections below say what to look at. Owner decisions open: whether KJV readers should also get the three verses CUV and KJV number differently (Mark 9:44, 9:46, Romans 16:24 show mismatched English in the KJV today); Images (group D) yes or no.

### Pastel selection wash (slice 46, branch `swift-rewrite/46-pastel-wash`)
With a pastel accent on Light and Sepia, the selected word and selected chapter are washed with the pastel itself (0.4 on Light, 0.7 on Sepia) instead of a faint deepened shade. Contrast is tested; nothing has been seen on a screen.
- [ ] Light and Sepia, each pastel (rose to lilac): tap a word. The wash looks like the picker chip's pastel, the word, its pinyin and tone colours read clearly on it, and the underline is the darker accent shade.
- [ ] Same page: the selected chapter in the passage picker and the sample in Reader settings use the same pastel wash.
- [ ] Sepia with butter: run a search, open a hit and tap a different word: the selected word and the gold search match look different.
- [ ] Tap a word that is also a search match, on Sepia with a pastel: the selection wash now sits over the gold and mostly covers it (before, the gold showed through). Say if you would rather the search gold stayed visible there.
- [ ] System light with a pastel matches Light. Dark and Black, and any classic or standard accent, look as before.

### KJV fallback for omitted verses (slice 44, branch `swift-rewrite/44-kjv-fallback`)
The BSB leaves out 16 verses the Chinese has. With the BSB chosen, 13 of them now show the KJV text, tagged KJV in italics, instead of "BSB verse unavailable.": Matt 17:21, 18:11, 23:14; Mark 7:16, 11:26, 15:28; Luke 17:36, 23:17; John 5:4; Acts 8:37, 15:34, 24:7, 28:29. The other three, Mark 9:44, Mark 9:46 and Romans 16:24, still read "BSB verse unavailable." on purpose: the Chinese numbers that text differently from the KJV (CUV 9:44 and 9:46 are the second halves of KJV 9:43 and 9:45; CUV Romans 16:24 is the second half of KJV 16:23), so the KJV verse with the same number would be other text. The logic is tested on the real data; nothing here has been seen on a screen. The tag styling and the tapped-open tag are the parts to look at.
- [ ] BSB chosen (More → Reader settings → English version), Show English on: Matthew 17:21 shows the KJV text ("Howbeit this kind goeth not out but by prayer and fasting.") with a small italic KJV tag where other verses say BSB. Nothing says "unavailable". The verse above and below still say BSB.
- [ ] Same with Show English off: tap Matthew 17:21 and the KJV text opens, with a KJV tag beside it (other verses open with no tag). Tap again and it closes.
- [ ] Matthew 18:11, Luke 17:36, John 5:4 and Acts 8:37 do the same, in both modes.
- [ ] Mark 9:44, Mark 9:46 and Romans 16:24 under the BSB still read "BSB verse unavailable." (or "Verse unavailable." when tapped open with Show English off), with no KJV text and no KJV tag.
- [ ] Is the italic KJV tag clear enough that it is a different version, or does it look like a mistake? Say if it needs more.
- [ ] KJV chosen: every verse reads as before, tagged KJV (upright), and tapping a verse shows no tag. Switch BSB to KJV and back: the choice is kept and nothing flashes "unavailable" during the switch.
- [ ] Search with BSB chosen: a query that matches BSB wording lists BSB hits tagged BSB only; a word that appears only in the KJV text of an omitted verse (for Matthew 17:21, "Howbeit") finds nothing for that verse on the BSB. Open a Chinese search result on an omitted verse: the English does not open by itself and nothing in it is highlighted.
- [ ] Hold the verse number or the English line of Matthew 17:21 and Copy Verse, Share… and Save Verse: they contain the Chinese verse only, as for every verse (no English is copied or saved), so there is no version to name.
- [ ] Chapters with no omitted verse scroll as before on BSB (no new delay opening a chapter, and after choosing BSB the first view of the reader is not slower).

### In-app Safari for external sources (slice 43, branch `swift-rewrite/43-in-app-safari`)
Wiktionary and MDBG now open in a Safari sheet over the app instead of leaving it. Nothing here has been seen on a screen; the routing rule is unit tested, the presentation is not. Under Meaning → External sources.
- [ ] Tap Wiktionary: Safari opens as a sheet over the app, on the word's page, with Done at the top. Tap Done: you are back on the same word, with the definition sheet at the height it had and the Meaning tab scrolled where it was. Nothing reloads and the word does not change.
- [ ] Same for MDBG.
- [ ] Open a page, then swipe it down: it dismisses and you are back on the same word and sheet position. (If it will not swipe, say so; Done must work either way.)
- [ ] Pleco installed: tapping Pleco still opens the Pleco app on the word. Switching back to Acquiro leaves the sheet as it was.
- [ ] Pleco not installed: tapping Pleco opens MDBG in the Safari sheet (not in the Safari app).
- [ ] With the definition sheet pulled up to full height, and again at its resting height: Wiktionary opens over it and Done returns to the same height.
- [ ] Each theme (System light, System dark, Sepia, Dark, Black): the Safari sheet's bar is light on System light and Sepia, and dark on Dark and Black, and everything on it is readable. The bar is not tinted in the theme's colour on purpose (iOS 26 deprecates it).
- [ ] The AI section did not restart: with AI on, ask for an Explain, switch to Meaning, open a link and return, switch back to AI. The answer is still there, and with a cloud key the provider's usage page shows no extra request. (Apple on-device: it does not run again.)
- [ ] Open a link, return, step to the next word and back with the arrows: lookups and the audio button behave as before. Start the pronounce button, then open a link: note whether the audio keeps playing or stops (the sheet's audio only stops when it closes or the word changes, so it should keep playing).
- [ ] Works the same after visiting the Characters tab and returning to Meaning, and after a word with no dictionary entry (its links still show). The links live under Meaning only; the Characters tab has none.
- [ ] The Safari sheet shows only the page for the selected word (the word is in the address; nothing else from the app is).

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

### Characters: missing parts (slice 45, branch `swift-rewrite/45-missing-parts`)
From the owner's screenshot of 要有: 有 showed a bare "?" beside the 月 chip and "Some components are unknown." The dictionary has `？` where 𠂇 (U+20087) belongs. 60 Bible characters now carry a hand-checked decomposition (list in `docs/licenses/character-component-overrides.md`); the rest that stay unknown are drawn as a muted chip. Logic is tested; nothing here has been seen on a screen.
- [ ] 要有, tap 有 in the Characters tab: its row shows 𠂇 and 月 · radical as two chips, with no "?" and no note. 𠂇 is drawn as a glyph, never "U+20087" or an empty box.
- [ ] 友 and 右 (and 左, 布, 灰): each shows 𠂇 beside its other part as chips. 每, 族 and 伤 show 𠂉. 门, 力, 万 and 刀 show their strokes as chips.
- [ ] A character that stays unknown (水, 不 or 以): the unknown part is a rounded chip showing ？ in the muted colour, the same size and shape as the other chips, so the row looks even. Under the chips the note reads "Some parts are not in the dictionary's data." (水 also says "Dictionary radical: 水" first).
- [ ] Tap the 𠂇 chip: the alert says "No dictionary entry available for this component." Tap the 月 chip: its normal entry. Tap a ？ chip: an alert titled ？ saying "This part is not in the dictionary's data, so there is nothing more to show."; Close dismisses it and nothing else changes.
- [ ] 面 still says "Component breakdown unavailable." and 人 still says "Components unavailable in this dataset."
- [ ] Largest text size (Settings → Accessibility → Larger Text): chips with 𠂇 and ？ wrap onto more rows and stay the same height as their neighbours; nothing is cut off.
- [ ] Reader settings → Font: with Noto Sans, Noto Serif and System, 有 shows 𠂇 as a glyph in each (the bundled Noto subsets lack it, so this relies on the system CJK font).
- [ ] Say if any chip shows a code point ("U+…") instead of a glyph: every part the table uses is checked against PingFang SC on the Mac, not on the phone.

### Accent colours and picker (slice 42, branch `swift-rewrite/42-accent-palette`)
Reader settings → Accent now has Classic (the old five), Standard and Pastel groups and a live preview. Contrast is checked by tests; nothing here has been seen on a screen.
- [ ] Look at each group on each theme (System light, System dark, Light, Sepia, Dark, Black): every chip is a clear, distinct colour with its name underneath. Pastels look pale on every page, including Sepia and Black.
- [ ] Pick a pastel (say Rose) on Light, then on Sepia: the passage title, the selected chapter in the passage sheet, active controls (toggles, checkmarks, the AI picker) and the selected word's wash and underline use a deeper rose that reads easily. Switch to Dark and Black: the same items use the pale rose itself.
- [ ] Pick a standard colour (Gold, then Red): the selected word's wash is still clearly visible, does not look like a search match, and tone-coloured pinyin and characters stay readable on it.
- [ ] The selected chip shows a ring, a small checkmark badge and a bold name; the old choice loses all three.
- [ ] The preview at the top of the section (约翰福音, a chapter chip, 神爱世人 with 爱 marked) matches the reader behind the sheet when you change accent or theme.
- [ ] At the medium detent the reader stays visible behind the sheet and the sheet scrolls to the pastel group.
- [ ] Largest text size (Settings → Accessibility → Larger Text): the chips wrap onto more rows without sideways scrolling, names stay legible, and the preview stacks onto two lines.
- [ ] Quit and reopen the app: the chosen accent is kept.

### AI default and Examples retry (slice 41, branch `swift-rewrite/41-ai-defaults-retry`)
From the owner's first test of the AI section with Apple on-device AI. Nothing here has been seen on a screen. No API key is needed.
- [ ] Fresh install (delete the Acquiro Dev app first, then install the build): open a Chinese word, and AI is in the picker without visiting More → AI API. Explain answers with Apple Intelligence on. More → AI API shows AI Powered features on with Apple on-device chosen.
- [ ] Turn AI Powered features off in More → AI API, quit and reopen the app: it stays off, and the picker shows Meaning and Characters only. Turn it on again: it stays on after a relaunch.
- [ ] With Apple Intelligence turned off in Settings (and the app on a fresh install): AI is in the picker and shows "Enable Apple Intelligence in your device settings." with Retry. Turning it on and tapping Retry runs the request.
- [ ] Choose OpenAI or DeepSeek on the default switch: the switch stays on, the section says to add your key, and nothing is sent.
- [ ] Examples works the first time over several words (神, 天, 地, 光, 爱, 圣灵): note any word where "Could not generate example sentences." shows even after the automatic second try, and how long each takes.
- [ ] A failed Examples shows "Could not generate example sentences." with a Retry button and no advice to switch tabs. Retry asks again and, when it works, shows the sentences. (Hard to cause on purpose: try many words in a row until one fails.)
- [ ] Examples with a cloud provider and a throwaway key: a failure to parse shows Retry and does not ask again by itself (the provider's usage page shows one request per tap).

### Look up words in Listen transcripts (slice 53, branch `swift-rewrite/53-transcript-lookup`)
Nothing here has been seen on a screen. Needs the Listen tab working with real speech.
- [ ] While listening, tap a Chinese word in the transcript: the definition sheet opens for that word, with "TRANSCRIPT · m:ss" above the passage and no Save verse button and no previous or next word arrows.
- [ ] Hold a transcript word: the small dictionary popup shows and follows the finger across words, as in the reader. Lifting the finger does not open the sheet.
- [ ] Tap a word in text that is still being revised (grey): it looks up, and the transcript keeps updating without losing the sheet.
- [ ] Opening the sheet stops the transcript following new speech; "Return to live" closes the sheet and jumps to the newest text.
- [ ] A word tapped low on the screen scrolls up so the sheet does not cover it.
- [ ] AI section on a transcript word (Explain, Sentence): the answer talks about spoken Mandarin and uses only the tapped passage, not the whole session.
- [ ] A stopped session (still on screen after Stop and save): tapping and holding words still work.
- [ ] Back in the Bible tab, word lookup, Save verse and the arrows work as before, and the transcript's sheet never appears there (or the reader's on Listen).
- [ ] Dark mode and a reader theme: the word mark, pinyin and tone colours are readable on the Listen screen.

### Saved transcripts (slice 55, branch `swift-rewrite/55-saved-transcripts`)
Nothing here has been seen on a screen.
- [ ] Listen → the list button at the top right opens Saved Transcripts. With nothing saved it says "Your transcripts will appear here after listening."
- [ ] After two sessions, the newest is at the top. Each row shows the title, date and time, length (for example "12 min") and passage count.
- [ ] A session cut short (a phone call, or force quit while listening, then reopen the app) is listed with an orange "Interrupted" label and keeps the text captured before it stopped.
- [ ] While recording, the session being recorded is not in the list. After Stop and save, going back to the list shows it.
- [ ] Tap a row: the transcript opens with timestamps, and tapping or holding a word looks it up as on the live screen. Going back closes any open definition.
- [ ] Copy (top right): the icon turns into a checkmark briefly, with a light tap, and pasting in Notes gives the text, one passage per line, without timestamps.
- [ ] Delete in the opened transcript: "Delete transcript?" asks first; Cancel keeps it, Delete removes it and goes back to the list.
- [ ] Swipe left on a row, tap Delete: the same question; after Delete the row is gone and stays gone after relaunching the app.
- [ ] Pull down on the list to refresh it.
- [ ] Dark mode and the largest text size: rows wrap rather than cut off, and the Interrupted label is readable.

### Still to try
- [ ] Examples tool on several words with Apple on-device: it should answer the first time (it failed once, then worked). Slice 41 changes this.
- [ ] The Characters tab: the owner found a problem with a character while stepping through words (the 有 in 要有: slice 45 fixes it). Say if any other character looks wrong.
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
