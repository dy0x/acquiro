# BSB words of Jesus source investigation

Investigated 2026-11-14 against the bundled `assets/data/bsb.txt`.

Source: publisher release https://github.com/BSB-publishing/bsb2usfm/releases/tag/v5.19
Asset: https://github.com/BSB-publishing/bsb2usfm/releases/download/v5.19/BSB_usfm.zip
Downloaded archive SHA-256: `af25ba9717461b3196910c2192d38a097c9e3f3962ddae32ce7fba2046b6acf9`.
The release identifies the text as public domain.

## Result

The USFM contains explicit `\wj` / `\wj*` boundaries, including speech within mixed narration/speech verses (for example John 1:38). These are translation-specific annotations, not whole-verse labels. They provide no basis for annotating Chinese or other translations.

Implementation now reconciles the source against bundled text without modifying Bible text. Persistent Off (default), Red, and Blue options apply only to BSB English translations in the reader's verse/parallel translation rows. Chinese and other translations have no speech annotations. Paragraph mode has no English translation rows, so it has no coloring.

## Comparison

An exploratory local comparison removed footnotes and section/reference headings, removed inline formatting markers while retaining their text, retained paragraph continuation text, and compared speech-containing verses by book, chapter, and verse. Whitespace was collapsed for the initial comparison; the remaining differences were also compared with whitespace removed entirely. This was an investigation, not a production USFM parser or a validated annotation generator.

The comparison found 2,047 speech-containing verses: 1,991 matched after whitespace collapse, and 56 differed. Of those differences, nine remain even when all whitespace is ignored. All nine have two trailing right single quotation marks (`’’`) in the release that are absent from the bundled verse:

- Matthew 5:48
- Matthew 6:34
- Matthew 19:30
- Matthew 24:51
- John 13:38
- John 14:31
- John 15:27
- Revelation 1:20
- Revelation 2:29

Example, Matthew 5:48:

- Bundled: `Be perfect, therefore, as your heavenly Father is perfect.`
- Release: `\wj Be perfect, therefore, as your heavenly Father is perfect.’’\wj*`

The affected source verses were inspected directly in the downloaded USFM. Other differences include spacing around em dashes and inline formatting/footnote boundaries. Exact offsets must not be copied directly between these texts.

## Reproduction and validation

From the repository root, download the pinned archive above and run:

```sh
python3 tool/generate_bsb_words.py /path/to/BSB_usfm.zip
dart format lib/data/bsb_words_data.dart
flutter test test/words_of_jesus_test.dart
```

The generator verifies the archive hash, balanced speech markers, all 2,047 speech-containing verses, and exactly the nine documented trailing quote pairs. It removes those pairs only in its temporary source representation. It maps every non-whitespace character to bundled text and rejects every other difference. Whitespace is included in a speech span only when both adjacent non-whitespace characters are speech. Every range is validated against bundled verse length; all characters are checked to fit one UTF-16 code unit. Runtime annotations also require an exact verse text match and otherwise fail closed.

Generated data is bundled as Dart constants for offline use. Publisher v5.19 remains the authority for speech attribution, including any editorial interpretation it contains. The parser is intentionally specific to this hash-pinned release, not a general USFM importer. Regeneration must run with Python assertions enabled (no `-O`).

## Checks and limitations

Automated tests exhaustively validate generated verses/ranges, preference decoding, speech/search span composition, and AA 4.5:1 contrast against reader surfaces across light, sepia, dark, and AMOLED. iPhone visual checks, large text, VoiceOver, reader gestures, and restart persistence on device remain to be checked. No Chinese coverage is claimed. No Bible text was changed. No commits, pushes, or delegation were performed.

Implementation verification (2026-11-14): `flutter pub get` succeeded;
`flutter test` passed 211 tests; the final focused speech suite passed 9 tests
(including reader mode rendering, observer persistence, and fail-closed behavior).
`flutter analyze --no-pub` reported 69 informational lints and no warnings or
errors, predominantly the SDK's Material import deprecation across the project.
Regeneration followed by Dart formatting reproduced the generated file's SHA-256
exactly. `git diff --check` passed.
