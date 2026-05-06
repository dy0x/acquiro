# Acquiro — Claude Instructions

## Project overview
Acquiro is a minimalist Bible reader for language learners. Users can read the Chinese Union Version (CUV 1919) or the Latin Vulgate, with an English (KJV) translation toggle per verse and a tap-to-lookup dictionary (CC-CEDICT for Chinese, wty Yomitan for Latin). All data is local — no network calls at runtime.

Target platforms: iOS (current focus), Android, and desktop web (future). Flutter SDK, Dart.

---

## Architecture

### Navigation — GoRouter + StatefulShellRoute
`lib/app.dart` owns the router. Three branches via `StatefulShellRoute.indexedStack`:
- `/bible` → BookListScreen → ChapterGridScreen → VersePicker → ReaderScreen
- `/search` → SearchScreen
- `/more` → MoreScreen

`AppShell` (`lib/widgets/app_shell.dart`) wraps the `StatefulNavigationShell` and shows the bottom nav bar. The nav bar hides automatically when the path has 5+ segments starting with `/bible` (i.e. inside ReaderScreen).

### State — Riverpod
All providers live in `lib/data/preferences.dart` and `lib/data/saved_verses_provider.dart`. Key providers:
- `appThemeModeProvider` — `AppThemeMode` enum (system/light/sepia/dark/amoled)
- `targetLanguageProvider` — `TargetLanguage` (chineseCUV or latin)
- `nativeLanguageProvider` — `NativeLanguage` (English KJV)
- `readingModeProvider` — `ReadingMode` (verse/paragraph)
- `fontStyleProvider` — `ReaderFontStyle` (sans/serif)
- `fontSizeProvider` — `double` (14–32, step 2)
- `bibleRepositoryProvider` — `AsyncNotifierProvider<BibleRepository>`
- `segmentationServiceProvider` — lazy-loaded CC-CEDICT service (Chinese)
- `latinSegmentationServiceProvider` — lazy-loaded wty Yomitan service (Latin)
- `savedVersesProvider` — `NotifierProvider<SavedVersesNotifier, List<SavedVerse>>`

All preference providers persist across restarts via `shared_preferences` — initial values are injected as `ProviderScope` overrides in `main.dart`, and `_PrefsObserver` (a `ProviderObserver`) writes changes on `didUpdateProvider`.

### Theme — AppColors ThemeExtension
`lib/theme/app_theme.dart` defines `AppColors extends ThemeExtension<AppColors>` with 5 palettes (light, sepia, dark, amoled, system). Always read colors via `AppColors.of(context)`, never hardcode hex values in widgets. `buildTheme(AppThemeMode)` constructs the full `ThemeData`.

### Dictionary overlay — static facade
`WordDefinitionOverlay` in `lib/widgets/definition_overlay.dart` is a static class managing a single `OverlayEntry` + `ValueNotifier`. Call `show()`, `update()`, `hide()` — never construct it directly. `_DefinitionCard` is a private widget; use `definition_sheet.dart` for the full-screen sheet alternative.

### Word segmentation
`SegmentationService` in `lib/services/segmentation_service.dart` does greedy longest-match forward scan (max 6 chars) against the CC-CEDICT dictionary map. Results are cached per verse key (`"BookAbbr.Ch:V"`) in `_ReaderScreenState._segmentCache`.

`LatinSegmentationService` in `lib/data/latin_dictionary_repository.dart` does the same for Latin using the wty Yomitan dictionary. It also strips common enclitics (`-que`, `-ve`, `-ne`) and retries lookup on the stem if the full form is not found.

---

## Key files

