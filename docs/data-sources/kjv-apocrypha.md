# KJV Apocrypha

`assets/data/kjv-apocrypha.txt` is the Apocrypha of the King James Version: the 14 books of the Deuterocanon in English. The app reads it after `kjv.txt` as the KJV's Deuterocanon (issue 178). With the BSB chosen, it fills in through the KJV fallback, tagged KJV. `kjv.txt` (Project Gutenberg #10, see [kjv-text.md](kjv-text.md)) has no Apocrypha and is unchanged.

The file uses the line format of `CUVS.txt` and `c1933s.txt` (`Tob.1:1 text`), with OSIS book codes, in KJV 1611 book order.

## Source

eBible.org's "King James Version + Apocrypha" (ID `eng-kjv`, abbreviation KJVD), in its VPL form: https://ebible.org/Scriptures/eng-kjv_vpl.zip, fetched on 30 December 2026. The zip's SHA-256 was `ada5db37d5fd3e6010d8c85fe60a4c88d52b19e2b0e67c082e5e31842df8ac17`; its about page is dated 15 November 2026. eBible's details page is https://ebible.org/find/details.php?id=eng-kjv and its copyright page is https://ebible.org/eng-kjv/copyright.htm.

`tool/import_kjv_apocrypha.py CACHE_DIR` regenerates the file. It keeps the zip in `CACHE_DIR`, so a rerun makes no request, and prints the zip's SHA-256. eBible updates its files, so a later download can differ; compare the hash with the one above.

## Licence

eBible's copyright page for this text says "Public Domain" and:

> Letters patent issued by King James with no expiration date means that to print this translation in the United Kingdom or import printed copies into the UK, you need permission. Currently, the Cambridge University Press, the Oxford University Press, and Collins have the exclusive right to print this Bible translation in the UK. This royal decree has no effect outside of the UK, where this work is firmly in the Public Domain.

and "You may copy the King James Version of the Holy Bible freely." It credits the text "courtesy of the Crosswire Bible Society and eBible.org".

Acknowledgements: `AboutKit.Acknowledgement.all` lists it as "King James Version Apocrypha", with the licence "Public domain in the United States", as for `kjv.txt`. The Crown's rights in the United Kingdom are the same open question as for `kjv.txt`; see [kjv-text.md](kjv-text.md).

## Edition

The text is **not the 1611 printing**. eBible describes it as "the King James Version or Authorized Version of the Holy Bible, using the standardized text of 1769, with Apocrypha/Deuterocanon": the Oxford standard text, in its modern spelling, the same edition family as `kjv.txt`. Its translation is the 1611 Apocrypha; its spelling and small corrections are 1769's. The app's About text calls it "the standardised text of 1769".

## What the import changes

It keeps the lines of the 14 books (`1ES`, `4ES`, `TOB`, `JDT`, `ESG`, `WIS`, `SIR`, `BAR`, `PRA`, `SUS`, `BEL`, `PRM`, `1MA`, `2MA`), renames the codes to the app's (`4ES` is 2 Esdras, `PRA` is the Song of the Three Children, `ESG` is the Rest of Esther) and writes them in KJV order. The verse text is not changed. It keeps eBible's 36 pairs of square brackets, which mostly mark supplied words, such as `[now]` in Wisdom 12:27; one encloses all of Sirach 1:7.

The text has 5,720 verses. The Letter of Jeremiah is Baruch 6, as in the 1611 printing. The Prayer of Manasses is one chapter. There is no prologue to Sirach, as VPL holds verses only.

The Rest of Esther keeps the KJV's numbering, 10:4 to 16:24. The app loads it under those numbers: `Library` builds the KJV with `Bible(verses:version:fillingLeadingChapters: true)`, which holds the Rest of Esther's chapters 1 to 9 empty, so KJV Rest of Esther 11:2 is an ordinary verse reference. The six sections of the 1933 Chinese map to it (issue 179).

## Pairing with the Chinese

The 1933 Chinese and the KJV number some chapters differently. [deuterocanon-versification.md](deuterocanon-versification.md) is the audit and the verse maps: in the chapters it lists, each Chinese verse shows the KJV verses that hold its text, or "unavailable" when there are none.
