# Pending device checks

The owner tests when convenient, not at every gate. This file is the running list of what has been built but not yet seen on a phone, newest first. Agents add to it when a slice or gate ships; the owner ticks items off (or says "checked") and agents remove them. A gate checklist in `docs/swift-gate-N.md` has the full steps; this page only says what is still open.

Nothing in the Swift app has been checked by an agent on a screen. Automated checks cover logic only.

## Open

### Show Deuterocanon (issue 181, branch `feature/deuterocanon-toggle`)
The preference, search and the book lists are tested on the Mac. The settings screen and lists have not been seen on a phone.
- [ ] Reader settings has a Bible section with Show Deuterocanon, on, described "Books between the Old and New Testaments read in Anglican and Catholic churches." It matches the other sections in every theme.
- [ ] Turn it off. The book list goes from Malachi straight to the New Testament, with no Deuterocanon heading. The passage picker has no Deuterocanon group, and typing "Tobit" or "Ecclesiasticus" finds no books.
- [ ] With it off, search "这书是多比的自述" finds nothing, and "Tobit 1" and "Sir 3:4" offer no Go to. "John 3:16" still does. A search already showing results updates when you come back to it.
- [ ] With it off, a saved verse in Tobit opens from Saved verses, a study tab in Sirach opens, and a place left in Judith opens at launch. Quit and relaunch: the toggle is still off.
- [ ] With it off, swipe forward from Malachi 4 and tap the next-chapter button there: both go to Matthew. Open a study tab in Sirach, page through a few chapters, then swipe back past Sirach 1: the page before is Malachi 4, not Wisdom. Swiping from the end of Sirach into Matthew doesn't jump or flicker.
- [ ] Turn it back on: the book list, picker and search show the Deuterocanon again.

### Finding the Deuterocanon (issue 180, branch `feature/deuterocanon-search`)
Search, Go to references and the picker's filter are tested on the Mac. Nothing has been seen on a phone.
- [ ] Search "这书是多比的自述": Tobit 1:1 is found. Search "Sir 3:4", "Ecclesiasticus 3", "便西拉智训 3:4" and "马加比传上 2": each offers Go to, titled 便西拉智训 3:4, 便西拉智训 3, 便西拉智训 3:4 and 玛喀比传上卷 2, and opens there. "John 3:16" still goes to 约翰福音 3:16.
- [ ] BSB chosen: search "words of Tobit". Tobit 1:1 is found, its English tagged KJV. Open it: the English opens by itself, with "words of Tobit" highlighted. "Howbeit" still finds nothing for Matthew 17:21.
- [ ] Passage picker: typing "Ecclesiasticus" or "德训" lists Sirach; "马加比" lists both books of Maccabees; "1 Mac" lists 1 Maccabees. Typing a full reference such as "Sir 3" lists no books, as "John 3" does.

