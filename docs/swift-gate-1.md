# Gate 1: offline Chinese reader

Build: `swift/build-device` from `swift-native-rewrite` (commit `aec3da1`), installed on the owner's iPhone as **Acquiro Dev** (`com.dyox.acquiro.dev`). It replaces the Flutter Dev build. The TestFlight app is untouched. The app's data is independent of the Flutter Dev build's: nothing is migrated yet.

Nobody has seen this app on a screen before this gate. Everything below that concerns looks, feel or speed is unverified.

## What works (by automated checks)

- Chinese (CUV) and English (BSB) text parse completely and match the Flutter parser's output verse for verse, 31,031 and 31,086 verses.
- Dictionary lookups match the Flutter app's results for the checked words, verses and tap selections. The index holds 197,925 terms.
- Settings round trip, recover from bad values, and every accent meets 4.5:1 contrast on every fixed theme.
- Paging order across book boundaries, book search and the default opening chapter.
- The app compiles for iOS with Swift 6 strict concurrency and no warnings, with the Bible texts, dictionary index and four Noto fonts in the bundle.

## What exists in the app

Book list, chapter and verse grids, passage picker, swipe between chapters, English per verse or tap to reveal, tap-to-lookup with a definition sheet, pinyin and tone colours, reader settings (theme, accent, font, text sizes, toggles), remembered reading position.

## Not built yet

Search, saved verses, other languages and English versions, audio, Listen, AI, external dictionary links, character components, frequency views, images, paragraph mode, Blur English, Words of Jesus, and migration from the Flutter apps. See [swift-rewrite-plan.md](swift-rewrite-plan.md).

## iPhone checklist

Reading and navigation
- [ ] First launch opens Genesis 1 and Chinese text appears without a long wait. Note how long the loading screen shows.
- [ ] Swipe left and right between chapters, including from Genesis 50 into Exodus (a title page) and back.
- [ ] Book list, chapter grid, passage picker (type a book name in English, Chinese or pinyin) all open the right passage and land on verse 1.
- [ ] Quit and relaunch: you return to the chapter you left.
- [ ] Back from the reader returns where you came from.
- [ ] Scrolling feels smooth in a long chapter (Psalm 119).

English
- [ ] Tap a verse to show its English, tap again to hide it. Show English in settings puts English under every verse.

Lookup
- [ ] Tap a word (for example 神 or 创造 in Genesis 1:1): the word highlights and the sheet opens with the pinyin, meanings and other readings.
- [ ] The reader stays scrollable behind the sheet and you can tap the next word. A tap near the bottom scrolls that verse clear of the sheet.
- [ ] Previous and next word buttons, including across verses. Swipe down and the close button dismiss.
- [ ] Tapping punctuation or a word with no entry behaves sensibly.
- [ ] Airplane mode: reading and lookup both still work.

Pinyin and tone colours
- [ ] Turn pinyin on: characters line up with their pinyin, line spacing stays comfortable, taps still hit the right word.
- [ ] Turn tone colours on: the colours are distinguishable and readable on each theme. Tones 2 and 3 are the weakest on Sepia.

Appearance
- [ ] System theme follows the phone's light and dark setting. Switch the phone to dark with the settings sheet open: nothing flashes the wrong colours.
- [ ] Light, Sepia, Dark and Black each paint the reader, book list, pickers and settings sheet consistently. Try each accent.
- [ ] Fonts: System, Noto Sans and Noto Serif render Chinese correctly in verses, the passage title and the picker.
- [ ] Text sizes: Chinese and English steppers change the reader live. Check the largest sizes.
- [ ] Settings → Display & Brightness → Text Size, including the largest accessibility sizes, does not break the reader, grids or picker. Bold Text is respected.

## Questions for the owner

- Should the word highlight cover only the word, or also the punctuation after it, as Flutter does?
- Should tone colours 2 and 3 be deepened? They reach 4.3:1 contrast on Sepia, below the 4.5:1 target for small pinyin.
- A clean install opens Genesis 1 here; Flutter opens the book list. Keep this?
- The full OFL licence text for the Noto fonts still needs shipping from an acknowledgements screen before any release ([docs/licenses/noto-fonts.md](licenses/noto-fonts.md)).
