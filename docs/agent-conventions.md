# Agent conventions

## Reader interface

Use `AppColors.of(context)` for semantic widget colors. `colors.accent` marks what is tappable or selected (the passage title, EN, the selected word, active controls); selected fills use `accentWash` with an `accentLine` border, never a solid pill. Body text, verse numbers and English stay ink or muted. Each accent in `AppColors.accentFor` must keep 4.5:1 on every theme, which `test/accent_test.dart` checks. Chinese headwords and book titles use `CopybookCell`. Use the bundled Noto Sans SC and Noto Serif SC fonts for Chinese text, with the selected family from `fontStyleProvider`. Keep comments for explanations that the code cannot make clear.

The app is iPhone-first. Use Cupertino icons and adaptive or Cupertino controls rather than Material ones. Floating controls over scripture use `GlassIconButton`, which draws a UIKit button so it gets Liquid Glass on iOS 26; the native tab bar gets Liquid Glass from UIKit. Do not set `UIDesignRequiresCompatibility`, because it turns Liquid Glass off.

Use go_router for navigation. Reader deep links use the `/bible/book/` route pattern. Use the `WordDefinitionOverlay` facade for floating definitions or `definition_sheet.dart` for the full-screen sheet.

## Bible data

Use `kBookMetadata` as the source of book names, abbreviations, and canonical order. Preserve that order because chapter navigation depends on it. Check the chapter number against `book.chapterCount` before calling `book.chapter()`.

The app bundles its Bible texts and dictionaries. Keep the reader and bundled lookup usable offline. Do not add `google_fonts`; the app bundles its fonts.

## State and persistence

Riverpod manages application state. Preferences load from `SharedPreferences` in `main.dart` and persist through the preference observer. Saved verse references and original text persist through the preference observer, independently of the reading language. Study tabs use separate reader bookmark state. Search history (`searchHistoryProvider`) is global across languages, capped at 20, and is recorded on submit, on result tap, or after a query with results stays on screen for 1.5 seconds.
