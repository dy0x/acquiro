# Agent conventions

Historical Flutter reference. Commands and source paths below refer to `archive/flutter-build`. For current development use `swift/verify` and docs/swift-conventions.md. Existing unchecked device results remain historical, not passes.

## Reader interface

Use `AppColors.of(context)` for semantic widget colors. `colors.accent` marks what is tappable or selected (the passage title, EN, the selected word, active controls); selected fills use `accentWash` with an `accentLine` border, never a solid pill. Body text, verse numbers and English stay ink or muted. Each accent in `AppColors.accentFor` must keep 4.5:1 on every theme, which `test/accent_test.dart` checks. Chinese headwords and book titles use `CopybookCell`. Use the bundled Noto Sans SC and Noto Serif SC fonts for Chinese text, with the selected family from `fontStyleProvider`. Keep comments for explanations that the code cannot make clear.

The app is iPhone-first, with iOS 26 as the minimum ([ADR 0002](adr/0002-ios-26-minimum.md)), so do not add pre-iOS 26 fallbacks. Android stays a live target, so keep the non-iOS fallbacks. Use Cupertino icons and adaptive or Cupertino controls rather than Material ones. Import from `package:material_ui/material_ui.dart` and `package:cupertino_ui/cupertino_ui.dart`, not the deprecated `package:flutter/material.dart` and `cupertino.dart`. Floating controls over scripture use `GlassIconButton`, which draws a UIKit button so it gets Liquid Glass on iOS 26; the native tab bar gets Liquid Glass from UIKit. Do not set `UIDesignRequiresCompatibility`, because it turns Liquid Glass off.

Flutter stays the host and Liquid Glass comes through a Bridge ([ADR 0001](adr/0001-flutter-host-with-glass-bridge.md)). Use the terms in [GLOSSARY.md](../GLOSSARY.md): a Glass surface is drawn by iOS, a Flutter surface by Flutter. Flutter keeps routes, reading state and Bible logic; the bridge only presents controls and returns typed results. Do not fake glass with `BackdropFilter` where a Glass surface can do the job. The owner allows a Flutter-drawn glass look only for a surface with no native alternative that would fit the iOS style, and never for title or navigation bars; ask before adding one. Titles are inline and the same on every screen (no large titles). The slice order and open gates are in [liquid-glass-plan.md](liquid-glass-plan.md) and the top of `TODO.md`.

Flutter surfaces on iOS share `lib/widgets/platform_skin.dart`: `SkinGroup` and `SkinTile` (inset grouped rows for short settings-shaped lists and sheets, never for long lists like the book list; set `onSheet` inside a bottom sheet so the card stays visible), `SkinButton`, `SkinIconButton` and `SkinSpinner`. Each draws a stock Cupertino control on iOS and the Material one elsewhere. Reach for these before a Material `ListTile`, `TextButton` or `CircularProgressIndicator`.

Use go_router for navigation. Reader deep links use the `/bible/book/` route pattern. Use the `WordDefinitionOverlay` facade for floating definitions or `definition_sheet.dart` for the full-screen sheet.

## Bible data

Use `kBookMetadata` as the source of book names, abbreviations, and canonical order. Preserve that order because chapter navigation depends on it. Check the chapter number against `book.chapterCount` before calling `book.chapter()`.

The app bundles its Bible texts and dictionaries. Keep the reader and bundled lookup usable offline. Do not add `google_fonts`; the app bundles its fonts.

## State and persistence

Riverpod manages application state. Preferences load from `SharedPreferences` in `main.dart` and persist through the preference observer. Saved verse references and original text persist through the preference observer, independently of the reading language. Study tabs use separate reader bookmark state. Search history (`searchHistoryProvider`) is global across languages, capped at 20, and is recorded on submit, on result tap, or after a query with results stays on screen for 1.5 seconds.
