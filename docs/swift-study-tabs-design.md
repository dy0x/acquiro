# Swift study tabs: design

Issue #77 (parent #67). This is a design only; issue #78 builds it. Written 2026-11-21 against `origin/master`. The mockups are static HTML rendered to PNG ([source](design/study-tabs/mock.html)); nothing was run on a device or simulator.

## The idea in one paragraph

Study tabs are up to eight extra reading places that each live on their own. The reader always shows one *context*: either **Reading**, the main context that exists today, or one pinned tab. Each context remembers its book, chapter and scroll position. Reading inside a context moves that context. Pinning never moves you: it copies a verse's place into a new tab and you stay where you are. The tabs sit in one row of glass chips under the navigation bar, with Reading first; the row swipes sideways when they do not all fit.

| Light, Teal | Sepia, Umber, word sheet open | Dark, Plum, limit reached |
| --- | --- | --- |
| ![Light theme, six tabs scrolling sideways, 约 3 active](design/study-tabs/light.png) | ![Sepia theme, four tabs, definition sheet open](design/study-tabs/sepia.png) | ![Dark theme, Pin as Tab submenu at the limit](design/study-tabs/limit.png) |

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
- **Active chip.** The same glass tinted with `colors.accentWash` (from `AccentWash`, so pastel accents use their pastel on Light and Sepia), label and icon in `colors.accent`. Pinned tabs have no inline close button. Hold without dragging opens a Close Tab menu; hold and drag reorders.
- **Chip size.** 36 pt visual height, 14 pt horizontal padding, 18 pt corner radius (capsule). The hit area is the full 44 pt row height.

## States

| State | What shows |
| --- | --- |
| 0 tabs | No strip. The reader looks exactly as it does today. |
| 1 to 8 tabs | Reading chip plus the tabs, in the user's order. |
| Reading active | Reading chip tinted; no close button anywhere (undo mock). |
| Tab active | That chip tinted with its close button. |
| Labels do not fit | Step down in order: (1) Reading labelled; (2) Reading icon only; (3) the row swipes sideways (`ScrollView(.horizontal)` with `scrollPosition`), keeps the active chip in view, and lets the last chip run off the edge so it reads as scrollable. Use `ViewThatFits` for 1 and 2. About four short chips fit at 393 pt before step 3; with five to eight tabs the row always scrolls. Reading stays first in the scrolling row (it is not pinned to the edge). |
| Dynamic Type up to xxxLarge | Chips grow with the text. No cap, unlike the passage capsule. |
| Accessibility sizes (AX1 and up) | The row collapses to one capsule button: the active context's full Chinese name, chapter and a `chevron.down`. It opens a `Menu`: Reading (with the subtitle "Reading"), a divider, each tab with a checkmark on the active one, a divider, and Close Tab when a tab is active (large mock). |
| Increased contrast | Add a 1 pt `colors.border` stroke to each chip; `ReaderColors` already strengthens it. |

## Interactions

### Pin

- **Entry point.** The verse menu (hold the verse number or English line) gains **Pin as Tab** (`pin`), after Save Verse. Flutter's "Pin as tab" lives in the same place.
- **What it pins.** That verse's chapter, anchored with the held verse at the top. You stay in your current context.
- **Confirmation.** The notice "Pinned as a tab". The first pin also slides the strip in under the navigation bar (0.25 s ease-out). Adjust the scroll offset by the strip's height so the verse under your finger does not jump.
- **Already pinned.** If any tab is already in that book and chapter, the item reads **Go to Pinned Tab** (`pin.fill`) and switches to it instead. Reading counts as pinned only for this check: Pin as Tab while in Reading at John 3 still pins, because Reading is not a tab.
- **Limit reached.** With eight tabs, Pin as Tab becomes a submenu titled "Pin as Tab", with the message "Eight tabs are pinned. Choose one to replace with 约翰福音 3:16." It lists the eight tabs (limit mock). The active tab is listed but disabled: pinning never moves you, and replacing the page you are on would. Choosing one of the others gives that tab the new place, keeps its slot, and shows "Replaced 罗马书 8" with Undo.

### Switch

- **Tap a chip.** Saves the current context's place, then shows the chosen one at its saved place.
- **Animation.** The tint morphs to the new chip through `glassEffectID`. The reader crossfades over 0.2 s; it does not page across the Bible. Restore the scroll anchor before the fade-in. With Reduce Motion, crossfade only.
- **Feedback.** `.sensoryFeedback(.selection)`.
- **Tap the active chip.** Does nothing.
- **Open definition sheet.** It closes first (`lookup.session.dismiss { switch }`), as the passage picker does. Any page change already clears the lookup.
- **No swipe gesture between tabs.** Horizontal swipes belong to the chapter pager, and the left-edge swipe stays back to the book list.

### Close

