# 1933 Chinese Deuterocanon

`assets/data/c1933s.txt` is 中华圣公会《次經全書》 (Chung Hua Sheng Kung Hui, Shanghai, 1933), in simplified script. Throop (都孟高) and 黃葉秋 translated it into 文言, and 雷海峰 revised it into Mandarin. The app reads it after `CUVS.txt` as the Chinese of the Deuterocanon (issue 177). It uses the same line format as `CUVS.txt`, with OSIS book codes.

## Source

The typed text comes from FHL (信望愛資訊中心), from the JSON API `https://bible.fhl.net/json/qsub.php` with version `c1933`, fetched on 30 December 2026. The scans are at https://archive.org/details/1933_20200517: the first edition (初版), from the East China Normal University library.

`tool/import_c1933.py CACHE_DIR` regenerates the file. It walks the API chapter by chapter and keeps each response in `CACHE_DIR`, so a rerun makes no requests. It needs `pip install opencc==1.4.2`. FHL refuses Python's default user agent, so the script sends curl's.

## Licence

FHL's copyright page (https://www.fhl.net/main/fhl/fhl8.html, section 7) says of this text: "本譯本的著作財產權保護期已屆滿，現屬公版（Public Domain）". FHL's platform footer also mentions the GNU Free Documentation License. These conflict: the GFDL cannot apply to a public-domain text, though it could cover FHL's own typing. Acquiro treats the text as public domain, as section 7 says. Issue 182 sends FHL a courtesy note before TestFlight; record the reply, or the lack of one, here.

Acknowledgements: `AboutKit.Acknowledgement.all` lists it as "次经全书 (1933)", public domain, crediting FHL for the typed text and for 1 Esdras 1. In the parallel layout and in search results, its verses are tagged `次经`, not `和合本` (`BookID.chineseTextTag`).

## What the import changes

The script makes these changes, and no others:

- **Script.** OpenCC `t2s` converts to simplified. It then replaces 52 variant forms OpenCC keeps with their standard characters, such as 拏→拿, 呌→叫, 牠→它, 郤→却 and the two Extension B forms of 着. The full list is `VARIANTS` in the script. 祇 (written for 只, but also a word of its own) and the rare 𫠐, 𪿫 and 𠡠 are kept as printed. Check on a phone that those three draw.
- **Spacing and brackets.** Whitespace is removed, and half-width brackets become full-width （）.
- **Merged verses.** Where the print joins verses, such as Sirach 24:5–8, FHL gives the later numbers the text `a`. These 26 verses are dropped, so the numbering jumps the way the print's does.
- **Readings from other manuscripts.** FHL adds 19 verses' worth of `（有古卷加：…）` to Sirach, in modern wording (上主, 她 for Wisdom) that may come from a translation still under copyright. The print has none of them: Sirach 1 goes from verse 4 to 6 to 8. They are removed, whether they fill a verse, span two verses (19:18–19, 22:7–8) or end one (3:18).
- **Typing errors.** `CORRECTIONS` in the script fixes FHL's errors found against the scans: Judith 1:2 把→在 and 1 Esdras 5:5 約撒達→約撒答.

## How the text differs from the KJV's Apocrypha

- **1 Esdras.** The print gives only what is not in the canonical books, with notes for the rest. FHL's chapter 1 (107 verses) is the parallel text from 2 Chronicles 35–36 and 2 Kings 23–24, which FHL supplied after the print's note. Chapter 2 is the note alone. Chapters 3 and 4 are the print's. Chapter 5 has verses 1–6, and its note gives the rest of chapter 5 and chapters 6–9 as references to Ezra and Nehemiah. The app shows five chapters.
- **Rest of Esther.** The print numbers its six sections 1–6, where the KJV has chapters 10:4–16:24. Each section's first verse begins with the print's note on where the section belongs.
- **Baruch.** The print has the Letter of Jeremiah as a separate book. The import makes it Baruch 6, as in the KJV.
- **Sirach.** 1:1 begins with the translator's prologue (希臘譯本原序), in brackets. The print has it on the page before chapter 1.
- **Verse numbers.** These differ from the KJV in places. 2 Esdras 7 has 140 verses because it includes the missing fragment. [deuterocanon-versification.md](deuterocanon-versification.md) lists the chapters that are not paired with the KJV by number and maps each of their verses to the KJV verses that hold it (issues 178 and 179).
- **Book order.** The print starts with 1 and 2 Maccabees. The app follows the KJV's order instead.

## Spot-check against the scans

On 30 December 2026, FHL's traditional text was compared with the scans character by character. "Opening page" means the first page of chapter 1. These were checked:

| Book | Verses checked | Result |
| --- | --- | --- |
| 1 Esdras | 4:61–63, all of 5 | 5:5 name corrected (約撒答). Notes as described above. |
| 2 Esdras | 1:1–8 | Matches |
| Tobit | 1:1–6 | Matches. At 1:2, FHL has 虜 where the print has 擄. |
| Judith | 1:1–6 | 1:2 corrected (在). |
| Rest of Esther | 1:1–8 and the contents page | Matches. FHL folds the section heading and the contents note into 1:1. |
| Wisdom | 1:1–8 | Matches |
| Sirach | 1:1–8 and the prologue | The 有古卷加 additions are not in the print; they are removed. |
| Baruch | 1:1–6 | Matches |
| Letter of Jeremiah (Baruch 6) | 14–27 | Matches |
| Song of the Three Children | 1–6 | Matches |
| Susanna | 1–7 | Matches. The print itself has 呌. |
| Bel and the Dragon | 1–7 | Matches. The heading reads 彼勒與大龍, matching the text's 彼勒; the contents page has 比勒. The app uses 彼勒与大龙. |
| Prayer of Manasses | all 15 verses | Matches. FHL adds a colon in verse 8 (如：亞伯拉罕). |
| 1 Maccabees | 1:1–7 | The text matches. The print starts verse 6 at 乃召集, but FHL puts it in verse 5. |
| 2 Maccabees | 1:1–6 | Matches |

The scan's OCR text (`_djvu.txt`) is unusable because the print is set vertically, so the comparison was by eye. Whole chapters were compared only for 1 Esdras 5 and the Prayer of Manasses. Comparing a full chapter of every other book is still open.
