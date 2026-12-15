# Pending device checks

The owner tests when convenient, not at every gate. This file is the running list of what has been built but not yet seen on a phone, newest first. Agents add to it when a slice or gate ships; the owner ticks items off (or says "checked") and agents remove them. A gate checklist in `docs/swift-gate-N.md` has the full steps; this page only says what is still open.

Nothing in the Swift app has been checked by an agent on a screen. Automated checks cover logic only.

## Open

### iPad overview (spec #124, issues #129 and #130, branch `feature/ipad`)
Install the Dev build (`com.dyox.acquiro.dev`) on the iPad; the TestFlight app is untouched. Work through the four iPad sections below in each mode, then the lines here. Nothing on this list has been run.

**Automated results** (from `swift/verify` on `feature/ipad`): the `ReaderLayout` rule (compact and regular width from the size class and the whole window with the open panel counted back, the 700-point threshold, the size class alone before the first measurement, column caps, side-by-side verses capped at 24 ems a column and stacking when two columns no longer fit, panel or sheet) and the sheet-to-panel handover in `WordLookupSession` pass as host tests on the Mac, along with the existing place-reporting, scroll and peek-card tests. The unsigned iOS build compiles. These cover logic only; nothing has been seen on an iPad.

**Device results:** record them here as the owner runs them.
- [ ] Portrait, full screen: shell, reader, definition panel and the other screens as in the sections below.
- [ ] Landscape, full screen: the same.
- [ ] Split View at a third, half and two thirds: compact width looks like the iPhone; regular width uses the iPad layout; dragging the divider switches without losing the place or an open word.
- [ ] Slide Over: the app works at compact width, as on the iPhone.
- [ ] Rotation with a passage scrolled down and a word open: the place and the word are kept.
- [ ] Launch full screen, portrait and landscape: the reader opens straight in the iPad layout, with no flash of the iPhone layout first, and returns to its place. Tap a word: it opens in the panel. Repeat launching in Split View at a third: the iPhone layout, with no flash of the iPad one.
- [ ] Share anchors (#129): in the reader, long-press a verse and choose Share…, then Share with English… (with an English Bible loaded): the share sheet opens as a popover pointing at the verse, never off screen and without crashing. Repeat in Split View at compact width, where it is a sheet. These are SwiftUI `ShareLink`s, which anchor themselves; nothing was changed for them.
- [ ] Anki export anchor (#129): More → Saved Words → Select, pick words, Export for Anki in the bottom bar; then open one saved word and use its Export for Anki button: each share sheet opens as a popover from its button, and saving the CSV to Files works.
- [ ] Copy Verse and Copy with English from the verse menu still copy on iPad (no sheet involved).

### iPad definition panel (issue #127, branch `feature/ipad`)
At regular width the definition is a stock `.inspector` column, 360 points wide, beside the reader and the Listen transcript; at compact width it is the bottom sheet as before. `ReaderLayout.definition` and the sheet-to-panel handover are tested on the Mac. Nothing has been seen on an iPad or an iPhone. Use the Dev build.
- [ ] iPhone, reader and Listen: tap a word. The bottom sheet, its resting and large heights, scrolling a low word clear of it, and the hold card above it look and behave exactly as before.
- [ ] iPad full screen, portrait and landscape: tap a word. The definition opens in a panel on the right (the default) in the page colour; the passage stays visible and narrows beside it, and words can still be tapped and held in it.
- [ ] In the panel: Previous and Next word step through the chapter, the section picker switches Meaning, Characters, Images and AI, an image opens its viewer, Pronounce and Save work, and the panel scrolls a long entry.
- [ ] Close the panel with its close button, and by tapping off a word: the reader returns to full width and keeps its verse.
- [ ] With the panel open, hold a word near the trailing edge of the passage and near the bottom: the hold card stays on the page, never under the panel or off screen.
- [ ] With the panel open, tap a word in the last verse of a chapter: the page does not jump up, and there is no large empty space under the last verse.
- [ ] Rotate the iPad with the panel open, then drag Split View from full screen to a third and back: the same word stays open, moving between the panel and the bottom sheet, and the reader keeps its verse. Note any flicker between the two.
- [ ] iPad portrait with Show English on in the Verse layout (side-by-side verses, #126): on an 11-inch iPad opening the panel narrows the reader to about 474 points, below the 640 that two columns need at the default size, so the verses stack in one column while the panel is open and the panel stays a panel. On a 13-inch iPad the verses stay side by side in two narrower columns. Note whether that reflow is acceptable.
- [ ] Listen at regular width, live and with a saved transcript: tap a transcript word. It opens in the panel beside the transcript, Previous and Next step through it, new lines do not scroll the transcript while it is open, and the recording bar still shows and works.
- [ ] With the panel open, open the passage picker, reader settings or a study tab: the panel closes first and the request still opens.

### iPad column order (issue #173, branch `feature/ipad-column-order`)
Two settings in Reader settings, under **Wide screen**, shown only at regular width (opened from the Bible or from More): **Verses**, English first (default) or Chinese first, and **Dictionary**, Left or Right (default). The footer spells out the order, such as "From left: English, Chinese, dictionary." The right-hand panel is the stock `.inspector`; the left-hand one is its own 360-point column before the page. `ReaderLayout.textColumns` and `columns(dictionary:)`, and both preferences persisting, are host-tested on the Mac. Nothing has been seen on an iPad or an iPhone. Use the Dev build, Verse layout, Show English on.
- [ ] iPhone, and a narrow Split View window: Reader settings has no Wide screen section, and the reader and bottom sheet are exactly as before.
- [ ] iPad full screen, landscape, defaults: English | Chinese | dictionary. Tap a word: the panel opens on the right, next to the Chinese.
- [ ] Each of the four combinations (English or Chinese first, dictionary left or right), in portrait and landscape: the texts are in the chosen order, the dictionary is at the chosen edge and never between the two texts, and the footer matches what is on screen. Change a setting with a word open: the panel moves sides without closing the word.
- [ ] Dictionary on the left, in the reader and in Listen: the panel slides in from the left in the page colour, with a divider; the passage narrows beside it and keeps its verse; Previous and Next, the section picker, Pronounce and Save work; close it with its close button and by tapping off a word, and the reader returns to full width.
- [ ] Dictionary on the left: rotate, and drag Split View from full screen to a third and back, with a word open. The word moves between the left panel and the bottom sheet without closing.
- [ ] Dictionary on the left, with the panel open: hold a word near the left edge of the passage; the hold card stays on the page and never goes under the panel.
- [ ] In every order: scroll partway into a verse and relaunch (returns to the same verse and offset); open a search result in the Chinese and in the English (lands on the verse, match highlighted in that column); open a saved verse; tap and hold Chinese words; tap the English to close an open definition.
- [ ] Quit and relaunch: both choices are kept.

### iPad readable width (issue #131, branch `feature/ipad`)
`ReaderLayout` in SettingsKit is tested on the Mac; the reader caps its text column with it. Nothing has been seen on an iPad or an iPhone. Use the Dev build.
- [ ] iPhone, Verse and Paragraph layouts, Show English on and off: the reader looks exactly as before, with verses full width.
- [ ] iPad full screen, portrait and landscape: in the Verse layout the Chinese is a centred column, about 33 characters a line at the default size, with margins either side. The English under each verse stays in the same column.
- [ ] iPad, Paragraph layout: the paragraphs are the same centred column. A tap in the margin beside the column still closes an open definition.
- [ ] Change the text size from smallest to largest: the column widens with the text and never runs off the page.
- [ ] Split View and Slide Over: at a third or half of the screen the reader is full width, as on the iPhone. Drag the divider wider: the column caps and centres; drag back and it fills again.
- [ ] Rotate and resize with a passage scrolled down: the reader keeps its verse, and relaunching returns to it.
- [ ] Search result and saved verse jumps land on the right verse at regular width.

### iPad side-by-side verses (issue #126, branch `feature/ipad`)
`ReaderLayout` decides when verses go side by side and how wide the pair is; that is tested on the Mac. The row itself has not been seen on an iPad or an iPhone. Use the Dev build, Verse layout, Show English on.
- [ ] iPhone, Show English on and off: the English is under each verse exactly as before.
- [ ] iPad full screen, portrait and landscape: each verse is one row, the English on the left and the Chinese on the right (the default, #173), two equal columns with a gap between them, the pair centred. On a 13-inch iPad in landscape at the default size the pair is about 1080 points wide with clear margins either side, and the English runs to about 65 characters a line, not 100. The 和合本 and English version tags sit at the end of each column, as on the iPhone.
- [ ] Alignment: with pinyin on and off, the English's first line sits level with the first line of Chinese characters (not with the pinyin). Try the smallest and largest text and English sizes. A long English verse makes its row taller and the next verse starts below both columns.
- [ ] Scroll a long chapter quickly up and down: rows never overlap or jump, and each English stays beside its own Chinese.
- [ ] Tap a Chinese word and hold a word: the definition and the hold card work as before. Tap the English: an open definition closes. Long-press the verse number and the English: the verse menu opens.
- [ ] Search for a word that is in the Chinese, then one in the English, and open a result: the reader lands on the right verse with the match highlighted in that language. Open a saved verse: it lands on the right verse.
- [ ] Scroll partway into a verse, relaunch: the reader returns to the same verse and offset.
- [ ] Split View: drag the divider from half to two thirds and back: the reader switches between side by side and stacked without losing its verse. Turn Show English off: a single centred column; switch to Paragraph: Chinese only.

### iPad transcript column and recording island (issue #174, branch `feature/ipad-transcript-column`)
At regular width the recording bar above the tab bar is replaced. On the Bible reader the live transcript shows as a 320-point column beside the reader on the side away from the definition panel: by default transcript, English, Chinese, definition. Its top row has the status, Pause/Resume, Stop and Hide transcript. Hidden, or on any other screen, the controls float as a glass island at the bottom centre, clear of an open panel. On the reader the island also offers Show transcript. The column needs room for the reader beside it and the panel, 988 points at the default text size, so an 11-inch iPad in portrait gets the island only. Compact width keeps the bar above the tab bar. **Automated:** `ReaderLayout.recording` (bar, island or column, the room rule, text size) and transcript words opening in the reader's definition (`WordLookupSession.transcriptBesideReader`) pass as host tests; the unsigned iOS build compiles. **Device:** nothing below has been run. Use the Dev build.
- [ ] iPad Air or 13-inch, landscape: start listening, go to the Bible reader. The transcript is a column beside the reader, following new lines. With Show English on in the Verse layout, the verses stay side by side beside the column.
- [ ] In the column, tap a transcript word: it opens in the definition panel, the column stays, Previous and Next step through the transcript, and the column stops following until the panel closes. With the panel open the verses stack in one column (about 500 points on an iPad Air). Note whether that is too narrow.
- [ ] Hold a transcript word in the column: the peek card shows on screen beside the finger.
- [ ] The column's top row: Pause, Resume and Stop work; Hide transcript hides the column and the island appears at the bottom centre. Show transcript on the island brings the column back.
- [ ] Island on Search, More and the book list: the status, Return to transcript (tap the status) and Stop work. On Listen: Pause/Resume and Stop. It does not cover Return to live on Listen.
- [ ] Island with a definition panel open (reader or Listen): it centres in the space left of the panel, not under it.
- [ ] 11-inch iPad in portrait, and a two-thirds Split View window: no column, the island instead, with no Show transcript button.
- [ ] Reader settings, Dictionary side left: the column moves to the right of the reader and the panel opens on the left; its Show and Hide buttons show the matching sidebar icon.
- [ ] Narrow Split View (compact width) and the iPhone: the bar above the tab bar exactly as before, with no island and no column.

### iPad adaptive shell (issue #125, branch `feature/ipad`)
The tab view uses `.tabViewStyle(.tabBarOnly)` (no sidebar, by owner request) and the app supports every iPad orientation without asking for full screen. Nothing is host-testable; none of this has been seen on an iPad. Install the Dev build.
- [ ] iPad, portrait and landscape: the four destinations (Bible, Search, Listen, More) show as a floating tab bar at the top, with no sidebar button. No other destinations appear.
- [ ] Rotate on each tab: the selected tab and the reader's place are kept.
- [ ] Split View at half and at a third, and Slide Over: the app runs beside another app. A narrow window shows the bottom tab bar, as on iPhone; widening it brings back the top bar.
- [ ] Start listening in a narrow Split View window and go to the Bible: the recording bar shows above the bottom tab bar, Stop works, and Return to transcript opens Listen. (At regular width the island or transcript column replaces it, issue #174.)
- [ ] iPhone: the bottom tab bar, its shrink on scroll and the recording bar behave exactly as before. The iPhone stays portrait only.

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
- [ ] At App Store submission, set whether the iPad app is available on Apple-silicon Macs: recommended **off** until a Mac app exists (spec #124). This is a store setting, not code.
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