### KJV Apocrypha under the Deuterocanon (issues 178 and 179, branch `feature/deuterocanon-kjv`)
The pairing, the verse maps, the BSB fallback, English search and Copy with English are tested on the Mac. Nothing has been seen on a phone. [The versification audit](data-sources/deuterocanon-versification.md) has the maps.
- [ ] KJV chosen, Show English on: Tobit 1 shows English under every verse, starting "The book of the words of Tobit", tagged KJV. Show English off: tap Tobit 1:1 and the same English opens, with no tag.
- [ ] BSB chosen: Tobit 1 shows the same KJV text, with the italic KJV tag, in both modes (tapped open too). Nothing says "BSB verse unavailable."
- [ ] Judith 15:14 shows "16:1 Then Judith began to sing this thanksgiving…", and Judith 16:1 shows "16:2 And Judith said…": the KJV numbers are in the English line. Check under the KJV and under the BSB (tagged KJV), with Show English on and when tapped open.
- [ ] 1 Esdras 1:3 shows two verses, "1:3 … 1:4 …". 1 Esdras 1:11 and 1:60 read "KJV verse unavailable." (or "BSB verse unavailable.", and "Verse unavailable." when tapped open). 2 Esdras 7:50 is the same.
- [ ] Rest of Esther 1:1 shows "11:2 In the second year of the reign of Artexerxes the great…"; Rest of Esther 6:1 shows "10:4 Then Mardocheus said…". Sirach 42:1 shows "41:23 … 41:24 … 42:1 …".
- [ ] Search with the KJV chosen for "words of Tobit" finds Tobit 1:1, and "Josias held the feast" finds 1 Esdras 1:1. "Judith began to sing" (Judith 16:1 in the KJV, shown under Chinese 15:14) finds nothing.
- [ ] KJV chosen: hold Tobit 1:1, and Copy verse with English adds the KJV line and "Tobit 1:1 (KJV)". On Judith 15:14 it adds "16:1 Then Judith began…". On 1 Esdras 1:60 it is not offered. (Under the BSB it is not offered in the Deuterocanon, as for any verse the BSB lacks.)
- [ ] More > Acknowledgements lists "King James Version Apocrypha".

### Deuterocanon in Chinese (issues 186 and 177, branch `feature/deuterocanon-glossary`)
The books, the text, navigation, saving and sharing are tested on the Mac. Nothing has been seen on a phone.
- [ ] The book list shows a Deuterocanon section between the Old and New Testaments, with 以斯拉续编上卷 (1 Esdras) first and 玛喀比传下卷 (2 Maccabees) last. The passage picker has the same group, and typing "Tobit", "多比" or "duobi" finds Tobit.
- [ ] Open Tobit 1: simplified Chinese with verse numbers. (Its English is now the KJV; see issue 178 above.) Sirach 24 goes from verse 5 to verse 9.
- [ ] From Malachi 4, the next chapter is the title page of 1 Esdras and then 1 Esdras 1. From 2 Maccabees 15, the next is the title page of Matthew. Going back works too.
- [ ] Save a verse in Tobit, pin a study tab in Sirach, and share a verse from Judith. Quit and relaunch: the saved verse and the tab are still there and open.
- [ ] The rare characters draw, with no empty boxes: 𫠐 in 1 Maccabees 4:23, 𪿫 in 6:51 and 𠡠 in 13:20.
- [ ] More > Acknowledgements lists "次经全书 (1933)".

### Live Activity (issue #150)
The activity's value is tested on the Mac, and the app and extension compile. Nothing of it has been seen on a phone. Use the Dev build.
- [ ] Start listening, then lock the phone. The Lock Screen shows a pulsing red microphone, "Listening", a running timer, Pause and Stop. Once a sentence finishes, its last clause appears; text still being recognised does not.
- [ ] Tap Pause on the Lock Screen. It says "Paused · microphone off", the timer stops and the button says Resume. Tap Resume: the timer carries on from where it stopped, not from the wall clock.
- [ ] Tap Stop on the Lock Screen. It says "Transcript saved" and leaves within about a minute. Open Acquiro: the transcript is in Saved Transcripts, the same as stopping from the bar.
- [ ] Unlocked, in another app: the Dynamic Island shows the microphone and the timer. Long-press it: the expanded view shows the status, the line and both buttons, and they work.
- [ ] Tap the activity (Lock Screen and Dynamic Island): Acquiro opens on Listen.
- [ ] During a recording, take a phone call. The activity ends, saying "Transcript saved" or "Recording stopped", and does not come back.
- [ ] Start listening, then swipe Acquiro away in the app switcher. The activity goes within a few seconds. If it stays, open Acquiro: it goes then.
- [ ] Turn off Live Activities for Acquiro Dev in Settings and record: recording works and nothing shows.
- [ ] The TestFlight Acquiro app is unchanged and shows no activity.

