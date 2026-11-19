# Slice 9 acceptance matrix: iPhone checklist

This is the gate in [liquid-glass-plan.md](liquid-glass-plan.md) between the Glass and Platform skin work (slices 1 to 8) and the Android and cleanup slices (10 to 12). Slices 10 to 12 do not start until you accept it. Test on the iPhone, in the Dev build (`./build-local`). No VoiceOver checks.

Branch: `glass-overhaul-skin`. Last owner check: slice 8 follow-up, all items passed except the swipe animation in the reader (see Open bugs).

## Setup

Themes (More → Settings): Light, Sepia, Dark, Black (`amoled`). Accents: Ink, Plum, Teal, Umber, Slate. The phone's own Light/Dark setting is a separate switch and matters for native sheets.

## 1. Themes by accents (20 combinations)

For each of the four themes, step through all five accents. In each combination look at these four places and tick the theme when all five accents pass:

- Reader on a real chapter, with a selected word and the definition panel open.
- Bible tab book list, then a chapter grid, then the verse picker.
- More, and the settings sheet opened from it.
- A native list sheet: More → Saved verses, and Acknowledgements.

Look for: text you cannot read, a card you cannot tell from its sheet, an accent that disappears against its background (Ink on Black, Slate on Dark), and the tab bar tint.

- [ ] Light × all accents
- [ ] Sepia × all accents
- [ ] Dark × all accents
- [ ] Black × all accents

## 2. Phone appearance against app theme

Native sheets follow the app theme, not the phone setting. Check Saved verses and Acknowledgements for these pairs:

- [ ] Phone light, app Dark
- [ ] Phone dark, app Light
- [ ] Phone dark, app Sepia
- [ ] Phone light, app Black

## 3. Accessibility settings

- [ ] Largest text (Settings → Accessibility → Display & Text Size → Larger Text, Larger Accessibility Sizes at maximum): reader, Bible tab, More, Listen with the recording bar, settings sheet and passage picker. Nothing clipped or overlapping, buttons still 44 pt.
- [ ] Reduce Transparency on: tab bar, sheets and menus stay readable.
- [ ] Increase Contrast on: hairlines and muted text stay visible in Dark and Sepia.
- [ ] Reduce Motion on: page swipes and sheets do not fly or bounce.

## 4. Chinese word taps

- [ ] Tap and hold 以色列 (Gen 32:28), 以色列人 (Exod 14:29) and 行公义 (Mic 6:8): definitions, pinyin (行 reads xíng), previous and next word, English translation.
- [ ] Verse mode and paragraph mode both work.
- [ ] Same checks in Dark with an accent other than Teal.

## 5. Offline reading

- [ ] Turn on Airplane mode, force quit, reopen. Open a book, swipe across chapters and into the next book, look up a word. Bible text and the bundled dictionary work. AI, external dictionary and web links fail gracefully.

## 6. Navigation and stability

- [ ] Left-edge back swipe on every pushed screen (chapter grid, verse picker, AI API, Privacy, Acknowledgements).
- [ ] Swipe from Genesis 1 backwards and from Revelation 22 forwards: nothing breaks at the ends of the Bible.
- [ ] Rotate to landscape on the reader and More. It is not a supported mode, so just confirm nothing crashes.
- [ ] Relaunch the app after changing theme, accent and font size: all three persist.

## 7. Carried over from earlier slices (tick if not already done)

- [ ] Slice 6/7: native alert for deleting a saved verse, the Undo path, and the Voice menu button.
- [ ] Slice 8: the recording capsule while recording on another tab, and Pause then Stop and save.

## Open bugs, not blockers unless you say so

- Reader: on a book's title page, swiping back to the previous book glitches the animation the first time. Cause not confirmed. See TODO.md.
- Book list stops in a hard edge above the floating tab bar instead of scrolling under it. Fixing it means changing the bottom padding of every screen.

## Decision

Accept, or list what to fix. Accepting also settles the departures recorded in TODO.md under slice 8: `CupertinoIcons` stay on Flutter surfaces; the stock Cupertino and adaptive controls count as Flutter surfaces, not Glass; Search keeps its inline bar; SnackBars and two dialogs stay Material.
