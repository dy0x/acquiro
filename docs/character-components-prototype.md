# Character components prototype

Select a word in the reader, open its definition panel and tap **Components**.
This free section loads a bundled asset lazily; no AI or network is used.
Each selected Han scalar is shown in order, including repeated characters.
Tap a component to see its bundled dictionary reading and definitions when available. The dictionary radical is marked on the matching component or shown separately. There are no semantic, phonetic or origin claims.
Unknown parts remain ？. Missing, unknown-only, unsupported and malformed
structures show unavailable. Records are never recursively expanded.

## Data and license

Make Me a Hanzi commit `bddc96d41bef78427ed0e034e9f7e31d71fd1b92`:
https://github.com/skishore/makemeahanzi/tree/bddc96d41bef78427ed0e034e9f7e31d71fd1b92

The complete unmodified dictionary source is bundled (2,570,140 bytes;
9,574 records), with upstream COPYING and LGPL/GPL license texts. Source,
commit and license text are accessible from More → Acknowledgements.
SHA-256: `744bb05d5b0742e9ee35c37791f94d56a173349b3367569e7ca11e510364d203`.
No graphics data is used. Dictionary data is LGPL-3.0-or-later;
app source licensing is unchanged. Review iOS distribution obligations before
shipping this prototype publicly, including users' ability to replace the data.

A scan of U+3400–U+9FFF in bundled CUVS.txt finds 3,058 distinct Han
characters: 17 absent from the source and 203 present with an unknown marker.
Parser rejection can additionally reduce availability. This measures source
coverage, not linguistic correctness. Traditional forms are looked up exactly,
without substitution. The full source supports dictionary selections beyond
Bible characters; a smaller generated asset is deferred for the prototype.

## Remaining checks

Run on an iPhone in airplane mode; inspect light/dark themes, large text,
scrolling and uncommon component glyphs in both bundled fonts. Have a Chinese
language expert review source accuracy. This environment has not established
on-device appearance or performance.