- **Ways to close.** The close button on the active chip; **Close Tab** in any tab chip's context menu; **Close All Tabs** (destructive) in the Reading chip's context menu.
- **Closing the active tab.** You go to Reading at its saved place. Reading always exists, so the result is predictable.
- **Undo.** A notice shows "Closed 罗马书 8" with **Undo** for 5 s (undo mock); Close All shows "Closed 3 tabs". Undo restores the tab or tabs with their place, slot and, if it was active, the active state. The existing `ReaderNoticeBar` takes no taps, so this needs a tappable variant; reuse the More tab's undo bar pattern (system glass capsule, 44 pt Undo button).
- **Undo of a replace.** If the replaced tab has since become active, undo moves the reader to the restored place.
- **Last tab closed.** The strip slides away after the undo window, so Undo still has something to land in; it is empty but visible until then.

### Reorder

- **Pinned tab reordering.** Hold and drag a pinned chip onto another pinned chip: it lands in that slot and the tabs between shift along; the two do not swap. Dropping it on itself does nothing. The native drop proposal is Move, so the drag does not advertise copying with a green +. VoiceOver offers Move Left, Move Right and Close Tab actions. Reading is neither a drag source nor a drop target.
- **Menu preview.** Shows the tab's reference and its top verse, as the verse menu's preview does.
- **Reading hold menu.** Holding Reading offers Pin Current Chapter (using Reading's own place), or Go to Pinned Tab when already pinned (disabled when that tab is active) and Replace Tab at the eight-tab limit, where the active tab is disabled as in the verse menu. It retains Close All Tabs. Reading stays first.

## What a context remembers, and when

- **Each context.** Book, chapter (or the book's title page), and a scroll anchor: the top visible verse number plus how far that verse has scrolled above the top edge, as a fraction from 0 to 1. A fraction survives text size, pinyin, English and Dynamic Type changes better than points do. If the fraction is hard to get in the first build, the verse alone is acceptable; it is still a real position, not verse 1.
- **Not remembered.** Revealed English lines, the selected word, the definition sheet, search highlights. These are transient today and stay so.
- **Live tracking.** The active context's place updates in memory as you read: page changes from swipes, the chevrons, the passage picker or the book list, and scroll (reported by the chapter pages, debounced by about 0.5 s).
- **Persisted** on every switch, pin, close, replace, undo, move and page change. Also when the scene goes inactive or to the background, and otherwise at most every 2 s while scrolling.
- **Reading's place** lives only in this store.

## Relaunch

- **What comes back.** Tabs, their order, the active context and every place.
- **Where it opens.** The reader opens on the active context at its anchor, with the book list one step back, as today.
- **Unavailable place.** A place whose chapter is not in the loaded Bible (possible once other languages arrive) opens that book's title page, or Genesis 1 if the book is missing. A missing verse shows its chapter. The stored place is kept: scrolling what is shown instead never overwrites it, only turning to another page or opening a passage does. Reading's hold menu offers no pin for such a place, unless a tab already has its chapter.
- **Unreadable store.** It is never written. Study tabs work for that launch only, and the app opens on the book list.
- **First launch after #78.** The new store is seeded from the imported `library.studyTabs.v1` collection: each resolved record becomes a tab anchored at its verse, in the same order, with Reading active. Unresolved records stay in v1's diagnostics and are not shown.

## Interplay with the rest of the reader

- **Definition sheet.** The strip stays above the 45% detent and works there; the large detent covers it. The 360 pt bottom content margin under the sheet is unchanged. The hold card (`WordPeekLayer`) needs a top reserve equal to the strip height so it never lands under the chips.
- **Recording accessory and tab bar.** No overlap. Both live at the bottom; the strip is at the top and does not hide when the tab bar minimizes.
- **Chapter chevrons.** Unchanged. They hide on scroll down; the strip does not (see open questions).
- **Paragraph mode.** The anchor is verse-based, so it works in both modes. In paragraph mode the top verse is the first verse of the top paragraph block, or the anchored verse when it is inside that block (so switching back and forth does not drift), with fraction 0; restoring puts the block holding the verse at the top. Switching reading mode keeps the verse and resets the fraction to 0.
- **Search results and saved verses.** These open in **Reading**, switching to it if a tab was active, so a jump from outside the reader never overwrites a pinned place. The search highlight belongs to Reading and clears on any switch.
- **Passage picker and book list.** Inside the reader these are reading, so they move the active context.
- **Leaving the reader.** Popping to the book list keeps the active context; choosing a chapter there moves it.

## Hit targets and accessibility

- **Chips.** Every chip's hit area is at least 44 by 44 pt: the full row height, plus padding so the Reading circle is exactly 44 pt.
- **Close button.** It owns a 44 by 44 pt zone at the chip's trailing end, inside the chip. The chip widens to make room, so the zone never reaches the next chip. Tapping elsewhere on the active chip does nothing.
- **Dynamic Type, Reduce Motion, increased contrast.** As above. The labels meet the reader's existing 4.5:1 accent rule, since they use `colors.accent` on `accentWash`, which SettingsKitTests already check.
- **No VoiceOver section,** per the owner. Still give each chip a plain label ("Romans 8, tab", "Reading, Genesis 12") and the selected trait.

## Why eight

The owner chose a higher limit than Flutter's four, with a row that swipes sideways (decided 2026-11-21). Eight pinned tabs (nine contexts with Reading).

- **Fit.** About four short chips fit a 393 pt row; beyond that the row scrolls, with the active chip kept in view and the last chip cut by the edge as a scroll hint. The large-text menu and the replace submenu list eight items without scrolling.
- **Data.** Flutter caps at four, so imported tabs always fit. `ReferenceCollection` keeps its v1 limit of four for the import; the new `StudyTabs.limit` is eight.
- **Use.** Room for a full gospel-parallel set plus Old Testament sources. Past eight, Saved Verses is the better tool for long lists.
- **Cost is not the reason.** A tab is a few bytes and keeps no view alive; the pager builds pages lazily. The limit is about attention, and it is one constant if it needs changing after phone use.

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
    public static let limit = 8
    public private(set) var tabs: [StudyTab]
    public private(set) var active: StudyTab.ID?   // nil: Reading
    public private(set) var reading: ReaderPlace?  // Reading's full place
}   // editing is internal to LibraryKit
```

- **Store.** `library.studyTabs.v2` (`UserDefaultsCodableStore<StudyTabs>`). Add it to `SwiftStoreKeys` and [swift-settings-keys.md](swift-settings-keys.md). Seed from v1 once, when v2 is absent; the app never writes v1.
- **Book short names.** `BookMetadata` needs `chineseShortName`, the standard CUV abbreviation: 创 出 利 民 申 书 士 得 撒上 撒下 王上 王下 代上 代下 拉 尼 斯 伯 诗 箴 传 歌 赛 耶 哀 结 但 何 珥 摩 俄 拿 弥 鸿 哈 番 该 亚 玛; 太 可 路 约 徒 罗 林前 林后 加 弗 腓 西 帖前 帖后 提前 提后 多 门 来 雅 彼前 彼后 约一 约二 约三 犹 启 (the bundled CUV names are 约翰一书 etc., so 一 rather than 壹). Check them against a printed CUV list.
- **`ReadingContexts` (LibraryKit, slice 67).** The one owner of Reading, the study tabs, which is active, every place and when to save. `AppModel` creates it once the Bible has loaded, after the import, and carries it with the ready phase.
  - `page` is read-only outside it. `turnPage(to:)` and `open(_:verse:inReading:)` move the active context; `open(inReading: true)` goes to Reading first.
  - Every study tab change is one `Request`: select, pin, replace, close, close all, undo, expire an undo notice, move by a distance and move onto another tab. Pinning a chapter a tab already has goes to that tab. `movesReader(_:)` says beforehand whether the reader will move; `perform(_:)` does it and returns an `Outcome`: whether the reader moved, and the passing notice to show ("Pinned as a tab", or "Eight tabs are pinned"). Undo notices stay in `undo`.
  - `pinChoices(for:)` is what both menus draw from: pin, go to the tab that has it, or replace one; nil for a title page or a place the Bible lacks.
  - `target` is where the page must scroll. The page calls `arrived(at:)` once the scroll has taken effect; until then its `reportScroll(_:top:)` calls are ignored. The page reports the frames of the rows it has laid out (`ReaderRow`: a verse, or a paragraph block of several), and `ReadingContexts` picks the top row and, for a single-verse row, how far into it the reader is. A restore that is cancelled does not report arrival, so the target waits for the next page that shows it. Turning to another page drops the target.
  - `layoutChanged()` is called before the other layout appears, and targets the current verse at fraction 0.
  - `didMove` tells `AppModel` of a page turn, a context change or an opened passage. Any page change clears the definition and shows the chapter buttons; a search highlight ends on a context change or an opened passage.
- **App layer.** `AppModel.perform(_:)` is the one way to a request: if it moves the reader, it closes the definition and crossfades around it, and it shows the outcome's notice. The verse menu and Reading's hold menu draw the same `pinChoices(for:)` and share `ReplaceTabButtons`. The passage picker opens a chapter through `Reader.open(_:)`. `ReaderScrollPage` is the one scrolling page both layouts use: it records row frames, reports them, scrolls to the target (and to a saved offset within a verse) and to a word the lookup reveals. Scroll reports are not observed, so the strip does not redraw while reading.
- **Tests (LibraryKit).** `ReadingContextsTests` covers pinning and its limits, which requests move the reader and that `movesReader(_:)` agrees with the outcome, the notices, replace, close, close all and undo of each, undo across a switch, the order of switching, moves, unavailable places, abandoned targets, pin choices, the seeded Reading place, save timing with injected waits, and the unreadable store. `StudyTabsTests` covers the stored format and v1 seeding.

## Owner decisions (2026-11-21)

The owner accepted the design and every recommendation, with one change: a higher tab limit (eight) and a row that swipes sideways.

1. Reading stays as a permanent main context; tabs are not all equal as in Safari. Pinning never moves you.
2. Search results and saved verses open into Reading.
3. Pinning at the limit shows a Replace submenu with Undo.
4. Hold and drag pinned tabs to reorder; Reading stays fixed and keeps its hold menu. Move Left and Move Right remain VoiceOver actions.
5. Chip labels use Chinese short names (`罗 8`); menus show full Chinese and English names.
6. The strip does not hide on scroll.
7. Closing the active tab goes to Reading.
8. Limit eight, row scrolls sideways (see Why eight).
