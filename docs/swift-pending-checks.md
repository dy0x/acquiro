# Pending device checks

The owner tests when convenient, not at every gate. This file is the running list of what has been built but not yet seen on a phone, newest first. Agents add to it when a slice or gate ships; the owner ticks items off (or says "checked") and agents remove them. A gate checklist in `docs/swift-gate-N.md` has the full steps; this page only says what is still open.

Nothing in the Swift app has been checked by an agent on a screen. Automated checks cover logic only.

## Open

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
- [ ] Tab order is Bible, Search, More (fix in slice 23).
- [ ] Decide: should back from a search result return to the results (Flutter does) or the book list (now)?

### Migration (gate 2, waived)
- [ ] Not tested on a phone, by the owner's choice: the Flutter import and whether the Swift app can read Keychain API keys the Flutter app saved. Run `swift-gate-2.md` before anyone else's data matters.

### Release blockers (not device checks)
- [ ] Privacy Policy text is the Flutter app's and is wrong for the Swift app.

## Verified by the owner

- Gate 1: reading and navigation, remembered position, English alongside, word lookup and the definition sheet, offline use, pinyin and tone colours, themes, fonts, text sizes, book list on a clean install. Found and fixed: two-digit chapter tiles, and the settings sheet keeping its old theme.
- Gate 1 not checked by the owner: Dynamic Type at the largest accessibility sizes (waived).
