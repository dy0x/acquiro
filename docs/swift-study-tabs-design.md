# Swift study tabs: design

Issue #77 (parent #67). This is a design only; issue #78 builds it. Written 2026-11-21 against `origin/master`. The mockups are static HTML rendered to PNG ([source](design/study-tabs/mock.html)); nothing was run on a device or simulator.

## The idea in one paragraph

Study tabs are up to four extra reading places that each live on their own. The reader always shows one *context*: either **Reading**, the main context that exists today, or one pinned tab. Each context remembers its book, chapter and scroll position. Reading inside a context moves that context. Pinning never moves you: it copies a verse's place into a new tab and you stay where you are. The tabs sit in one row of glass chips under the navigation bar, with Reading first.

| Light, Teal | Sepia, Umber, word sheet open | Dark, Plum, limit reached |
| --- | --- | --- |
| ![Light theme, three tabs, 约 3 active](design/study-tabs/light.png) | ![Sepia theme, four tabs, definition sheet open](design/study-tabs/sepia.png) | ![Dark theme, Pin as Tab submenu at the limit](design/study-tabs/limit.png) |

| Large Dynamic Type, collapsed menu | Dark, Teal, after closing a tab |
| --- | --- |
| ![Accessibility text size, strip collapsed to one menu](design/study-tabs/large.png) | ![Undo notice after closing 罗马书 8](design/study-tabs/undo.png) |

## Placement and anatomy

- **Where.** A row directly under the navigation bar, attached with `.safeAreaBar(edge: .top)` on `ReaderView`, so text scrolls under it with the system scroll edge effect. It exists only when at least one tab is pinned. It never shows outside the reader (book list, chapter grid).
- **Why the top.** It sits beside the passage capsule, which says where you are; the strip says where else you are. The bottom is already full: tab bar, recording accessory, chapter chevrons, reader notices and the definition sheet's 45% detent. The definition sheet covers the bottom, not the top, so tabs stay usable while studying a word (sepia mock).
- **Row.** 44 pt tall, 16 pt side insets (aligned with the passage capsule), 8 pt between chips. One `GlassEffectContainer` holds the chips so the glass merges and morphs.
- **Reading chip** (always first, never closes). SF Symbol `book`, then the label. `book.fill` when active. When space is short it drops its label and becomes a 44 pt circle (sepia and dark mocks).
- **Tab chip.** Label only, no icon: short Chinese book name plus chapter, such as `约 3`, `罗 8`, `诗 119`, `林前 13`. A tab resting on a title page shows the book name alone.
- **Label type.** The book name in the reader typeface (Noto Serif SC or Sans SC, or the system font, as the passage capsule uses), semibold. The chapter in SF with monospaced digits. Size follows `.subheadline` through `@ScaledMetric`.
- **Inactive chip.** `.glassEffect(.regular.interactive(), in: .capsule)`, label in `colors.text`, icon in `colors.muted`.
- **Active chip.** The same glass tinted with `colors.accentWash` (from `AccentWash`, so pastel accents use their pastel on Light and Sepia), label and icon in `colors.accent`. An active tab, not Reading, also shows a close button: `xmark` at 10 pt bold in a 20 pt circle of the accent at 16%.
- **Chip size.** 36 pt visual height, 14 pt horizontal padding, 18 pt corner radius (capsule). The hit area is the full 44 pt row height.

## States

