# Swift reader settings

SettingsKit uses unprefixed UserDefaults keys in the Swift app's own domain.
Flutter's iOS SharedPreferences stores the corresponding keys as `flutter.<key>`.
The Swift and Flutter Dev builds share `com.dyox.acquiro.dev` and its domain.
The current store does not import Flutter values or interpret enum indexes.
See [swift-migration.md](swift-migration.md) for the proposed migration contract.

| Swift key | Swift representation and default | Flutter key and representation |
| --- | --- | --- |
| themeMode | string system (default), light, sepia, dark, black | themeMode: index system=0, light=1, sepia=2, dark=3, amoled=4 |
| accent | string teal (default), ink, plum, umber, slate; Swift only: red, orange, gold, green, blue, indigo, violet, pink, rose, peach, butter, mint, sky, periwinkle, lavender, lilac. An unknown name reads as teal and is not rewritten | accent: same names (Flutter has only the first five) |
| fontStyle | string system (default), sans, serif | fontStyle: index sans=0 (Flutter default), serif=1 |
| readingMode | string verse (default), paragraph | readingMode: index verse=0, paragraph=1 |
| fontSize | number 20, clamped 14...32 | fontSize: double 20 |
| englishFontSize | number 16, clamped 14...32 | englishFontSize: double 16 |
| parallelMode | boolean false | parallelMode: boolean false (Show English) |
| showPinyin | boolean false | showPinyin: boolean false |
| toneColoring | boolean false | toneColoring: boolean false |
| readingPosition | dictionary bookAbbr + chapter; written by earlier Swift builds. A read-once seed for Reading's place; never written or deleted | No direct remembered-position key. readerBookmarks is a JSON string containing up to four bookAbbr/chapter/verse objects. |

Chinese CUV and English alongside are the Milestone 1 language scope; language
selection is deferred. The English version is chosen in reader settings and stored in the
extended settings (`settings.extended.v1`) under `englishBibleVersions`, the Flutter key and
shape (a list of version names, KJV by default). `EnglishVersionEditor` writes only that
entry, from a fresh read, and never writes a store it cannot read. The app shows one
version: the first listed that it ships (KJV or BSB). Listed versions it does not ship yet
(ASV, Douay-Rheims) stay in the list after the chosen one. Flutter offers only sans and serif,
mapped to NotoSansSC and NotoSerifSC family identifiers. System is the new Swift
default. The app bundles the Noto files and loads them by PostScript name
(`ReaderFont.postScriptName(bold:)`); see [licenses/noto-fonts.md](licenses/noto-fonts.md).
Flutter has no persisted reader line-spacing preference. Its fixed layout
spacing is an app-layer concern.

ReadingPosition holds a BibleKit `BookID` and a chapter within that book's canonical
range (`BookID.canonicalChapterCount`), and is stored under its Flutter abbreviation.
It stores a chapter, not a verse. `readingPositionSeed()` reads it at launch, after the
import; a missing or invalid position is nil. It only fills a Reading place that
`library.studyTabs.v2` lacks, and `ReaderSettings` does not hold it.
`save` writes only the keys whose stored value differs, so a key exists only once the
user has changed that setting. The migration counts an existing key as the user's own
choice; `saveEveryField` is for the migration's import alone and leaves `readingPosition` as it is. System theme has no fixed palette: the app
resolves light/dark appearance before requesting colours.

Study tabs use `library.studyTabs.v2` (Codable `StudyTabs`): up to eight tabs
with stable UUIDs, their places, the active tab ID (nil means Reading), and
Reading's own place. `SeededStudyTabsStore` seeds it once from resolved records
in `library.studyTabs.v1`, preserving order and verse anchors with offset zero.
Reading initially has no place and is active; `readingPosition`, if an earlier build left
one, then fills it. From there Reading's place lives only here. The v1 import is never
written. An existing v2 value, including an empty one, takes precedence. A v2 value that
cannot be read is never written: tabs work for that launch only.
