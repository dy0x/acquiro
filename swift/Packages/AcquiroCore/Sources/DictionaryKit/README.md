# Offline Chinese dictionary

`ChineseDictionary(indexURL:)` opens a generated SQLite file read-only. The actor
serializes access without unsafe Sendable declarations. Await `lookup(ChineseWord)`
for exact lookup, or `longestMatch(in:at:)` for the forward-segmented token containing
a UTF-16 tap offset. The match range includes trailing punctuation, matching the
Flutter reader; `entry.term` is the selected word. Unknown tokens return nil.
Queries validate nonempty ideographic text; segmentation also preserves unknown
Unicode scalars. No UI or network dependency is required.

`segments(in:)` cuts a whole verse into `LookupToken`s the way the Flutter reader does
(SegmentationService, then mergeLookupSegments): each token's `range` includes the
punctuation that follows it, and `wordRange` is the letters only, which is what a tap
must land on and what the reader highlights. `segmented(_:)` wraps the tokens in a
`SegmentedText` with per-character pinyin from each word's primary reading. Segmenting
a long verse with its pinyin took about 2.5 ms on the Mac in a debug build; the reader
does it on the actor, once per verse, and caches the result. `WordDefinition` turns an
entry into what the definition sheet shows: glosses (圣经 leads with its scriptural
sense in a Bible verse), headings for other readings and entries, and the frequency
line, all in the Flutter panel's wording.

`DictionaryEntry.senses` contains primary then alternatives, retaining source order,
secondary-entry promotion, deduplication, and override insertion. Frequencies retain
source labels, rank, list size, and display string in CUV-before-BLCU order.
`ChinesePinyin.syllables` returns tone-marked text and lexical tones (neutral = 5),
and `annotations` aligns these to Han characters using UTF-16 ranges. Unalignable
readings return nil or no annotations. Numbered readings are normalized to marked
pinyin; already marked readings are preserved. Tone sandhi is not applied.

## Generation

Run `python3 swift/scripts/build-dictionary.py` from any directory. Requires Python 3
with its standard sqlite3 module, available on this development Mac. No pip packages.
The script reads sorted Yomitan banks and frequency banks and the literal Dart
Bible overrides. Unsupported override syntax fails the build. Source assets are
never modified. The output and content-hash stamp live under ignored `swift/build`.
`swift/verify` and `scripts/build-local` generate before XcodeGen (so the resource
exists when the project is created); the Xcode pre-build phase refreshes it too.

SQLite v1 uses `user_version=1` and a `WITHOUT ROWID` table keyed by term, with a
compact JSON entry payload. SQLite provides mature indexed reads and lazy page
loading on both macOS and iOS without maintaining a custom binary/mmap parser.
A schema mismatch throws. Missing files never create an empty database. Generation
writes a sibling temporary file then replaces the output. Content hashes invalidate
on banks, titles, overrides, or generator changes. Sorted insertion and fixed page
size produce byte-identical databases on this host; cross-SQLite-version byte
identity is not promised. The runtime has no Dart or Python dependency.

## Evidence

Apple M2 arm64 Mac, Debug Swift package, 2026-11-20:

- 197,925 terms; 39,165,952 bytes (37.35 MiB).
- Full builds: 7.510 s and 6.859 s, including input hashing.
- Both independent outputs SHA-256:
  `d2db1219724f9e4200423de8600b81cbda9ac8b186b15f9e9d745fbb65efa760`.
- Initial host run: open 2.14 ms, first lookup 2.93 ms, 1,000 repeated lookups
  26.8 ms total (0.027 ms average), including actor calls and decoding.

These are host observations, not iPhone or cold-filesystem benchmarks. Construction
only opens SQLite and checks its version. Call it outside the main actor when
integrating the reader. Later slices must measure phone behaviour.

Tests build the real index once into a temporary directory per run. The committed
small JSON fixture is ground truth captured with a throwaway Dart script calling
`DictionaryLoader.buildIndex` on sorted real banks, including both frequency sources.
It covers simplified/traditional words, multiple readings, surname-only 仈,
Biblical overrides and missing 約翰福音. Genesis token expectations also came from
running `SegmentationService` in Dart. `dart-lookup.json` was captured the same way
for eight verses (tokens, word ranges, syllables, tones) and five words (the panel's
glosses, headings and frequency line). Dart splits 大能 as `dàn éng`; Swift matches it. Pinyin cases follow the Dart tone tests;
layout geometry and fonts remain the responsibility of later UI slices.

The reference exposes arbitrary strings as queries; Swift validates Han queries.
The reference annotations preserve numbered readings as labels; Swift converts
these to tone marks as required by this slice. Existing marked readings and tone
numbers match. No dictionary meanings or alternative readings are chosen by context.

## External sources

`ExternalSourceLink.links(for:query:)` builds the panel's "External sources" rows the way
`external_dictionary_links.dart` does: Pleco (`plecoapi://` with the MDBG page as fallback),
Wiktionary and MDBG for Chinese. It is keyed by `ExternalSourceLanguage` so Greek and Latin can
be added later. Queries are encoded like Dart's `Uri.encodeComponent`, which no stock
`CharacterSet` matches. `dart-study-links.json` holds Flutter's own output for 42 words
(punctuation, spaces, apostrophes, supplementary-plane and decomposed characters), captured by a
throwaway `flutter test`. Whether Pleco opens, and the MDBG fallback without it, is only provable
on a phone; `plecoapi` is in `LSApplicationQueriesSchemes` so `canOpenURL` can ask.

`ExternalSourceLink.opensInApp(_:)` is the gate in front of the app's Safari sheet: only `http` and
`https` addresses with a host (any letter case) go to `SFSafariViewController`, which raises an
exception for any other scheme. `plecoapi://` and everything else stay with the system's `open`.