| State | What shows |
| --- | --- |
| 0 tabs | No strip. The reader looks exactly as it does today. |
| 1 to 4 tabs | Reading chip plus the tabs, in the user's order. |
| Reading active | Reading chip tinted; no close button anywhere (undo mock). |
| Tab active | That chip tinted with its close button. |
| Labels do not fit | Step down in order: (1) Reading labelled; (2) Reading icon only; (3) the row scrolls sideways with the active chip kept in view (`ScrollView(.horizontal)` with `scrollPosition`). Use `ViewThatFits` for 1 and 2. At 393 pt, Reading icon-only plus four short labels fits; three-digit Psalms or two-character books can reach step 3 on 375 pt phones. |
| Dynamic Type up to xxxLarge | Chips grow with the text. No cap, unlike the passage capsule. |
| Accessibility sizes (AX1 and up) | The row collapses to one capsule button: the active context's full Chinese name, chapter and a `chevron.down`. It opens a `Menu`: Reading (with the subtitle "Reading"), a divider, each tab with a checkmark on the active one, a divider, and Close Tab when a tab is active (large mock). |
| Increased contrast | Add a 1 pt `colors.border` stroke to each chip; `ReaderColors` already strengthens it. |

## Interactions

### Pin

- **Entry point.** The verse menu (hold the verse number or English line) gains **Pin as Tab** (`pin`), after Save Verse. Flutter's "Pin as tab" lives in the same place.
- **What it pins.** That verse's chapter, anchored with the held verse at the top. You stay in your current context.
- **Confirmation.** The notice "Pinned as a tab". The first pin also slides the strip in under the navigation bar (0.25 s ease-out). Adjust the scroll offset by the strip's height so the verse under your finger does not jump.
- **Already pinned.** If any tab is already in that book and chapter, the item reads **Go to Pinned Tab** (`pin.fill`) and switches to it instead. Reading counts as pinned only for this check: Pin as Tab while in Reading at John 3 still pins, because Reading is not a tab.
- **Limit reached.** With four tabs, Pin as Tab becomes a submenu titled "Pin as Tab", with the message "Four tabs are pinned. Choose one to replace with 约翰福音 3:16." It lists the four tabs (limit mock). Choosing one gives that tab the new place, keeps its slot, and shows "Replaced 罗马书 8" with Undo.

### Switch

- **Tap a chip.** Saves the current context's place, then shows the chosen one at its saved place.
- **Animation.** The tint morphs to the new chip through `glassEffectID`. The reader crossfades over 0.2 s; it does not page across the Bible. Restore the scroll anchor before the fade-in. With Reduce Motion, crossfade only.
- **Feedback.** `.sensoryFeedback(.selection)`.
- **Tap the active chip.** Does nothing.
- **Open definition sheet.** It closes first (`lookup.dismiss { switch }`), as the passage picker does. Any page change already clears the lookup.
- **No swipe gesture between tabs.** Horizontal swipes belong to the chapter pager, and the left-edge swipe stays back to the book list.

### Close

- **Ways to close.** The close button on the active chip; **Close Tab** in any tab chip's context menu; **Close All Tabs** (destructive) in the Reading chip's context menu.
- **Closing the active tab.** You go to Reading at its saved place. Reading always exists, so the result is predictable.
- **Undo.** A notice shows "Closed 罗马书 8" with **Undo** for 5 s (undo mock); Close All shows "Closed 3 tabs". Undo restores the tab or tabs with their place, slot and, if it was active, the active state. The existing `ReaderNoticeBar` takes no taps, so this needs a tappable variant; reuse the More tab's undo bar pattern (system glass capsule, 44 pt Undo button).
- **Last tab closed.** The strip slides away after the undo window, so Undo still has something to land in; it is empty but visible until then.

### Reorder

- **Tab chip context menu.** Close Tab, Move Left, Move Right. A move is disabled at the end of the row; Reading never moves.
- **Menu preview.** Shows the tab's reference and its top verse, as the verse menu's preview does.
- **No drag reorder.** Drag-to-reorder from Flutter is dropped (see open questions).

## What a context remembers, and when