### Transcript word arrows (issue #151, branch `t3/transcript-word-stepping`)
Stepping, the live refresh and the ends are tested on the Mac. The arrows, the scrolling and following have not been seen on a phone.
- [ ] In a live recording, tap a word: the sheet shows the previous and next arrows. Step forward across several lines: punctuation and unknown words are skipped, each new line scrolls into view with the word marked, and the transcript does not jump back to live.
- [ ] Step to the newest word: Next greys out. Keep talking: Next comes back once new words appear. Return to live still closes the sheet and follows again.
- [ ] Tap a word on the provisional (grey) line and keep talking until it changes: the mark drops and both arrows grey out until you tap again.
- [ ] Open a saved transcript: the arrows step through it the same way, Previous grey on the first word and Next on the last.
- [ ] Tap Next quickly several times: it moves one word per step that finishes, never skipping ahead or back.
- [ ] In the Bible reader, the arrows still step through the chapter as before.

### Characters tab rows (issue #149, branch `feature/characters-tab`)
Each character is drawn large, then a Radical row and a Components list, each with the part's pinyin and meaning beside it from the bundled Make Me a Hanzi file. Chips and their alerts are gone. The data is tested; nothing here has been seen on a screen.
- [ ] 想: a large 想, then RADICAL with 心 "xīn / heart; mind; soul", then COMPONENTS with 相 "xiāng / mutual, reciprocal; equal; each other" and 心 again. Compare it with the Pleco screenshot from the grilling.
- [ ] 光: RADICAL 儿 "ér / son, child"; COMPONENTS ⺌ in the muted colour with "No reading or meaning in the dictionary's data." and 兀 "wù / weak; lame".
- [ ] 水: the ？ part reads "Not in the dictionary's data." in the muted colour, and the note "Some parts are not in the dictionary's data." sits under the list.
- [ ] A two-character word (神光 or 圣灵): each character in turn, with its reading and first meaning under the large glyph, divided by a rule.
- [ ] Long meanings wrap under the reading and stay clear of the part column (之 or 站 has one of the longest). At the largest text size the glyph column grows and nothing is cut off.
- [ ] Light and dark (and Sepia, Black): reading and meaning use the text colour, missing data the muted colour, and the RADICAL and COMPONENTS labels match the ANOTHER READING headings under Meaning.
- [ ] Airplane mode: the rows still fill in. While the file loads the spinner shows; Retry still appears if it fails (hard to cause).

### Recognition setting (issue #144, branch `feature/recognition-quality`)
The setting, its storage and the mode reaching the engine are tested on the Mac. The menu, the lock while recording and recognition itself have not been seen on a phone.
- [ ] Listen → Transcript Settings: Speech → Recognition shows Faster. Choose More accurate, close the sheet, force-quit and reopen: it still says More accurate.
- [ ] Start a recording and open Transcript Settings: Recognition is greyed out and the footer says it applies to the next recording. Pause: still greyed out. Stop: once the transcript is saved, it can be changed again.
- [ ] Play the same Mandarin speech (a sermon or lecture clip of a minute or two) once with Faster and once with More accurate. For each, note misheard words against the source, and roughly how long text takes to appear after a phrase is spoken. Say which you would keep, or whether the setting should stay.
- [ ] With More accurate, turn on Airplane Mode and record: transcription still works.

