# BibleKit fixtures

`dart-kjv-truth.json` is produced by the Flutter app's own parser, never by Swift. A throwaway
Dart program (not committed) called `KjvParser.parse` from `lib/data/kjv_parser.dart` on
`assets/data/kjv.txt`, sorted the verses the way `BibleRepository._assembleBooks` does, and wrote:

- `total`, `verseCounts` (per book) and `chapterVerseCounts` (per chapter): counts for every verse.
- `sha256`: SHA-256 of every verse as `<book>\t<chapter>\t<verse>\t<text>\n` in canonical order, so
  all 31,102 verses are checked, not only the sample.
- `sample`: 684 verses with the Dart text: every 60th verse in canonical order, the first and last
  verse of each book, the five longest verses, every ninth verse that has parentheses, and verses
  the parser treats specially.

The Dart text of Malachi 4:6 ends with a stray `*** The New Testament of the King James Bible`.
`KJVParser` skips that heading, so the tests expect the Dart text minus that suffix for that one
verse and nothing else. The fixture is left as Dart produced it.

Regenerate it only when `kjv.txt` or `kjv_parser.dart` changes, from the Dart output.