- **Each context.** Book, chapter (or the book's title page), and a scroll anchor: the top visible verse number plus how far that verse has scrolled above the top edge, as a fraction from 0 to 1. A fraction survives text size, pinyin, English and Dynamic Type changes better than points do. If the fraction is hard to get in the first build, the verse alone is acceptable; it is still a real position, not verse 1.
- **Not remembered.** Revealed English lines, the selected word, the definition sheet, search highlights. These are transient today and stay so.
- **Live tracking.** The active context's place updates in memory as you read: page changes from swipes, the chevrons, the passage picker or the book list, and scroll (sampled from `ChapterPage`, debounced by about 0.5 s).
- **Persisted** on every switch, pin, close, replace, undo and page change. Also when the scene goes inactive or to the background, and otherwise at most every 2 s while scrolling.
- **Reading's chapter.** It is still also written to `ReaderSettings.readingPosition` through `savePosition`, as today, so nothing that reads it changes.

## Relaunch

- **What comes back.** Tabs, their order, the active context and every place.
- **Where it opens.** The reader opens on the active context at its anchor, with the book list one step back, as today.
- **Unavailable place.** A place whose chapter is not in the loaded Bible (possible once other languages arrive) opens that book's title page, or Genesis 1 if the book is missing. The stored place is kept, not rewritten.
- **First launch after #78.** The new store is seeded from the imported `library.studyTabs.v1` collection: each resolved record becomes a tab anchored at its verse, in the same order, with Reading active. Unresolved records stay in v1's diagnostics and are not shown.

## Interplay with the rest of the reader

- **Definition sheet.** The strip stays above the 45% detent and works there; the large detent covers it. The 360 pt bottom content margin under the sheet is unchanged. The hold card (`WordPeekLayer`) needs a top reserve equal to the strip height so it never lands under the chips.
- **Recording accessory and tab bar.** No overlap. Both live at the bottom; the strip is at the top and does not hide when the tab bar minimizes.
- **Chapter chevrons.** Unchanged. They hide on scroll down; the strip does not (see open questions).
- **Paragraph mode.** The anchor is verse-based, so it works in both modes. In paragraph mode the top verse is the verse whose text starts the first visible line. Switching reading mode keeps the verse and resets the fraction to 0.
- **Search results and saved verses.** These open in **Reading**, switching to it if a tab was active, so a jump from outside the reader never overwrites a pinned place. The search highlight belongs to Reading and clears on any switch.
- **Passage picker and book list.** Inside the reader these are reading, so they move the active context.
- **Leaving the reader.** Popping to the book list keeps the active context; choosing a chapter there moves it.

## Hit targets and accessibility

- **Chips.** Every chip's hit area is at least 44 by 44 pt: the full row height, plus padding so the Reading circle is exactly 44 pt.
- **Close button.** It owns a 44 by 44 pt zone at the chip's trailing end, inside the chip. The chip widens to make room, so the zone never reaches the next chip. Tapping elsewhere on the active chip does nothing.
- **Dynamic Type, Reduce Motion, increased contrast.** As above. The labels meet the reader's existing 4.5:1 accent rule, since they use `colors.accent` on `accentWash`, which SettingsKitTests already check.
- **No VoiceOver section,** per the owner. Still give each chip a plain label ("Romans 8, tab", "Reading, Genesis 12") and the selected trait.

## Why four

Keep the limit at four pinned tabs (five contexts with Reading).

- **Fit.** Four short labels plus the Reading circle fit one row on a 393 pt iPhone without scrolling, and nearly on 375 pt. A fifth tab would scroll or truncate on every phone, and a row you must scroll stops being a glance-and-tap control.
- **Data.** Flutter caps at four and `ReferenceCollection` already drops a fifth as `limitExceeded`, so imported data always fits and nothing behaves differently from the old app.
- **Use.** Study sessions compare a reading passage with a few others: gospel parallels (three or four), an Old Testament text and its New Testament quotation. Past four, people stop tracking which tab holds what; Saved Verses is the tool for long lists.
- **Cost is not the reason.** A tab is a few bytes and keeps no view alive; the pager builds pages lazily. The limit is about attention and width.

## Data model changes for #78

Add to `LibraryKit`. Keep `ReferenceCollection` as the immutable import result: its IDs are `book:chapter:verse`, which would change every time a live tab moves.

```swift
public struct ReaderPlace: Codable, Equatable, Sendable {
    public var bookAbbr: String        // Flutter abbreviation, as LibraryReference
    public var chapter: Int?           // nil: the book's title page
    public var verse: Int              // top visible verse; 1 on a title page
    public var verseOffset: Double     // 0..<1 of that verse scrolled above the top edge
}
public struct StudyTab: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID                // stable while the tab moves
    public var place: ReaderPlace
}
public struct StudyTabs: Codable, Equatable, Sendable {
    public static let limit = 4
    public private(set) var tabs: [StudyTab]
    public private(set) var active: StudyTab.ID?   // nil: Reading
    public private(set) var reading: ReaderPlace?  // Reading's full place
    // pin(_:) -> .pinned(id) | .alreadyPinned(id) | .full
    // replace(_:with:), close(_:) -> ClosedTabs (for undo), closeAll(), restore(_:)
    // move(_:by:), select(_:), updateActivePlace(_:)
}
```

- **Store.** `library.studyTabs.v2` (`UserDefaultsCodableStore<StudyTabs>`). Add it to `SwiftStoreKeys` and [swift-settings-keys.md](swift-settings-keys.md). Seed from v1 once, when v2 is absent; the app never writes v1.
- **Book short names.** `BookMetadata` needs `chineseShortName`, the standard CUV abbreviation: 创 出 利 民 申 书 士 得 撒上 撒下 王上 王下 代上 代下 拉 尼 斯 伯 诗 箴 传 歌 赛 耶 哀 结 但 何 珥 摩 俄 拿 弥 鸿 哈 番 该 亚 玛; 太 可 路 约 徒 罗 林前 林后 加 弗 腓 西 帖前 帖后 提前 提后 多 门 来 雅 彼前 彼后 约壹 约贰 约叁 犹 启. Check them against a printed CUV list.
- **App layer.** A `StudyTabsModel` (`@Observable`) owns the store. `AppModel.page` and a new `ChapterPage` scroll report (`scrollPosition(id:anchor: .top)` on the verse IDs) feed `updateActivePlace`. Restoring reuses the `focusVerse` path with the fraction added.
- **Tests (LibraryKit).** Pin, already pinned, full, replace, close active, close inactive, close all, undo of each, move at the ends, Codable round trip, v1 seeding (order, unresolved records, over-limit), and an unavailable place.

## Open questions for the owner

1. **Should Reading stay as a permanent main context, or should all tabs be equal, as in Safari?** Recommended: keep Reading. Why: pinning then never moves you, and a pin stays put unless you read in it, which is what "pin" meant in the old app.
2. **What should search results and saved verses open into?** Recommended: Reading. Why: a jump from outside the reader would otherwise overwrite a pinned study place.
3. **What should happen when you pin with four tabs already pinned?** Recommended: a Replace submenu, with Undo, instead of Flutter's "You can pin 4 tabs. Remove one to pin another." Why: one step instead of close, then go back, then pin.
4. **Keep drag-to-reorder from Flutter?** Recommended: no; use Move Left and Move Right in the chip menu. Why: with four items it is rarely needed, holding a chip already opens its menu, and drag inside a glass row is custom work.
5. **Should chip labels use Chinese short names or English abbreviations?** Recommended: Chinese short names (`罗 8`), with full Chinese and English names in menus. Why: it matches the Chinese-first reader, fits four chips, and the passage capsule shows the English name of the active context.
6. **Should the strip hide on scroll down, like the chapter chevrons?** Recommended: no. Why: a top bar that comes and goes shifts the text under your eyes, and the strip only exists once you have chosen to pin.
7. **Where should closing the active tab take you?** Recommended: Reading. Why: it always exists, so the result is the same every time.