### One owner for the reader's place (slice 67, branch `swift-rewrite/67-reader-place`, issue #105)
Nothing should look different. The rules are tested on the Mac; scrolling, the crossfade and the menus have not been seen on a screen.
- [ ] Before installing, note the chapter and verse Reading and each tab are on, and which is active. Install over the previous build: the same context opens, and every place is kept.
- [ ] Scroll partway into a verse in Reading, switch to a tab, scroll there, switch back and forth: each returns to the same line with one crossfade, and the strip does not flicker while scrolling. Tapping the active chip does nothing.
- [ ] Switch between contexts at opposite ends of the Bible, several times: each opens on its own chapter and stays there after a relaunch (the pager must not write a page it passes).
- [ ] Close the active tab, then Undo: Reading shows, then the tab comes back where it was. Close an inactive tab, read on, Undo: the page stays put.
- [ ] With eight tabs, replace an inactive one, switch to it, then Undo within five seconds: the reader moves to the tab's old place.
- [ ] Switch Verse to Paragraph and back partway down a long chapter: the same verse is at the top each time, and scrolling afterwards is remembered (switch context and return).
- [ ] With a tab active, open a search result, then a saved verse: each opens in Reading, the tab keeps its place. The search highlight stays on a swipe and ends on choosing a passage or a context.
- [ ] Scroll down a chapter, swipe to the next, swipe back: it is still scrolled, and after a force-quit it reopens there.
- [ ] Force-quit after scrolling in Reading, and again in a tab: each reopens at that place with the book list one step back.
- [ ] Hold Reading when its chapter is the active tab's, and hold a verse number there: Go to Pinned Tab is greyed out in both menus.

### Study tab fixes (slice 66, branch `swift-rewrite/66-study-tab-fixes`, issue #105)
Reordering and refusing to replace the active tab are tested on the Mac; the drag and the menus have not been seen on a screen.
- [ ] With five or more tabs, drag one two or more slots right, then back left: it lands on the tab it is dropped on and the tabs between shift along. Dragging by one slot still works, and the tab you were reading stays active. Reopen the app: the order is kept.
- [ ] With eight tabs and one of them active, hold Reading (on a chapter that is not pinned) → Replace Tab: the active tab is greyed out. Choose another: it is replaced, "Replaced …" shows, and Undo puts it back.
- [ ] The same from a verse number → Pin as Tab: the active tab is greyed out. With Reading active, all eight can be chosen in both menus.
- [ ] At an accessibility text size, the tab menu's Replace Tab greys out the active tab, and Move Left and Move Right still move it one slot.

### Images in word lookup (issue #79, branch `swift-rewrite/61-word-images`)
More → AI API with AI Powered features on, then the Images section in the definition sheet. Planning, search, fallback and parsing are tested on the Mac, and the providers were tried live from the Mac ([swift-images.md](swift-images.md)). Owner iPhone feedback (2026-11-21): pictures load, opening and zoom work, and appearance looks good in the shown dark theme. The 羊 screenshot shows relevant sheep pictures using the dictionary fallback; 神 shows "No picture search for this meaning". A live Mac reproduction captured Markdown-fenced JSON rejected by strict planning; guided generation now passes the same host probe and an idle-phone integration check: three fresh 神 plans and one 羊 plan, with no dictionary fallback. These checked response formatting, not meaning: the owner subsequently saw wrong craft/jewellery results for 神 from "hand-making". The primary dictionary `God` sense now anchors to `Christian God`; the same public lookup returned Christian devotional imagery in a live Mac inspection. The updated device check reads the bundled dictionary and requires the exact query; the checks below remain. Source opening, offline recovery, forced provider fallback and other themes remain unconfirmed.
- [ ] Relevance pass of 2026-11-22 evening (host proof only, the phone was locked): open Images for 失, 丧生, 接待 and 十字架 in Matthew 10:38–40, 爱, 恩典 and 赦免, and a name such as 大卫 or 彼得. Expected: 失 says "No useful picture"; 丧生 shows a person dying, not charts or dice; names show biblical paintings, not lettering; no picture of wedding favours, rainbow flags or phones. The device integration check `testRealPlannerKeepsMatthewTenSelectionsOnTheirMeaning` now also rejects "life lost" and records the yes-or-no answers; it has not been run on the phone since this change.
- [ ] Force Bing search to fail (a debug transport or blocked Bing host), then open a concrete word: Wikipedia or Wikimedia Commons pictures appear, and View source opens the matching source page with its licence.
- [ ] Open a result whose full original fails while its thumbnail succeeds: the viewer keeps the thumbnail, says the original could not load, offers Retry and still opens View source.
- [ ] Tap 羊, 羔羊, 牧人, 无花果, 橄榄, 饼, 灯, 十字架, 圣殿, 旷野, 方舟, 葡萄园, 鸽子, 荆棘, 神, 义 and a name such as 罗得 or 耶路撒冷, and open Images for each. Note the "Pictures for …" line and whether the pictures fit the verse; say which words gave poor pictures.
- [ ] Thumbnails appear within a few seconds, the site name sits under each, and the grid scrolls smoothly with the sheet at both heights.
- [ ] Tap a picture: it opens large; pinch and double-tap zoom and pan; Done and a swipe down close it. View source opens the page in a Safari sheet; Done returns to the picture.
- [ ] Turn on Airplane Mode and open Images on a new word: the offline message with Retry. Turn it off and press Retry: pictures load.
- [ ] With Apple Intelligence off (or on a phone without it), tap 羊 (plain meaning: pictures "from the dictionary meaning") and 罗得 (qualified: the "No picture search" message with the reason).
- [ ] Step with previous and next while Images is open: each word gets its own pictures and an old word's never shows. Switch to AI and back: no long wait the second time.
- [ ] Light, Sepia, Dark and Black pages and a large text size: the caption, site names, messages and buttons read clearly.

