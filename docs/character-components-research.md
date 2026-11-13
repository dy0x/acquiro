# Offline Chinese character components research

Research date: 2026-11-13. Scope: data for a learner looking up a Chinese character in Acquiro, with no network access. These are dataset and engineering assessments, not a legal opinion.

## Recommendation

Use Unicode Unihan for a first release showing a character's **dictionary radical**, if that alone meets the product goal. If the goal is to show the actual visible **components**, evaluate Make Me a Hanzi's `dictionary.txt` separately: it includes both radical and structural decomposition, but has LGPL-3.0-or-later licensing and incomplete or unknown decompositions. Confirm distribution obligations for the intended iOS app before shipping derived data. Neither dataset establishes reliable semantic or phonetic roles for every component. Do not describe a decomposition as a character's origin or meaning without separately sourced evidence.

## Candidate datasets

| Source | Useful data and coverage | License and limitations |
| --- | --- | --- |
| [Unicode Unihan](https://www.unicode.org/reports/tr38/tr38-41.html) and [CJKRadicals.txt](https://www.unicode.org/Public/18.0.0/ucd/CJKRadicals.txt) | `kRSUnicode` gives Kangxi radical number and residual stroke count for unified ideographs; CJKRadicals maps radical identifiers to radical and ideograph code points. The first value is the normative radical-stroke value, but multiple values and simplified forms are possible. This is a classification, not a decomposition or a claim of meaning. | [Unicode License V3](https://www.unicode.org/license.txt) permits use and redistribution subject to including its copyright and permission notice with copies or associated documentation. Pin the data version and retain its applicable notice. Unicode explains that radical selection and stroke counts can be ambiguous and font-dependent. |
| [Make Me a Hanzi](https://github.com/skishore/makemeahanzi) | Its author reports over 9,000 common simplified and traditional characters. Newline-delimited JSON has `character`, `radical`, and an IDS `decomposition`, plus optional etymology. A leading `？` means an invalid/unknown decomposition; `？` can also occur inside a partial one. Its radical is the Unicode primary radical. Coverage of the actual bundled Bible is not yet measured. | Its [COPYING](https://github.com/skishore/makemeahanzi/blob/master/COPYING) says `dictionary.txt` is LGPL-3.0-or-later. `graphics.txt` has a separate Arphic Public License; do not assume the dictionary license covers graphics. Assess exact obligations for extracted/modified data and iOS distribution. |
| [CJKVI IDS](https://github.com/cjkvi/cjkvi-ids) | Broad structural IDS data, with multiple regional glyph forms, non-ideographic components, unencoded placeholders and entity references. It is more complex to render and interpret than a curated learner-facing subset. | Its README says `ids.txt` derives from CHISE and follows its terms; most other data is GPLv2. Its exception names `ids-ext-cde.txt`, while the repository lists `ids-ext-cdef.txt`: do not assume the exception applies to that file without clarification. Assess compatibility before use. |

## Modeling and presentation

A radical is a dictionary indexing category; a component is a visually identifiable part. A character may contain several components and a component may appear in a variant form, so a radical code point need not literally match a visible substring of the character. Unihan explicitly notes that dictionary assignments can be arbitrary or disputed and glyphs can differ ([UAX #38, radical-stroke counts](https://www.unicode.org/reports/tr38/tr38-41.html#Radical_Stroke_Counts)). Show the source's radical as “Radical” and structural parts as “Components,” preserving uncertainty. Do not automatically label components as semantic or phonetic.

IDS is a prefix tree: an operator defines the spatial arrangement and its operands are components or nested arrangements. Parse Unicode scalar values rather than UTF-16 code units; retain the original character, structure, unknown placeholders and source provenance. Treat malformed, unsupported, recursive or missing records as unavailable rather than inventing parts. If exposing recursive expansion, impose a depth limit and detect cycles. Unicode's [IDS specification](https://www.unicode.org/versions/Unicode16.0.0/core-spec/chapter-18/) describes the syntax; use the syntax and version actually supported by the selected data. CJKVI explicitly notes structural ambiguity and region-specific forms in its README.

Load a small generated, versioned asset lazily through Flutter's bundled asset system; index by character for offline lookup. Keep component definitions separate from the existing word definition: a component may not be a standalone word and an ordinary dictionary gloss is not necessarily its role inside a character. Show a graceful unavailable state and avoid changing Bible text. Verify simplified and traditional characters independently rather than substituting variants automatically.

## Scope, verification, and estimates

These are rough engineering estimates, not measured dataset coverage or commitments:

- Radical-only proof of concept: roughly 1–2 engineering days for an importer, notice, lookup, minimal display and tests.
- Learner-facing components using an existing IDS source: roughly 3–6 days for parser, preprocessing, lookup UI, accessibility and tests, plus license review. Additional curated explanations, component links, or regional glyph corrections can add substantial work.
- Asset size and coverage must be measured before committing: compare distinct Han scalar values in each bundled Chinese Bible against the pinned dataset, report missing and partial decompositions, and measure both full and Bible-subset assets. A subset limits coverage for characters encountered through dictionary lookup; a full dataset costs more space. No compression or runtime performance figures have been established here.

Validate representative simple, nested and partial IDS records, alternate radicals, supplementary-plane characters, missing records and simplified/traditional pairs. Review a frequency-weighted sample of Bible characters with a Chinese-language expert; tests can establish parser behavior, not linguistic correctness. Confirm offline lookup on an iPhone and readability of uncommon component glyphs in the bundled fonts. Run the repository's Flutter dependency, analyzer and test checks for an implementation.
