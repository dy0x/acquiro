# Deuterocanon versification audit

The reader pairs the Chinese with the English by verse number (`EnglishBibles.line`). This audit compares every Deuterocanon chapter of the 1933 Chinese (`assets/data/c1933s.txt`, see [c1933-text.md](c1933-text.md)) with the KJV Apocrypha (`assets/data/kjv-apocrypha.txt`, see [kjv-apocrypha.md](kjv-apocrypha.md)) and lists the chapters where pairing by number would put the wrong English under the Chinese. Those chapters are `EnglishBibles.divergentChapters` (`swift/Packages/AcquiroCore/Sources/BibleKit/DivergentChapters.swift`), each with a hand-reviewed map from its Chinese verses to the KJV verses that hold the same text ([the maps](#the-verse-maps), issue 179).

The chapter list was audited on 30 December 2026 for issue 178; the maps were made and reviewed the same day for issue 179, against the files as committed with them.

## The rule

A chapter pairs by number only if each Chinese verse's English is the KJV verse with the same number and that verse holds the Chinese verse's text. The English may hold a little more than the Chinese, as Sirach 45:1 does (below), but not less, and never other text. A chapter fails if:

- **numbering**: the two texts do not have the same set of verse numbers, or
- **content**: they have the same numbers, but somewhere the text runs a verse off, or a verse is divided at another point, so that some Chinese verse's English is other text or lacks part of its text.

Recension differences are not versification. The 1933 translation follows other readings than the KJV in places, so a paired verse can differ in wording or detail while being the same verse. Those chapters stay paired.

## How it was checked

1. **Numbers, every chapter.** `tool/deuterocanon_versification.py` lists every chapter whose verse numbers differ, with the numbers only one text has (`--all` lists every chapter). Its output is below. 44 Chinese chapters differ; all are on the list. A test (`everyChineseVerseOfADivergentChapterIsMappedOrMarkedUnavailable` in `ReaderKitTests/DeuterocanonTests.swift`) recomputes this from the files and fails if a chapter numbered differently is missing from the list.
2. **Chapter ends, every chapter with the same numbers.** For each of the 124 chapters numbered alike, the first and last verse of the Chinese were read against the KJV by meaning.
3. **Shift search, every chapter with the same numbers.** Each Chinese verse was glossed word by word with the bundled CC-CEDICT and scored against the KJV verse of the same number and the verses either side. Every verse where a neighbour scored better was read in both texts, and so was every chapter whose verse lengths correlated poorly (Tobit 5, Sirach 14, 15, 51, Judith 16, Bel). This found the six content chapters below. The scorer was a throwaway; it is not in the repository.
4. **Chapter boundaries.** Where a chapter is missing its last KJV verse, or has one more than the KJV, the start of the next chapter was read in both texts.

What was not done: a verse-by-verse reading of every chapter numbered alike. Step 3 finds runs of shifted verses and most swaps, but a single verse divided at another point inside a long chapter could pass it. If one turns up, add the chapter, with its map, to the list and to this page.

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

## The verse maps

Each chapter on the list has a map (`DivergentChapter.map`). A Chinese verse the map names shows the KJV verses it gives, joined, or "unavailable" when it gives none; a verse it does not name pairs with the KJV verse of the same number. A map can name verses in another chapter of the same book (Judith 15:14 is KJV 16:1) and a span across chapters (Sirach 42:1 is KJV 41:23 to 42:1). The grammar is in `DivergentChapter.init`.

### How the maps were made

1. A throwaway aligner (the CC-CEDICT scorer above, run as a dynamic-programming alignment of each Chinese chapter against the KJV chapter and a few verses either side) proposed where verses join, split or shift.
2. Every proposal, and every verse number one text lacks, was read in both texts, in full where verses join or split. The aligner was often wrong (it kept Judith 16:7 on KJV 16:7, and missed most joined verses), so nothing it proposed went in unread. 1 Esdras 1, the Rest of Esther, Bel, the Prayer of Manasses and Judith 16 were read verse by verse.
3. With the maps in place, the scorer compared each mapped Chinese verse with the KJV verse before and after its span. One verse scored a neighbour higher (2 Esdras 7:28), and reading it showed the map was right.
4. `tool/deuterocanon_versification.py --show BOOK CHAPTER` prints each Chinese verse over the English it now shows, for review; `--maps` counts them. Both read the maps from the Swift source and fail if a map names a KJV verse the file lacks.

The test `everyChineseVerseOfADivergentChapterIsMappedOrMarkedUnavailable` checks that every Chinese verse of a mapped chapter is either named by the map or has a KJV verse of its number, that every KJV verse a map names exists, and that a map names no verse the Chinese lacks.

### What the maps give

In the 50 chapters, 1,828 Chinese verses: 1,461 pair by number, 239 show other KJV verses (`EnglishLine.isRenumbered`), and 128 show "unavailable". A renumbered line puts each KJV verse's chapter and verse before its text ("16:2 And Judith said, Begin unto my God with timbrels…"), so the reader can see which verses they are.

The 128 with no KJV verse: 1 Esdras 1:11 (2 Chronicles 35:11, which 1 Esdras leaves out), 1:51–74 and 1:78–107 (the 2 Kings 23–24 parallel, see below), 1 Esdras 2:1 (the print's note), 2 Esdras 7:36–105 (the missing fragment), and Bel 12–13.

### Per chapter

Only verses the maps name are listed; the rest pair by number.

- **1 Esdras 1**, checked verse by verse. Chinese 1–48 are 2 Chronicles 35:1–36:21 and line up with KJV 1:1–58, which follows Chronicles closely but divides it differently: 3 is KJV 3–4, 4 is 4–5 (5 also 5), 12 is 11, 13 is 12–13, 14 is 13–14, 15 is 15–16, 16 is 17–18, 17 is 19, 18 is 20–21, 19 is 22; Josiah's death, 20–25, is KJV 25–32 (21 is 26–27, 22 is 28–29, 24 is 31–32); 26 and 27 are both KJV 33; the kings after him, 28–48, are KJV 34–58, with joins at 30 (35–36), 31 (37–38), 35 (42–43), 36 (43–44), 37 (45–46), 43 (51–52), 44 (52–53), 46 (55–56), 47 (56–57) and 48 (57–58). 11 (the Levites kill the passover, 2 Chronicles 35:11) has no verse in 1 Esdras. 49–50, Cyrus's decree (2 Chronicles 36:22–23), are KJV 2:1–2 and 2:3–5. 51–107 are 2 Kings 23–24, which FHL added after the print's note and which repeats the same events from Kings. They are unavailable, except 75–77 (2 Kings 23:25–27: no king like Josiah; the Lord's anger for Manasseh), which are KJV 1:23–24, the verses 1 Esdras adds where Kings has them. **Unsure:** 75 → 1:23 and 76–77 → 1:24 are paraphrases rather than the same wording; 26 and 27 both show KJV 33, which holds both.
- **1 Esdras 2**: the print's note, unavailable. **3**: 1 is KJV 1–2. **4**: 51 is KJV 51–52. **5**: 1–6 pair by number; 6 ends with the print's note.
- **2 Esdras 7**: 36–105 unavailable; 106–140 are KJV 36–70. **9**: 46 is KJV 46–47. **14**: 2 is KJV 2–3. **16**: 30 is KJV 30–31, 31–34 are KJV 32–35, 47 is KJV 47–48. **Unsure:** none.
- **Tobit 11**: pairs by number; KJV 19 (the wedding kept seven days) has no Chinese verse.
- **Judith 15–16**: 15:14 is KJV 16:1; 16:1–6 are KJV 16:2–7; 16:7 and 16:8 are both KJV 16:8 (the Chinese divides it); 9 on pair by number.
- **Rest of Esther**: section 1 is KJV 11:2–12:6 (1–11 are 11:2–12, 12–17 are 12:1–6); 2 is 13:1–7; 3 is 13:8–14:19 (1–11 are 13:8–18, 12–30 are 14:1–19); 4 is 15:1–16, except 11 ("请你亲近我", come near) is 15:10 and 12 is 15:11–12; 5 is 16:1–24; 6 is 10:4–13 with 11:1 as its 11.
- **Sirach.** 1, 3, 13, 18, 20 and 23 pair by number: the KJV verses the print lacks (1:5, 7, 21; 3:19; 13:14; 18:3; 20:3, 32; 23:1, 28) are from the longer Greek text and are not in the Chinese at all. The rest join or swap: 10:16 is KJV 15–16 and 10:32 the second half of KJV 31; 17:4 is KJV 4 and 7 (17:5, 16, 18, 21 are not in the Chinese); 19:2 is KJV 2–3 (19:18–19, 21 not in the Chinese); 21:20 and 21 are KJV 21 and 20; 22:9–10 are KJV 7–8 (22:9–10, children living honestly, not in the Chinese); 24:5 is KJV 5–8 (24:18, 24 not in the Chinese); 25:7 is KJV 7–8 (25:12 not in the Chinese); 28:8 is KJV 8–9; 37:20 is KJV 20–21; 41:20 is KJV 21 and 41:21 is KJV 20–21; 42:1 is KJV 41:23–42:1; 43:6 is KJV 6–7; 44:24 is KJV 45:1 (whose first half it is; the Chinese 45:1 also pairs with KJV 45:1); 47:24 is KJV 24–25. **Unsure:** 17:4 → 4 and 7 (the Chinese adds 7's clause to 4); 41:20–21, where the Chinese lists the shames in another order.
- **Bel**: 31 and 32 are KJV 32 and 31. 12–13 (Daniel proposes sealing the door) are unavailable: in the KJV the priests propose it, in 11, and the Chinese 11 (the food and wine set before Bel) keeps KJV 11. **Unsure:** 11–13; the 1933 text follows another form of the story here.
- **Prayer of Manasses**: 3 is KJV 3, 4 also KJV 3 (its second half), 5 is KJV 4–5.
- **1 Maccabees 1**: 5 is KJV 5–6, 62 is KJV 62–63, 63 is KJV 64. **3**: 47 is KJV 47–48. **4**: 3 is KJV 3–4, 60 is KJV 60–61. **6**: 22 is KJV 22–24. **9**: 28 is KJV 28–29. **10**: 25 is KJV 25–26. **13**: 45 is KJV 45–46, 46 is the first half of KJV 47, and 47 its second half. **15**: 11 is KJV 11–12. **Unsure:** 1:60–61, which divide the decree against circumcision a little differently from the KJV but are kept by number.
- **2 Maccabees 1**: 20 is KJV 20–21. **2**: 30 is KJV 30–31, 31 is KJV 32.

### Where the maps are used

- **The reader**, with the KJV chosen or filling in for the BSB (tagged KJV), in both Show English and a tapped-open verse: both go through `EnglishBibles.pairs`.
- **Copy and Share with English** (`ReaderVerse.bilingualText`) use the same line, with the KJV numbers in a renumbered line.
- **English search** searches only English verses that pair by number with a Chinese verse that exists. A mapped verse (Judith 16:1, the Rest of Esther, Sirach 24:6) is left out: a result opens at the Chinese verse with the English verse's reference, and the reader highlights the match only in a verse-for-verse line, so a mapped match would open on the wrong verse or with nothing highlighted. Searching it would need results keyed by the Chinese verse a KJV verse maps to.