### Paragraph layout (slice 59, branch `swift-rewrite/59-paragraph-reading`, issue #75)
Reader settings → Layout picks Verse or Paragraph. Block cutting and offsets are tested over every CUV chapter; nothing has been seen on a screen.
- [ ] Switch to Paragraph: Genesis 1 reads as running text in a few blocks, with small raised verse numbers that do not end a line apart from their verse. Say if the block breaks feel wrong.
- [ ] Close and reopen the app: Paragraph is still chosen and the same chapter opens. Switch back to Verse: Show English is as you left it.
- [ ] In Paragraph, tap words in several verses, including the first and last words of a verse and words next to a number: the right word is marked, the sheet shows that verse as its context, Save verse saves that verse, and previous/next crosses verses.
- [ ] Hold a word and slide across a verse number into the next verse and into the next block: the card follows.
- [ ] Pinyin and Tone colouring on: readings sit over the right characters in every verse of a block, not shifted.
- [ ] Save a verse in the sheet: its number turns the accent colour.
- [ ] Search for a Chinese word and open a result: Paragraph scrolls to it with the match highlighted. Search for an English word: that chapter opens in the verse layout with the English match.
- [ ] Psalm 119 and a large text size (Chinese at the top size, Pinyin on): scrolling is smooth and no block is blank.

### Listen (group E, slices 51–57)
All Listen checks (transcription, recording while reading, transcript lookup, saved transcripts, translation, interruptions, long recordings) are in one list: [swift-gate-5.md](swift-gate-5.md).

### Word lookup coordination (installed with gate 5)
The lookup rules now run in Core; touch geometry and sheet presentation stay in the app. Host tests cover delayed taps, dismissal, suspension and chapter changes, shared segmentation, and previous/next after cache eviction. A device build still needs these checks:
- [ ] Tap words near punctuation and at line breaks: the same word is selected as before, with its highlight, definition and pinyin.
- [ ] Rapidly tap another word, close the sheet (button and swipe), or change chapter while lookup is loading: an old definition never reopens or replaces the current one.
- [ ] Previous/next crosses verses, skips unknown words, and scrolls the destination clear of the sheet; switching words keeps the chosen section, while reopening starts on Meaning.
- [ ] VoiceOver word lookup, hold-to-peek and opening Reader settings while a definition is visible still behave as before.

The phone has the gate 5 build from commit `4e6088c` (everything below, installed as Acquiro Dev; the TestFlight app is untouched).

