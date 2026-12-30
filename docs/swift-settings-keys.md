# Swift preferences

Every preference lives in one record, `preferences.v1`, in the app's own UserDefaults
domain: the JSON encoding of `PreferenceChoices` in `SettingsKit`. `Preferences` owns it and
is the single source of truth. Feature models read `preferences.choices` and keep no copy.

Each field is optional. A missing field means the reader never chose it, which is different
from choosing the default: the AI switch is on by default with the on-device model only while
it has never been chosen, and the migration fills only fields that were never chosen. Defaults
live with each feature's view of the choices: `ReaderSettings(_:)`, `AISettings(_:)` and
`TranscriptSettings(_:)`.

| Field | Default (never chosen) | Flutter key filled from |
| --- | --- | --- |
| theme | system | themeMode (index system=0, light=1, sepia=2, dark=3, amoled=4) |
| accent | teal | accent (Flutter has only ink, plum, teal, umber, slate) |
| font | system | fontStyle (index sans=0, the Flutter default, serif=1) |
| textSize, englishTextSize | 20, 16 points, clamped 14...32 | fontSize, englishFontSize |
| readingMode | verse | readingMode (index verse=0, paragraph=1) |
| showEnglish, showPinyin, toneColoring | false | parallelMode, showPinyin, toneColoring |
| showDeuterocanon | true | none; Flutter had no Deuterocanon (#181). Hides it from the book list, passage picker and search; saved verses, study tabs and places in it still open |
| language | Chinese CUV | targetLang (index) |
| englishVersions, englishVersionOrder | KJV; all versions | englishBibleVersions (or the older englishBibleVersion index), englishBibleVersionOrder |
| blurTranslation, wordsOfJesus, readerGuidanceDismissed | false, off, false | same names (wordsOfJesusMode) |
| transcriptFontSize, transcriptEnglishFontSize | 20, 16 | same names |
| transcriptShowPinyin, transcriptToneColoring, transcriptShowTranslation | false | same names |
| transcriptTranslationMode | fast | same name |
| transcriptRecognitionMode | faster (`faster` or `moreAccurate`) | none; Flutter had no choice (#144) |
| aiProvider, openAiModel, deepSeekModel | apple, gpt-5.4-mini, deepseek-flash | same names |
| premiumEnabled | false, or on while never chosen and the on-device model can run | same name; never proof of purchase |
| mandarinVoiceID | the best installed voice | mandarinVoiceId |

Setting `choices.reader` records a choice only for the fields that change. The English
version shown is the first listed one this app ships (KJV or BSB); listed versions it does not
ship yet (ASV, Douay-Rheims) stay after the chosen one. Flutter offers only sans and serif,
mapped to NotoSansSC and NotoSerifSC; System is the Swift default. The app bundles the Noto
files and loads them by PostScript name (`ReaderFont.postScriptName(bold:)`); see
[licenses/noto-fonts.md](data-sources/noto-fonts.md).

A field that does not decode, such as an accent from a newer build, reads as never chosen and
is dropped at the next save. A record that does not decode at all is moved to
`preferences.v1.unreadable`, every field starts as never chosen, and the import status screen
says so. Reads never fail. A save that fails changes nothing and shows one message on the
settings screens until a later save succeeds.

Study tabs use `library.studyTabs.v2` (Codable `StudyTabs`): up to eight tabs
with stable UUIDs, their places, the active tab ID (nil means Reading), and
Reading's own place. `SeededStudyTabsStore` seeds it once from resolved records
in `library.studyTabs.v1`, preserving order and verse anchors with offset zero.
Reading initially has no place and is active; from there Reading's place lives only here.
The v1 import is never written. An existing v2 value, including an empty one, takes
precedence. A v2 value that cannot be read is never written: tabs work for that launch only.
