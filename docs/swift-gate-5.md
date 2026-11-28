# Gate 5: Listen (group E)

Covers issues #69 (live transcription), #70 (recording while reading), #71 (saved transcripts), #72 (looking up transcript words), #73 (translation) and #74 (this gate), in one pass.

Build: installed on 2026-11-21 as Acquiro Dev (com.dyox.acquiro.dev) from commit 4e6088c, the tip of the Listen stack (#82, #83, #84, #87, #88). The TestFlight app is untouched.

**Not checked by an agent.** No agent has looked at anything in this gate on a screen. The automated checks test the logic only: recording states, saving, the saved list, translation queueing and settings. Two earlier phone tests only checked that buttons changed state. Everything below about how it looks, how it feels, what it hears and how long it lasts is unchecked until you try it.

If something fails, write down what you did and what you saw (a screenshot helps), then carry on.

Have ready: some Chinese speech (you speaking, a video on another device, or a sermon), Wi-Fi, and about 30 minutes. The long recordings at the end are optional.

## iPhone checklist

### 1. First launch and microphone permission
- [ ] Open Acquiro Dev. The tabs read Bible, Search, Listen, More.
- [ ] Tap Listen. You see a language menu, Start listening, and the line "Transcription stays on your iPhone. Audio is not saved."
- [ ] Open the language menu. Write down which Mandarin options it lists.
- [ ] Tap Start listening. When iOS asks for the microphone, tap Don't Allow. A message says the microphone is needed and to turn it on in iOS Settings. Nothing crashes.
- [ ] Turn the microphone on in iOS Settings → Acquiro Dev, come back and tap Start listening again. It starts this time.
- [ ] The first time, "Preparing Chinese transcription" may show while the speech model downloads. It finishes and starts listening (or you can Cancel it).

### 2. Start, pause, resume, stop
- [ ] Play or speak Chinese. The status says "Listening", and text appears within a few seconds.
- [ ] Grey text is still being worked out. It changes in place and is not repeated as new lines. Finished passages turn black and stop changing.
- [ ] Tap Pause. The status says "Paused · microphone off", and speech is no longer written down.
- [ ] Tap Resume. Listening carries on, and new text goes under the old text.
- [ ] Scroll up while it is listening. The screen stops following and shows "Return to live" with a count of new passages. Tap it: you jump to the newest text.
- [ ] Tap Stop and save in the middle of a sentence. That last sentence is still saved, and "Transcript saved" shows.

### 3. Look up words in the transcript
- [ ] Start a new session. Tap a Chinese word in the transcript. The definition sheet opens, shows "TRANSCRIPT · m:ss" above the passage, and has no Save verse button or previous/next arrows.
- [ ] The word you tapped is not hidden by the sheet. If it was low on the screen, it scrolls up.
- [ ] Opening the sheet stops the screen following new speech. "Return to live" closes the sheet and jumps to the newest text.
- [ ] Tap a grey word that is still changing. It looks up, and the transcript keeps updating behind the sheet.
- [ ] Hold a word and slide across others. The small dictionary popup follows your finger. Lifting your finger does not open the sheet.
- [ ] In the sheet's AI section, try Explain and Sentence. The answer talks about spoken Mandarin and uses only that passage.
- [ ] After Stop and save, tapping and holding words in the stopped transcript still works.
- [ ] Go to the Bible tab. Word lookup, Save verse and the arrows work as before. The transcript's sheet never shows up there.

### 4. Saved transcripts
- [ ] Tap the list button at the top right of Listen. Saved Transcripts opens. On a fresh install it says "Your transcripts will appear here after listening."
- [ ] With two sessions saved, the newest is at the top. Each row shows the title, date and time, length and number of passages.
- [ ] Tap a row. The transcript opens with times. Tapping and holding words looks them up. Going back closes any open definition.
- [ ] Tap Copy. The icon briefly becomes a checkmark. Paste in Notes: one passage per line, with no times.
- [ ] Delete from inside a transcript. "Delete transcript?" asks first. Cancel keeps it. Delete removes it and goes back to the list.
- [ ] Swipe left on a row and tap Delete. The same question shows. After deleting, the row stays gone after you close and reopen the app, and your other transcripts are still there.
- [ ] Pull down on the list. It refreshes.
- [ ] While you are recording, that session does not appear in the list. After Stop and save, it appears.

### 5. Translation setup and offline use
- [ ] In Listen, tap Transcript Settings. A half-height sheet opens with the transcript still visible behind it. Done closes it. A saved transcript has the same button.
- [ ] Change the Chinese and English sizes, Tone colouring and Pinyin. The transcript behind the sheet changes straight away. Close and reopen the app: your choices are kept.
- [ ] Before setup, turn English translation on. Each passage shows a quiet line asking you to download Chinese–English. There is no blank and no crash.
- [ ] The settings row says "Chinese–English download required." Tap Download Chinese–English, then cancel Apple's prompt. It says "Setup cancelled…" with Retry setup, and English translation stays off.
- [ ] Tap Retry setup and accept. The row says "Chinese–English ready offline." and English translation turns on. Passages already on screen get English without you restarting the app.
- [ ] While someone is speaking, each new passage shows "Translating…" once. Then English appears and updates in place as the Chinese changes, without going back to "Translating…".
- [ ] Switch between Fast and Fluent. Both give English, and what is on screen is translated again.
- [ ] Turn on Airplane mode. Start a new session and speak. Transcription and English both still work. Try Traditional Chinese (zh-TW) from the language menu too, if it is listed.
- [ ] A saved transcript also shows English under each passage.
- [ ] Turn Airplane mode off.

### 6. Recording while reading, and on the lock screen
- [ ] Start listening, then go to the Bible tab. A bar above the tabs shows a red microphone and "Listening", with Return to transcript and Stop.
- [ ] Read a chapter and look up a few words while speech continues. Then tap Return to transcript: no text is missing, and the bar goes away on Listen.
- [ ] Scroll the Bible so the tab bar shrinks. The bar becomes one line and is still usable.
- [ ] Go to the Home Screen and use another app for a minute, then come back. It is still listening, with no gap.
- [ ] Lock the phone for a couple of minutes while speech plays, then unlock. The text from while it was locked is there.
- [ ] Tap Stop on the bar from the Search tab. The transcript saves and the bar goes away.

### 7. Interruptions, headphones and word audio
- [ ] While listening, get a phone call (or start Siri). Recording stops clearly with "Recording interrupted", and the text so far is kept. In Saved Transcripts it has an orange "Interrupted" label.
- [ ] After the interruption, tap Start listening. A new session starts.
- [ ] While listening, connect or disconnect Bluetooth or wired headphones. The session stops and says it was interrupted. Start again on the new headphones: it works.
- [ ] While listening, open a word and tap the speaker button. Note whether the word plays and whether recording keeps going or stops. Write down which one happens.
- [ ] Force quit Acquiro Dev while it is listening, then reopen it. That session is in Saved Transcripts marked "Interrupted", with its finished text. The last grey text may be missing.

### 8. Long recordings (optional, when practical)
- [ ] Record with the screen locked for at least ten minutes. After you unlock, the text runs on with no gap and saves.
- [ ] Record a full 45–90 minute lecture or sermon. Check the text is complete and sensible. Note battery used, whether the phone got hot, and how far the text lags behind the speaker.
- [ ] Note how well it handles names, Bible terms, accents and mixed Chinese and English.

### 9. Dark mode and largest text
- [ ] Dark mode, and one reader theme (Sepia or Black): the Listen screen, the word mark, pinyin and tone colours, the recording bar, Saved Transcripts (including the Interrupted label) and Transcript Settings are all readable.
- [ ] Largest text size (Settings → Accessibility → Larger Text, maximum): Listen, saved transcript rows, the Transcript Settings rows and the readiness text wrap instead of being cut off.

### 10. Listen controls update (#142, #143)

Added after this gate's build. Check on a build with #142 and #143.

- [ ] Start listening. The tab bar stays full size on Listen. The bar above it shows a pulsing red microphone, "Listening", Pause and Stop. There is no "Listen" title and no buttons under the transcript.
- [ ] Tap Pause in the bar. The microphone shows crossed out and the bar says "Paused · microphone off". The button becomes Resume. Tap it: listening carries on.
- [ ] Go to the Bible and scroll. The tab bar still shrinks there, and the bar offers Return to transcript instead of Pause.
- [ ] Back on Listen, scroll up a little while speech arrives. Following stops, and a glass button with a down arrow and "N new" shows at the bottom right, above the bar. It does not cover a word you are about to tap.
- [ ] Tap it. You jump straight to the newest text, with no scrolling animation.
- [ ] Scroll up, then scroll back to the bottom yourself. Following resumes and the button goes away.
- [ ] Fling to the bottom while speech is arriving, and rest a finger at the bottom while speech arrives. Following keeps going both times.
- [ ] Tap Stop in the bar. The transcript saves, the bar goes away, and the button under it says "Start listening" (not "New session"). There is no line above the Start panel.
- [ ] While preparing, Cancel is a glass button that is easy to hit.
- [ ] Check all of the above in light and dark mode.

### 11. Transcript line cleanup (#146)

Added after this gate's build. Check on a build with #146, in a saved transcript and while listening.

- [ ] No line starts with a comma, a full stop or a space.
- [ ] A short piece such as "被。" sits at the end of the line before it, under that line's timestamp, not on a line of its own.
- [ ] While you speak, the newest line grows on its own line, and the line above it does not jump as each new sentence starts.
- [ ] Tap a word near the end of a joined line: the right word is marked, and the sheet's context is the whole joined line. With English translation on, the English under a line never starts with ", ".
- [ ] Open a word you saved from a short line before this build, from the line it now sits in: the star is filled and says it was saved from this line. Tap it: Saved Words does not gain a second line for it.
- [ ] Saved Transcripts says "N lines" ("1 line" for one), and More → Saved Words says "1 line" or "2 verses and 1 line" for words saved from a transcript.
- [ ] Copy a saved transcript: the copied text still has the original commas and short pieces, as heard.

## Owner acceptance

Fill this in yourself. It is kept apart from anything automation checked.

- [ ] Accept gate 5 as it is
- What to change before accepting:

## Owner results (2026-11-21, build 4e6088c)

Passed: sections 1, 2 (apart from the speed), 4 (apart from the delete popups), 6 (first four items), 9 (dark mode). Not tested by the owner: the rest of section 5, section 6 lock-screen and Stop-from-Search, sections 7 and 8, largest text.

Found, fixed in slice 59 and to be rechecked on the phone:
- Text took too long to appear while listening. Now asks the recognizer for `.fastResults`.
- Holding a word did nothing in Listen (tap worked), live and saved. A zero-distance drag gesture on the transcript's scroll view is the suspect; it is replaced by a scroll-phase check.
- With a short transcript the sheet covered the tapped word. The transcript now has room under it while the sheet is open.
- Delete confirmation appeared as a floating popup in the wrong place. Now an alert.
- A passage said to download Chinese–English while Settings said ready. Lines are now made again when the check finds it installed, and a "not installed" error from a language that is installed no longer says to download. The likely root cause (found by a GPT-6.2 Sol review): the readiness check asked about Apple's default models while Fast translation needs the fast model, so Settings could say ready with the fast model missing. The check and the Download button now both use the fast model. Not yet confirmed on the phone.
- Sentence breakdown ran on in one block when the model separated the labels with commas. Commas now split the labels too, but only when Flutter's rules find nothing (Flutter splits on semicolons only).

Not fixed: Explain's wording and the AI's own mistakes (for example calling 你 an informal form of 您) come from the model.
