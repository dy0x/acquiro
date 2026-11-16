# KJV speech data distribution

The user authorized GPL-marked CrossWire data on 2026-11-14. The extracted
annotations retain the upstream GPL declaration, copyright and attribution;
this document makes no determination or assertion about the app's overall
license. The source does not specify a GPL version; GPL v2 is supplied under
its section 9 option for a program with no specified version.

See `assets/legal/kjv-speech-notice.txt` and `kjv-gpl-2.0.txt`. Both are bundled
and registered in Flutter's license registry. `kjv-speech-source.zip` is also
bundled with every app binary, supplying corresponding source directly (GPL
v2 section 3(a)): original pinned XML, upstream configuration and README,
importer, reconciliation ledger, exact bundled input and generated Dart data.
Retain this archive, license and notices in redistributions. Rebuild the archive
when any of these inputs or generated data changes. Do not add restrictions on
recipients' GPL rights to this data. The app's license scope and distribution
channel requirements require their own assessment before release.

Regenerate from repository root with Python 3 (assertions enabled):

```
python3 tool/generate_kjv_words.py /path/to/kjv.osis.xml
dart format lib/data/kjv_words_data.dart
python3 tool/package_kjv_source.py /path/to/crosswire-kjv
```

The source commit is `d490be7e34762deb2c76cb2c1306d4808e27890d` and XML SHA-256
is `4bcbfe45722fca396adbeac9c81025bbb173cb1e30296da90864f0400cb0e3f5`.
The importer compares all 31,102 verses to a parser-equivalent reading of bundled
KJV. It pins the bundled file and full comparison digest: 6,904 verses differ
ignoring whitespace, including 40 speech verses. The 40 verses' exact edits are
listed in `tool/kjv_reconciliation.json`; replacements/deletions must have a
uniform speech state and insertions require matching adjacent states. No fuzzy
edit may cross a speech boundary. Other differences do not contribute ranges.
Notes, headings and alternate readings are excluded. Nested speech state survives
verse milestones. All 2,026 speech verses get ordered nonempty UTF-16 ranges,
with runtime exact-text guards. Bible text is never rewritten.
