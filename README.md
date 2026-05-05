# Acquiro

A minimalist iOS Bible reader for language learners. Read scripture in Chinese (CUV 1919) with English (KJV) translation available per verse, and tap any Chinese character to look up its dictionary definition — all offline.

---

## Features

- **Chinese Union Version** (和合本 CUV 1919) — full 66 books, 31,101 verses
- **KJV English** toggle — tap any verse to reveal the English translation inline
- **Word lookup** — long-press any Chinese character to see pinyin + definitions from CC-CEDICT
- **Search** — full-text search across the entire Bible
- **Saved verses** — bookmark verses, accessible from the More tab
- **Five themes** — System, Light, Sepia, Dark, AMOLED
- **Two fonts** — NotoSans SC and NotoSerif SC
- **Paragraph mode** — read chapters as flowing text rather than numbered verses
- **Adjustable font size** — 14–32pt
- **Fully offline** — no network requests after install

---

## Tech stack

| | |
|---|---|
| Framework | Flutter (iOS · Android · Web) |
| State | Riverpod 2 |
| Navigation | go_router 14 |
| Dictionary | CC-CEDICT via Yomitan JSON format |
| Fonts | NotoSansSC + NotoSerifSC (bundled) |
| Bible text | CUVS.txt + kjv.txt (bundled assets) |

---

## Project structure

```
lib/
├── app.dart                    # GoRouter config, AcquiroApp root
├── main.dart                   # Entry point
├── data/
│   ├── bible_repository.dart   # In-memory Bible store + search
│   ├── bible_parser.dart       # Parses CUVS.txt in compute() isolate
│   ├── kjv_parser.dart         # Parses kjv.txt
│   ├── dictionary_loader.dart  # Loads CC-CEDICT Yomitan JSON
│   ├── dictionary_repository.dart
│   ├── preferences.dart        # All Riverpod state providers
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

**Dictionary** — extract to `assets/data/cedict_yomitan/`:
- Download `[Yomitan] CC-CEDICT` from [MarvNC/yomitan-dictionaries](https://github.com/MarvNC/yomitan-dictionaries)
- Extract the ZIP — place `index.json` and all `term_bank_*.json` files in the folder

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

---

## How word lookup works

1. On first load, `DictionaryLoader` reads all `term_bank_*.json` files via `AssetManifest` and builds a `Map<String, DictionaryEntry>` (~120k entries, ~12 MB in memory)
2. `SegmentationService` runs greedy longest-match (max 6 chars) forward scan over each verse
3. Results are cached per verse in `ReaderScreen._segmentCache`
4. Long-pressing a character uses `RenderParagraph.getPositionForOffset` to identify which segment was touched, then shows `WordDefinitionOverlay`

---

## Data sources & licences

| Source | Licence |
|---|---|
| 和合本圣经 CUV 1919 | Public domain |
| King James Version KJV 1611 | Public domain |
| CC-CEDICT | CC BY-SA 4.0 (MDBG) |
| NotoSansSC / NotoSerifSC | SIL Open Font Licence 1.1 |
