# Popup inventory

Historical Flutter reference. Commands and source paths below refer to `archive/flutter-build`. For current development use `swift/verify` and docs/swift-conventions.md. Existing unchecked device results remain historical, not passes.

The ten native rows were converted in slice 6; line numbers below are from before it.

Every popup, menu, alert and dropdown under `lib/`, taken for slice 5 of [liquid-glass-plan.md](liquid-glass-plan.md). Slice 6 converts the native rows with `GlassPresenter` and `NativeMenuButton`; sheets are listed so nothing is missed.

| Site | Kind | Content | Verdict |
| --- | --- | --- | --- |
| `lib/screens/ai_api_screen.dart:67` | Dropdown (AI provider) | Simple choice | Native menu button |
| `lib/screens/ai_api_screen.dart:152` | Dropdown (model) | Simple choice | Native menu button |
| `lib/screens/listen_screen.dart:166` | Dropdown (transcription language) | Simple choice | Native menu button |
| `lib/widgets/word_audio_view.dart:284` | Dropdown (voice) | Simple choice | Native menu button |
| `lib/widgets/transcript_settings_sheet.dart:142` | Dropdown (translation mode), in a sheet | Simple choice | Native menu button; needs a bounded width in its list row |
| `lib/widgets/verse_widget.dart:140` | Cupertino action sheet (verse actions) | Simple choice | Native action sheet; the verse message loses its custom font and 4-line clamp |
| `lib/screens/search_screen.dart:518` | Cupertino action sheet (remove one search) | Simple choice | Native action sheet |
| `lib/screens/search_screen.dart:493` | Cupertino alert (clear recent searches) | Simple choice | Native alert |
| `lib/screens/listen_screen.dart:521` | Material alert (delete transcript) | Simple choice | Native alert; make Delete destructive |
| `lib/widgets/character_components_view.dart:154` | Material alert (component meaning) | Text only, one Close action | Native alert |
| `lib/screens/ai_api_screen.dart:213` | Material dialog (API key, model ID) | Text input | Stays Flutter: text field |
| `lib/widgets/settings_sheet.dart:232` | Material dialog (How to read) | Custom content | Stays Flutter: rich guidance widget |
| `lib/widgets/definition_panel.dart:1101` | Dialog (image viewer) | Custom content | Stays Flutter: image and source link |
| `lib/widgets/word_audio_view.dart:123` | Bottom sheet (voice list) | Simple choice | Native list sheet (iOS), Flutter on Android |
| `lib/screens/more_screen.dart:170` | Bottom sheet (saved verses) | Custom content | Native list sheet (iOS), Flutter on Android |
| `lib/screens/more_screen.dart:194` | Bottom sheet (acknowledgements) | Custom content | Native list sheet (iOS), Flutter on Android |
| `lib/widgets/settings_sheet.dart:11` | Bottom sheet (settings) | Custom content | Stays Flutter: medium sheet |
| `lib/widgets/transcript_settings_sheet.dart:14` | Bottom sheet (transcript settings) | Custom content | Stays Flutter: medium sheet |
| ~~`lib/widgets/grammar_sheet.dart:24`~~ | Bottom sheet (grammar) | Custom content | Deleted in slice 11: nothing opened it |
| `lib/widgets/definition_panel.dart:48` | Bottom sheet (definition panel) | Custom content | Stays Flutter: definition panel (ADR 0001) |
| `lib/widgets/definition_sheet.dart:11` | Bottom sheet (full definition) | Custom content | Stays Flutter: definition panel (ADR 0001) |
| `lib/app.dart:49` | `SheetPage` route (passage picker) | Custom content | Stays Flutter: picker with its own route |

Totals: 5 native menu buttons, 2 native action sheets, 3 native alerts, 3 native list sheets (slice 7), 3 dialogs staying Flutter, 6 sheets staying Flutter (5 since slice 11 deleted the unused grammar sheet). The plan expected 2 dialogs with custom content; the code has 3, because the image viewer was not counted. No `showMenu`, `PopupMenuButton`, `DropdownMenu` or `CupertinoContextMenu` sites exist.
