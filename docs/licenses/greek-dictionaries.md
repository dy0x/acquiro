# Greek dictionaries

Primary definitions: STEP Bible TBESG (Translators Brief lexicon of Extended Strongs for Greek), based on work at Tyndale House, Cambridge.

Source: https://github.com/STEPBible/STEPBible-Data/tree/master/Lexicons
Attribution: STEP Bible, https://www.stepbible.org
License: Creative Commons Attribution 4.0 International, https://creativecommons.org/licenses/by/4.0/
Downloaded 2026-10-13. Source SHA256: 312f723d7b8ef263bbdfb0451c9b8057125804dfff390b6f8544cff2a84b57f4.

Changes: converted HTML formatting to plain text, retained gloss and full brief entry, normalized headword keys, omitted keys shared by multiple entries to avoid selecting an arbitrary sense. Regenerate with `python3 tool/build_step_greek_dictionary.py <downloaded-TBESG.txt> assets/data/greek_step_dictionary.json`.

The existing Kaikki/Wiktionary OT and NT indices remain separate fallback datasets. Their word-form entries also connect inflected forms to STEP headwords. Matching is by normalized spelling and is not a contextual morphological analysis; dictionary coverage does not imply every returned sense is correct for its verse.

Kaikki source: https://kaikki.org/dictionary/Ancient%20Greek/
Wiktionary source and contributor histories: https://en.wiktionary.org/
License: Creative Commons Attribution-ShareAlike 4.0 International, https://creativecommons.org/licenses/by-sa/4.0/
These adapted Kaikki dictionary indices retain CC BY-SA 4.0. Changes include filtering to Bible vocabulary, normalizing word forms, retaining selected definitions and romanizations, and compacting into JSON. STEP definitions remain separately stored under CC BY 4.0.
