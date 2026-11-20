# Swift reader settings

SettingsKit uses unprefixed UserDefaults keys in the Swift app's own domain.
Flutter's iOS SharedPreferences stores the corresponding keys as `flutter.<key>`.
The bundle IDs differ, so these domains share no data. Migration is deferred;
the store deliberately does not interpret Flutter enum indexes.

| Swift key | Swift representation and default | Flutter key and representation |
| --- | --- | --- |
| themeMode | string system (default), light, sepia, dark, black | themeMode: index system=0, light=1, sepia=2, dark=3, amoled=4 |
| accent | string teal (default), ink, plum, umber, slate | accent: same names |
| fontStyle | string system (default), sans, serif | fontStyle: index sans=0 (Flutter default), serif=1 |
| readingMode | string verse (default), paragraph | readingMode: index verse=0, paragraph=1 |
| fontSize | number 20, clamped 14...32 | fontSize: double 20 |
| englishFontSize | number 16, clamped 14...32 | englishFontSize: double 16 |
| parallelMode | boolean false | parallelMode: boolean false (Show English) |
| showPinyin | boolean false | showPinyin: boolean false |
| toneColoring | boolean false | toneColoring: boolean false |
| readingPosition | dictionary bookAbbr + chapter; absent by default | No direct remembered-position key. readerBookmarks is a JSON string containing up to four bookAbbr/chapter/verse objects. |

Chinese CUV and English alongside are the Milestone 1 language scope; language
and English version selection are deferred. Flutter offers only sans and serif,
mapped to NotoSansSC and NotoSerifSC family identifiers. System is the new Swift
default; the app layer resolves it and bundles/maps the Noto fonts later.
Flutter has no persisted reader line-spacing preference. Its fixed layout
spacing is an app-layer concern.

ReadingPosition validates canonical abbreviations from kBookMetadata and chapter
bounds. It stores a chapter, not a verse, and does not implement bookmark tabs.
The reader slice must adapt it to BibleKit's reference type once available and
replace the temporary local chapter table. A missing/invalid position is nil;
the reader chooses its opening passage. System theme likewise has no fixed
palette: the app resolves light/dark appearance before requesting colours.
