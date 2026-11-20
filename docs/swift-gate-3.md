# Gate 3: Search, saved verses and More (Milestone 3, group A)

Build: `swift/build-device` from `swift-native-rewrite` (commit `12bd92f`), installed on your iPhone as **Acquiro Dev**. It replaced the Flutter Dev build; your TestFlight app is untouched.

None of this has been seen on a screen. Everything below about looks, feel or speed is unverified until you try it.

## What the app now has

Three tabs: **Bible**, **More** and **Search**. Search sits at the end of the tab bar with its field in the bar (iOS 26's search tab), where Flutter puts it second. Hold any verse to save, remove, copy or share it. Saved verses show a small bookmark and appear in More → Saved Verses.

## Checked automatically

- Search results, order, the 300-per-Bible cap and every highlight position match the Flutter app's results for 54 real queries.
- Saved verse toggling keeps the verse's original text, removes every stored copy, and never writes to a store it could not read. A verse saved elsewhere in the meantime is kept.
- The Search typing and history rules (250 ms wait, a late search never replaces a newer one, history on submit, on opening a result, or after 1.5 s) are tested with a manual clock.
- The app builds for iOS with Swift 6 strict concurrency and no warnings.

## Not built yet

Audio, Listen, AI, external dictionary links, other languages and English versions, study tabs and pin as tab, paragraph mode, word-drag selection, and the definition panel's own Save verse button. Search matches verse text only, like Flutter: it does not look up book names, references (`John 3:16`) or pinyin.

## iPhone checklist

Search
- [ ] Tap Search. Type `神`: results appear after a short pause, in two groups (Chinese first, then English), with the match highlighted in each row.
- [ ] Type `God`: English results, with `God` highlighted. Scroll a long result list (`the`): it stays smooth.
- [ ] Type something with no results (`zzzz`): you get a clear no-results state.
- [ ] Tap a result: the Bible tab opens at that verse with only that match highlighted. Tap a word in the verse to look it up: lookup still works. Open a different passage: the highlight goes away.
- [ ] Clear the field: recent searches show. Tap one to run it again. Hold one to remove it. Use the clear action. The list never grows beyond 20.
- [ ] Leave the Search tab and come back: your query and results are still there.
- [ ] Back from a result lands on the Bible book list, not on your results (Flutter returns to the results). Tell me whether that bothers you.

Saved verses
- [ ] Hold a verse in the reader: a menu offers Save Verse, Copy and Share. Does holding feel right next to tapping a word? Does it fight swiping between chapters?
- [ ] Save a verse: a small bookmark appears by its verse number and a short "Verse saved" confirmation shows. Hold it again and remove it: the bookmark goes away.
- [ ] More → Saved Verses: your saved verses are listed with the Chinese book name and the text. Tap one: it opens in the reader on the Bible tab. Swipe one to remove it, then tap Undo within 6 seconds.
- [ ] Force-quit and reopen: your saved verses are still there.
- [ ] Copy a verse and paste it: it reads `约翰福音 3:16` then the text.

More
- [ ] More shows the app name and version, Saved Verses, Reader settings, Data from the old app, Acknowledgements and Privacy Policy. Each opens.
- [ ] Acknowledgements lists the Bibles, CC-CEDICT and the Noto fonts, and the font licence row opens the full OFL text.
- [ ] Privacy Policy opens. Its text is still the Flutter app's and is wrong for the Swift app: that is a known open item before any release.
- [ ] Try the themes (System, Sepia, Dark, Black) on the Search, More and Saved Verses screens: they should match the reader.

## Questions for you

- Is Search at the end of the tab bar fine, or do you want it second as in Flutter?
- Should back from a search result return to the results, as in Flutter? It is a bigger change than it sounds.
- What group should come next: other languages and versions (Greek, Latin and more English versions), audio and Listen, or AI and external lookup?
