# Acquiro

A minimalist iOS Bible reader for language learners. Read scripture in Chinese (CUV 1919) or Latin (Vulgate), with English (KJV) translation available per verse and tap-to-lookup dictionary definitions — all offline.

---

## Features

- **Chinese Union Version** (和合本 CUV 1919) — full 66 books, 31,101 verses
- **Latin Vulgate** (Biblia Sacra Vulgata) — full 66 books *(beta)*
- **KJV English** toggle — tap any verse to reveal the English translation inline
- **Word lookup** — long-press any word to see definitions (CC-CEDICT for Chinese, wty Yomitan for Latin)
- **Search** — full-text search across the entire Bible
- **Saved verses** — bookmark verses, accessible from the More tab
- **Five themes** — System, Light, Sepia, Dark, AMOLED
- **Two fonts** — NotoSans SC and NotoSerif SC
- **Paragraph mode** — read chapters as flowing text rather than numbered verses
- **Adjustable font size** — 14–32pt
- **Persistent settings** — theme, font, language, and reading mode saved across restarts
- **Fully offline** — no network requests after install

---

## Tech stack

| | |
|---|---|
| Framework | Flutter (iOS · Android · Web) |
| State | Riverpod 2 |
| Navigation | go_router 14 |
| Dictionary | CC-CEDICT (Chinese) + wty Yomitan (Latin), both in Yomitan JSON format |
| Fonts | NotoSansSC + NotoSerifSC (bundled) |
| Bible text | CUVS.txt + kjv.txt + vulgate.txt (bundled assets) |
| Persistence | shared_preferences |

---

## Project structure

```
lib/
├── app.dart                    # GoRouter config, AcquiroApp root
├── main.dart                   # Entry point
├── data/
│   ├── bible_repository.dart        # In-memory Bible store + search (CUV, KJV, Vulgate)
│   ├── bible_parser.dart            # Parses CUVS.txt in compute() isolate
│   ├── kjv_parser.dart              # Parses kjv.txt
│   ├── vulgate_parser.dart          # Parses vulgate.txt (TSV)
│   ├── dictionary_loader.dart       # Loads CC-CEDICT Yomitan JSON
│   ├── dictionary_repository.dart
│   ├── latin_dictionary_loader.dart # Loads wty Latin Yomitan JSON
│   ├── latin_dictionary_repository.dart  # Latin lookup + enclitic stripping
│   ├── preferences.dart             # All Riverpod state providers + SharedPreferences persistence
│   └── saved_verses_provider.dart
├── models/
│   ├── book.dart               # Book model + kBookMetadata (66 entries)
│   ├── verse.dart
│   ├── dictionary_entry.dart
│   ├── language.dart           # TargetLanguage, NativeLanguage, ReadingMode enums
│   └── saved_verse.dart
├── screens/
│   ├── book_list_screen.dart
│   ├── chapter_grid_screen.dart
│   ├── verse_picker_screen.dart
│   ├── reader_screen.dart
│   ├── search_screen.dart
│   └── more_screen.dart
├── services/
│   └── segmentation_service.dart  # Greedy longest-match Chinese word segmentation
├── theme/
│   └── app_theme.dart          # AppColors ThemeExtension + 5 palettes
└── widgets/
    ├── app_shell.dart          # Bottom nav shell (StatefulShellRoute wrapper)
    ├── verse_widget.dart       # Single verse row
    ├── tappable_chinese_text.dart  # Long-press word lookup (verse mode)
    ├── paragraph_view.dart     # Long-press word lookup (paragraph mode)
    ├── definition_overlay.dart # Floating dictionary card (static facade)
    ├── definition_sheet.dart
    ├── settings_sheet.dart     # Font/theme/reading mode settings
    └── loading_screen.dart
```

---

## Getting started

### Prerequisites
- Flutter SDK (stable channel)
- Xcode + iOS Simulator or device

### Assets required (not in repo)
The following large files must be obtained separately:

**Bible text** — place in `assets/data/`:
- `CUVS.txt` — Chinese Union Version Simplified (~4.3 MB)
- `kjv.txt` — King James Version (~4 MB)
- `vulgate.txt` — Latin Vulgate TSV (~3 MB) from [LukeSmithxyz/vul](https://github.com/LukeSmithxyz/vul)

**Chinese dictionary** — extract to `assets/data/cedict_yomitan/`:
- Download `[Yomitan] CC-CEDICT` from [MarvNC/yomitan-dictionaries](https://github.com/MarvNC/yomitan-dictionaries)
- Extract the ZIP — place `index.json` and all `term_bank_*.json` files in the folder

**Latin dictionary** — extract to `assets/data/latin_yomitan/`:
- Download the wty Latin dictionary in Yomitan JSON format
- Place `index.json` and all `term_bank_*.json` files in the folder

**Fonts** — place in `assets/fonts/`:
- `NotoSansSC-Regular.ttf` + `NotoSansSC-Bold.ttf`
- `NotoSerifSC-Regular.ttf` + `NotoSerifSC-Bold.ttf`
- Download from [Google Fonts — Noto Sans SC](https://fonts.google.com/noto/specimen/Noto+Sans+SC)

### Run

```bash
flutter pub get
flutter run
```

### Test

```bash
flutter test
```

### Pull and test on iPhone

Keep a clone on your Mac for iOS builds. After pushing changes to GitHub from
your server, connect and unlock your iPhone, then run:

```bash
./tool/run_iphone.sh
```

The script pulls the current branch from `origin` with a fast-forward merge,
installs Flutter dependencies, and runs a release build on
`00008150-000C09C92693401C`. It stops if there are local changes or the branches
have diverged. Use `git switch master` first to test changes on master.

To target another phone, find its ID with `flutter devices`, then run:

```bash
./tool/run_iphone.sh YOUR_DEVICE_ID
```

You can also set `IPHONE_DEVICE_ID` in your shell. The Mac needs Flutter, Xcode,
and signing configured for the app; the server only needs to push the source
changes to GitHub.

---

## How word lookup works

**Chinese:**
1. `DictionaryLoader` reads all `term_bank_*.json` from `cedict_yomitan/` via `AssetManifest`, building a `Map<String, DictionaryEntry>` (~120k entries)
2. `SegmentationService` runs greedy longest-match (max 6 chars) forward scan over each verse
3. Results are cached per verse in `ReaderScreen._segmentCache`
4. Long-pressing uses `RenderParagraph.getPositionForOffset` to find the touched segment, then shows `WordDefinitionOverlay`

**Latin:**
1. `LatinDictionaryLoader` reads `term_bank_*.json` from `latin_yomitan/` the same way
2. `LatinSegmentationService` splits on whitespace and looks up each token; if not found, strips common enclitics (`-que`, `-ve`, `-ne`) and retries
3. Same overlay and caching as Chinese

---

## Data sources & licences

| Source | Licence |
|---|---|
| 和合本圣经 CUV 1919 | Public domain |
| King James Version KJV 1611 | Public domain |
| Biblia Sacra Vulgata (LukeSmithxyz/vul) | Public domain |
| CC-CEDICT | CC BY-SA 4.0 (MDBG) |
| wty Latin Yomitan dictionary | See source licence |
| NotoSansSC / NotoSerifSC | SIL Open Font Licence 1.1 |
