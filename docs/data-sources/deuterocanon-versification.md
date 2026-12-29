# Deuterocanon versification audit

The reader pairs the Chinese with the English by verse number (`EnglishBibles.pairs`). This audit compares every Deuterocanon chapter of the 1933 Chinese (`assets/data/c1933s.txt`, see [c1933-text.md](c1933-text.md)) with the KJV Apocrypha (`assets/data/kjv-apocrypha.txt`, see [kjv-apocrypha.md](kjv-apocrypha.md)) and lists the chapters where pairing by number would put the wrong English under the Chinese. Those chapters are `EnglishBibles.divergentChapters` (`swift/Packages/AcquiroCore/Sources/BibleKit/DivergentChapters.swift`). Every verse in them shows the "unavailable" English line, whether the KJV is chosen or fills in for the BSB, they are left out of English search, and Copy and Share with English give no English for them. Issue 179 replaces the list with a hand-reviewed map from each Chinese verse to the KJV verses that hold its text.

Audited on 30 December 2026 for issue 178, against the files as committed with it.

## The rule

A chapter pairs by number only if each Chinese verse's English is the KJV verse with the same number and that verse holds the Chinese verse's text. The English may hold a little more than the Chinese, as Sirach 45:1 does (below), but not less, and never other text. A chapter fails if:

- **numbering**: the two texts do not have the same set of verse numbers, or
- **content**: they have the same numbers, but somewhere the text runs a verse off, or a verse is divided at another point, so that some Chinese verse's English is other text or lacks part of its text.

Recension differences are not versification. The 1933 translation follows other readings than the KJV in places, so a paired verse can differ in wording or detail while being the same verse. Those chapters stay paired.

## How it was checked

1. **Numbers, every chapter.** `tool/deuterocanon_versification.py` lists every chapter whose verse numbers differ, with the numbers only one text has (`--all` lists every chapter). Its output is below. 44 Chinese chapters differ; all are on the list. A test (`everyChapterWhoseVerseNumbersDifferIsNeverPairedByNumber` in `ReaderKitTests/DeuterocanonTests.swift`) recomputes this from the files and fails if a chapter numbered differently is missing from the list.
2. **Chapter ends, every chapter with the same numbers.** For each of the 124 chapters numbered alike, the first and last verse of the Chinese were read against the KJV by meaning.
3. **Shift search, every chapter with the same numbers.** Each Chinese verse was glossed word by word with the bundled CC-CEDICT and scored against the KJV verse of the same number and the verses either side. Every verse where a neighbour scored better was read in both texts, and so was every chapter whose verse lengths correlated poorly (Tobit 5, Sirach 14, 15, 51, Judith 16, Bel). This found the six content chapters below. The scorer was a throwaway; it is not in the repository.
4. **Chapter boundaries.** Where a chapter is missing its last KJV verse, or has one more than the KJV, the start of the next chapter was read in both texts.

What was not done: a verse-by-verse reading of every chapter numbered alike. Step 3 finds runs of shifted verses and most swaps, but a single verse divided at another point inside a long chapter could pass it. If one turns up, add the chapter to the list and to this page.

## Divergent chapters

### Numbered differently (44)

The output of `tool/deuterocanon_versification.py`. What was seen in each chapter follows the table.