| File | Role |
|---|---|
| `lib/app.dart` | Router config, `AcquiroApp` root widget |
| `lib/data/bible_repository.dart` | `BibleRepository` — loads + queries CUV, KJV, and Vulgate text; `search()` method |
| `lib/data/bible_parser.dart` | Parses CUVS.txt in `compute()` isolate |
| `lib/data/kjv_parser.dart` | Parses kjv.txt (multi-line verses, title→abbr map) |
| `lib/data/vulgate_parser.dart` | Parses vulgate.txt (TSV: `book\tchapter\tverse\ttext`) |
| `lib/data/dictionary_loader.dart` | Loads CC-CEDICT Yomitan JSON via `AssetManifest` |
| `lib/data/latin_dictionary_loader.dart` | Loads wty Yomitan Latin JSON via `AssetManifest` |
| `lib/data/latin_dictionary_repository.dart` | Latin dictionary lookup + enclitic stripping + segmentation |
| `lib/data/preferences.dart` | All user preference providers + language/theme enums; SharedPreferences persistence via `_PrefsObserver` |
| `lib/models/book.dart` | `Book`, `BookMeta`, `kBookMetadata` (66-entry list, source of truth for book names/order) |
| `lib/models/language.dart` | `TargetLanguage`, `NativeLanguage`, `ReadingMode` enums |
| `lib/screens/reader_screen.dart` | Main reader — `PageController` chapter swiping, cross-book navigation |
| `lib/widgets/tappable_chinese_text.dart` | `Text.rich` with long-press word lookup; hit detection via `RenderParagraph.getPositionForOffset` |
| `lib/widgets/paragraph_view.dart` | Same as above but renders entire chapter as one `Text.rich` block |
| `lib/widgets/verse_widget.dart` | Single verse row — verse number (long-press menu) + tappable text + translation toggle |
| `lib/widgets/settings_sheet.dart` | Bottom sheet for font size/style, reading mode, theme |
| `lib/widgets/definition_overlay.dart` | Floating dictionary popup (static facade) |

---

## Conventions

### Colors
Always use `AppColors.of(context)` — never `Theme.of(context).colorScheme` directly or hardcoded colors. The `AppColors` extension covers all semantic slots: `background`, `surface`, `text`, `muted`, `verseNumber`, `divider`, `highlight`, `border`.

### Fonts
Two families bundled as assets: `NotoSansSC` (default) and `NotoSerifSC` (serif mode). Always pass `fontFamily` explicitly to `TextStyle` for Chinese text — do not rely on the theme default. Read the active family from `fontStyleProvider`.

### Book metadata
`kBookMetadata` in `lib/models/book.dart` is the canonical source of book names, abbreviations, and OT/NT classification. Never hardcode book names or abbreviations elsewhere.

### Navigation
Always use `context.go()` or `context.push()` from `go_router` — never `Navigator.push`. Route paths must start with `/bible/book/` for the reader deep-link pattern.

### No comments
Don't add comments unless the why is genuinely non-obvious. Well-named identifiers are sufficient.

### No persistence yet
`savedVersesProvider` and all preference providers are in-memory. When adding persistence, use `shared_preferences` — the provider layer is already the right abstraction boundary.

---

## Data assets

| Asset | Size | Notes |
|---|---|---|
| `assets/data/CUVS.txt` | ~4.3 MB | Line format: `BookAbbr.Ch:V space-separated-chars` |
| `assets/data/kjv.txt` | ~4 MB | Book title headers + `Ch:V text` lines (multi-line verses) |
| `assets/data/vulgate.txt` | ~3 MB | TSV: `book\tchapter\tverse\ttext` (LukeSmithxyz/vul) |
| `assets/data/cedict_yomitan/` | ~12 MB | CC-CEDICT in Yomitan JSON format (~20 term_bank_*.json files) |
| `assets/data/latin_yomitan/` | ~5 MB | wty Latin dictionary in Yomitan JSON format |
| `assets/fonts/NotoSansSC-Regular.ttf` | ~2 MB | CJK subset |
| `assets/fonts/NotoSerifSC-Regular.ttf` | ~2 MB | CJK subset |

CUVS abbreviation format matches `kBookMetadata.abbr` exactly (e.g. `1Sam`, `Ps`, `1Thess`). The KJV parser uses a hardcoded title→abbr map in `kjv_parser.dart`.

---

## Things to avoid

- Don't add `google_fonts` — fonts are bundled for offline use
- Don't change `kBookMetadata` order — it is canonical Bible order and used for cross-book swipe navigation
- Don't use `Navigator 1.0` APIs — go_router only
- Don't add `kIsWeb` guards — this is a native iOS app
- Don't call `book.chapter(n)` without checking `n <= book.chapterCount` first — `chapter()` returns `const []` for out-of-bounds but callers should be defensive
- Don't show `_DefinitionCard` directly — use `WordDefinitionOverlay.show()` or `definition_sheet.dart`