### Built from the owner's round 1, to try on the phone
Every fix from round 1 is built and installed. The sections below say what to look at. Owner decisions open: whether KJV readers should also get the three verses CUV and KJV number differently (Mark 9:44, 9:46, Romans 16:24 show mismatched English in the KJV today). Images was decided by issue #79 (Bing first, then Wikipedia and Wikimedia).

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
- [ ] Hold a word on the second or third line of a chapter (e.g. 混沌 in Genesis 1:2): the card goes above the finger, shorter if it has to, with the word and the frequency pills clear of the right thumb (slice 60). Only a word on the first line or two, with under about 96 pt above it, puts the card below the finger. Hold near the bottom, the left edge and the right edge: the card stays fully on screen, 12 pt from the sides, clear of the navigation bar, the tab bar and the chapter buttons.
- [ ] With the definition sheet open at its resting height, hold a word in the reader: the card appears, stays above the sheet (shorter if it has to), and the sheet keeps its own word; after release the sheet's word is marked again.
- [ ] Each theme (System light and dark, Sepia, Dark, Black): the card reads as a raised surface with a soft shadow; on Black it is visibly lighter than the page.
- [ ] Largest text size (Settings → Accessibility → Larger Text, maximum): the card stays at most 220 pt tall and long meanings fade out at the bottom rather than overflowing. Note whether the header leaves enough room for meanings.
- [ ] Tone colours on: the word in the card is tone-coloured; off: plain. Pinyin on and off in the reader: the card shows the reading either way.
- [ ] Hold the verse number, or anywhere in the column under it beside the Chinese text: Copy Verse, Share…, Save Verse (or Remove) still appear, with the reference preview. Holding the English line also gives the menu. Holding the Chinese text never does.
- [ ] Tap a word: the sheet opens as before. Tap off a word: the English toggles as before. Tap a word straight after a hold: it opens the sheet (the hold only swallows its own release).
- [ ] Scroll quickly through a chapter and swipe between chapters, starting on Chinese text: both work as before and never show a card.

### Characters: missing parts (slice 45, branch `swift-rewrite/45-missing-parts`)
From the owner's screenshot of 要有: 有 showed a bare "?" beside the 月 chip and "Some components are unknown." The dictionary has `？` where 𠂇 (U+20087) belongs. 60 Bible characters now carry a hand-checked decomposition (list in `docs/data-sources/character-component-overrides.md`); the rest that stay unknown are drawn as a muted chip. Logic is tested; nothing here has been seen on a screen.
- [ ] 要有, tap 有 in the Characters tab: its components are 𠂇 (muted, "No reading or meaning in the dictionary's data.") and 月, with no "?" and no note. 𠂇 is drawn as a glyph, never "U+20087" or an empty box. (Issue #149 replaced the chips with rows.)
- [ ] 友 and 右 (and 左, 布, 灰): each lists 𠂇 beside its other part. 每, 族 and 伤 show 𠂉. 门, 力, 万 and 刀 list their strokes.
- [ ] A character that stays unknown (水, 不 or 以): the ？ row is muted, and the note under the list reads "Some parts are not in the dictionary's data."
- [ ] 面 still says "Component breakdown unavailable." and 人 still says "Components unavailable in this dataset.", each under its Radical row.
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

### Still to try
- [ ] Examples tool on several words with Apple on-device: it should answer the first time (it failed once, then worked). Slice 41 changes this.
- [ ] The Characters tab: the owner found a problem with a character while stepping through words (the 有 in 要有: slice 45 fixes it). Say if any other character looks wrong.
- [ ] One request per word and tool: with Apple on-device there is no error to provoke, so this only matters with a cloud key. Skip it unless you add a key.
- [ ] Cancelling while it generates: close the sheet or step to the next word mid-answer; the old answer never shows under the new word.
- [ ] Download a Mandarin voice in Settings, return to the app without relaunching: More → Audio lists it and the sheet's button plays it.
- [ ] The tone glitch on 圣 reported in `TODO.md` (on `archive/flutter-build`) (2026-11-11): listen with two or three voices and note which one, if any.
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