| Chapter | Chinese | KJV | Only in the Chinese | Only in the KJV |
| --- | --- | --- | --- | --- |
| 1Esd 1 | 107 | 58 | 59–107 | – |
| 1Esd 2 | 1 | 30 | – | 2–30 |
| 1Esd 3 | 23 | 24 | – | 2 |
| 1Esd 4 | 62 | 63 | – | 52 |
| 1Esd 5 | 6 | 73 | – | 7–73 |
| 1Esd 6 | 0 | 34 | – | 1–34 |
| 1Esd 7 | 0 | 15 | – | 1–15 |
| 1Esd 8 | 0 | 96 | – | 1–96 |
| 1Esd 9 | 0 | 55 | – | 1–55 |
| 2Esd 7 | 140 | 70 | 71–140 | – |
| 2Esd 9 | 46 | 47 | – | 47 |
| 2Esd 14 | 47 | 48 | – | 3 |
| 2Esd 16 | 76 | 78 | – | 35, 48 |
| Tob 11 | 18 | 19 | – | 19 |
| Jdt 15 | 14 | 13 | 14 | – |
| AddEsth 1 | 17 | 0 | 1–17 | – |
| AddEsth 2 | 7 | 0 | 1–7 | – |
| AddEsth 3 | 30 | 0 | 1–30 | – |
| AddEsth 4 | 16 | 0 | 1–16 | – |
| AddEsth 5 | 24 | 0 | 1–24 | – |
| AddEsth 6 | 11 | 0 | 1–11 | – |
| AddEsth 10 | 0 | 10 | – | 4–13 |
| AddEsth 11 | 0 | 12 | – | 1–12 |
| AddEsth 12 | 0 | 6 | – | 1–6 |
| AddEsth 13 | 0 | 18 | – | 1–18 |
| AddEsth 14 | 0 | 19 | – | 1–19 |
| AddEsth 15 | 0 | 16 | – | 1–16 |
| AddEsth 16 | 0 | 24 | – | 1–24 |
| Sir 1 | 27 | 30 | – | 5, 7, 21 |
| Sir 3 | 30 | 31 | – | 19 |
| Sir 10 | 30 | 31 | 32 | 15, 21 |
| Sir 13 | 25 | 26 | – | 14 |
| Sir 17 | 27 | 32 | – | 5, 7, 16, 18, 21 |
| Sir 18 | 32 | 33 | – | 3 |
| Sir 19 | 26 | 30 | – | 3, 18–19, 21 |
| Sir 20 | 30 | 32 | – | 3, 32 |
| Sir 22 | 25 | 27 | – | 7–8 |
| Sir 23 | 26 | 28 | – | 1, 28 |
| Sir 24 | 29 | 34 | – | 6–8, 18, 24 |
| Sir 25 | 24 | 26 | – | 8, 12 |
| Sir 28 | 25 | 26 | – | 9 |
| Sir 37 | 30 | 31 | – | 21 |
| Sir 41 | 22 | 24 | – | 23–24 |
| Sir 43 | 32 | 33 | – | 7 |
| Sir 44 | 24 | 23 | 24 | – |
| Sir 47 | 24 | 25 | – | 25 |
| 1Macc 1 | 62 | 64 | – | 6, 64 |
| 1Macc 3 | 59 | 60 | – | 48 |
| 1Macc 4 | 59 | 61 | – | 4, 61 |
| 1Macc 6 | 61 | 63 | – | 23–24 |
| 1Macc 9 | 72 | 73 | – | 29 |
| 1Macc 10 | 88 | 89 | – | 26 |
| 1Macc 15 | 40 | 41 | – | 12 |
| 2Macc 1 | 35 | 36 | – | 21 |
| 2Macc 2 | 31 | 32 | – | 32 |

1 Esdras 6–9 and the Rest of Esther 10–16 are KJV-only: the 1933 Chinese has no such chapters, so nothing is paired there.

What the numbers mean:

- **1 Esdras 1** has the parallel text of 2 Chronicles 35–36 and 2 Kings 23–24, which FHL supplied after the print's note (107 verses against 58). Its 1:1 is the same Passover as the KJV's 1:1, but the chapters part ways later. **1 Esdras 2** is the print's note alone, as one verse; **5** stops at verse 6. **3 and 4** each join two KJV verses: Chinese 3:1 holds KJV 3:1–2, and 4:51 holds 4:51–52.
- **2 Esdras 7** has the missing fragment, verses 36–105 in modern editions, which the KJV lacks (140 verses against 70). **2 Esdras 9, 14, 16** join verses: 9:46 holds KJV 9:46–47, 14:2 holds 14:2–3, and 16:47 holds 16:47–48. In 16, the Chinese 34 is KJV 35, so the verses around it are a number off.
- **Tobit 11** has no verse 19.
- **Judith 15** has a verse 14, which is KJV 16:1. See Judith 16 below.
- **The Rest of Esther** is in six sections numbered 1–6, each opening with the print's note on where it belongs; the KJV numbers the same text 10:4–16:24 in another order. Section 1 (甲) is KJV 11:2–12:6, 2 (乙) 13:1–7, 3 (丙) 13:8–14:19, 4 (丁) 15:1–16, 5 (戊) 16:1–24, and 6 (己) 10:4–13 with 11:1. All six are on the list.
- **Sirach.** The print follows the shorter Greek text, and the KJV has verses from the longer one: Sirach 1 goes from verse 4 to 6 to 8. FHL added most of them as `（有古卷加：…）`, which the import removes (see [c1933-text.md](c1933-text.md)). Where the print joins verses, such as 24:5–8, FHL leaves the later numbers empty. So most of these chapters lack KJV verse numbers, and some Chinese verses hold two KJV verses: 25:7 holds 25:7–8, 28:8 holds 28:8–9, 37:20 holds 37:20–21, 43:6 holds 43:6–7, and 17:4 also holds the sense of 17:7. **Sirach 10** has a verse 32 the KJV lacks, and **44** has a verse 24, the first half of KJV 45:1.
- **1 Maccabees.** Verses joined: 3:47 holds KJV 3:47–48, 4:3 holds 4:3–4, 6:22 holds 6:22–24, 9:28 holds 9:28–29, 10:25 holds 10:25–26, and 15:11 holds 15:11–12. 1:5 also holds the start of KJV 1:6, as FHL types the print's verse 6 into 5 (see [c1933-text.md](c1933-text.md)), and the Chinese 1:63 is KJV 1:64. In 4, 4:60 also holds KJV 4:61.
- **2 Maccabees.** 1:20 holds KJV 1:20–21, and the Chinese 2:31 is KJV 2:32 ("Here then will we begin the story").

### Numbered alike, but the text does not line up (6)

- **Judith 16.** Chinese 15:14 is KJV 16:1, so Chinese 16:1–7 are KJV 16:2–8 (16:1 "犹滴唱歌说：你们当击鼓…" is KJV 16:2 "Begin unto my God with timbrels"), and 16:8 is the second half of KJV 16:8. They line up again at 16:9 (sandals). Found by the shift search.
- **Sirach 21.** 21:20 and 21:21 are KJV 21:21 and 21:20: Chinese 20 is "智慧人看教训如金首饰" (KJV 21 "Learning is unto a wise man as an ornament of gold") and 21 is the fool's laughter (KJV 20).
- **Sirach 42.** 42:1 begins with KJV 41:23–24 ("重述你所听的传言、泄漏秘密…": "Or of iterating and speaking again that which thou hast heard"), then KJV 42:1. Under the KJV's 42:1 alone, the Chinese verse would lack its first half. (Sirach 41 is already on the list for its numbering, and 41:20–22 divide the KJV's 20–22 differently too.)
- **Bel and the Dragon.** 31 and 32 are KJV 32 and 31 (the den with seven lions; casting Daniel in), and 11–13 tell the setting of the food and the sealing of the door differently from the KJV's 11–13.
- **Prayer of Manasses.** 3–5 divide KJV 3–5 at other points: Chinese 3 is the first half of KJV 3, 4 its second half ("关闭了深渊…" "shut up the deep"), and 5 is KJV 4–5. 1–2 and 6–15 line up.
- **1 Maccabees 13.** 45 also holds the plea of KJV 46, 46 is the first half of KJV 47 (Simon spares them), and 47 the rest of it. They line up again at 48.

## Reviewed and kept

These were looked at and pair by number:

- **Tobit 1, 4, 5, 8, 10, 14.** The Chinese follows a longer text than the KJV in places (1:21 says forty days where the KJV has five and fifty; 5:3 and 14:1 differ in detail), but the verses line up.
- **Sirach.** Many verses read differently from the KJV (5:1, 32:22, 40:30), but line up. **45:1** in the KJV holds the Chinese 44:24 and 45:1 together; the Chinese 45:1 is all in it, so 45 stays paired.
- **2 Esdras 3, 11**, **Wisdom 4, 6, 13, 14**, **Sirach 5, 8, 9, 11, 12, 15, 27, 30, 32, 34, 35, 39, 46**, **Susanna**, **Song of the Three Children**, **1 Maccabees 2, 5, 12, 14, 16**, **2 Maccabees 7, 9, 13**: verses the shift search flagged, read and found to line up.
- The chapters after a chapter missing its last verse (2 Esdras 10, Tobit 12, Sirach 48, 1 Maccabees 2 and 5, 2 Maccabees 3) start on the same text as the KJV.
