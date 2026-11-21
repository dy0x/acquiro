# KJV text

`assets/data/kjv.txt` is Project Gutenberg eBook #10, *The King James Version of the Bible*
(release date 1 August 1989, most recently updated 29 October 2024), from
https://www.gutenberg.org/ebooks/10. The header says it may be copied, given away or re-used
under the Project Gutenberg License, which is kept in the file after the last verse.

The text is the Authorized Version of 1611 in its standard modern spelling. The Flutter app
lists it as "The Authorised Version, 1611. Public domain." (`lib/screens/more_screen.dart`). The
Swift app reads the same file and does not change it; `KJVParser` only extracts verses. It
differs from the Flutter parser in one place: it skips the `***` rule and the testament heading
after Malachi, which the Flutter parser appends to Malachi 4:6.

## The text is not GPL

The GPL in this repository does not cover `kjv.txt`. `assets/legal/kjv-gpl-2.0.txt` belongs to the
separate KJV *speech annotations* (the words of Jesus ranges in `lib/data/kjv_words_data.dart`),
derived from CrossWire's KJV module, which declares `DistributionLicense=GPL` with no version.
See [kjv-speech.md](kjv-speech.md). The annotations are data about the text and are not part of
the Swift app yet.

## The Swift app ships the KJV

Slice 30 bundles `kjv.txt` and makes it the default English version.

- Acknowledgements: `AboutKit.Acknowledgement.all` lists the KJV with the licence "Public domain
  in the United States", not just "Public domain", and names Project Gutenberg eBook #10 as the
  source. Its test requires an entry for every bundled text.
- Project Gutenberg's trademark rules apply to the name "Project Gutenberg", not to the text.
  The licence in the file says the mark may not be used if you charge for an eBook. Credit the
  source without using the mark as the app's branding.
- In the United Kingdom the Authorized Version is under Crown prerogative (letters patent),
  administered by Cambridge University Press; the speech notice
  (`assets/legal/kjv-speech-notice.txt`) also says the Crown holds those rights. The App Store
  ships to the UK by default, so the owner needs to decide, before release, whether to limit
  the KJV's availability there or seek permission.
- If the Swift app later adds red-letter words of Jesus for the KJV, the GPL consequences in
  [kjv-speech.md](kjv-speech.md) apply to the Swift app too: the corresponding source must ship
  with each binary, and the app's own licence needs an assessment. That is the owner's decision.
