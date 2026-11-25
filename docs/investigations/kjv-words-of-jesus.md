# KJV speech annotations: implemented with GPL data

Investigated and implemented 2026-11-14. The user explicitly accepted GPL-marked
CrossWire data. The earlier permissive-license scope question is not used as a
basis for this import: annotations retain the GPL declaration. See
[distribution and regeneration](../data-sources/kjv-speech.md).

## Source examined

- Repository: https://gitlab.com/crosswire-bible-society/kjv
- Commit: `d490be7e34762deb2c76cb2c1306d4808e27890d`
- File: `kjv.osis.xml`
- SHA-256: `4bcbfe45722fca396adbeac9c81025bbb173cb1e30296da90864f0400cb0e3f5`
- Licensing explanation: https://wiki.crosswire.org/CrossWire_KJV#Copyright

The OSIS source contains `q who="Jesus"` elements delimiting speech within
verses (for example Matthew 3:15). It is technically a candidate for exact
ranges, rather than whole-verse coloring.

## Licensing decision and distribution

The source declares GPL without a version. Acquiro retains the copyright,
upstream configuration, attribution and GPL text, and bundles corresponding
source with each binary. This does not assert an overall application license.
See `assets/legal/kjv-speech-notice.txt` and the distribution document above.

## Implementation and verification

All 31,102 source verses were compared to bundled KJV. There are 6,904 differences
ignoring whitespace; 40 affect speech verses. Their exact spelling, punctuation
and capitalization edits are recorded in `tool/kjv_reconciliation.json`. Edits
must preserve uniform speech state; insertions require agreement on both sides.
The importer pins both inputs and the full comparison digest, rejects unexplained
changes, excludes notes/headings/alternate readings and preserves speech across
verse milestones. It produces validated UTF-16 ranges for 2,026 verses, with
runtime exact-text guards. No bundled Bible text is changed.

Both English reader layouts use the same annotation dispatch and persisted
Off/Red/Blue modes. Automated tests cover all ranges against `KjvParser`, mixed
narration/speech, changed-text rejection, both layouts, label offsets, preferences,
contrast and BSB regressions. Physical iPhone visual checks remain pending for
both layouts, all themes, large text, translation blur and search highlighting.
