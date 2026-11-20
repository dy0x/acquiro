# Character component overrides

Slice 45 of the Swift rewrite. The Characters section shows a character's parts from Make Me a Hanzi's `dictionary.txt`. That file writes `？` for a part it has no Unicode character for, and 有 came out as a bare ？ beside 月. Some of those parts do have a Unicode character (here 𠂇, U+20087). This note lists the corrections the app makes, and why the licence position is unchanged.

## Licence position

- `assets/data/character_components/dictionary.txt` is **not edited**. It is still the unmodified upstream file at the pinned commit (SHA-256 `744bb05d5b0742e9ee35c37791f94d56a173349b3367569e7ca11e510364d203`, see `SOURCE.txt` and [character-components-prototype.md](../character-components-prototype.md)), shipped with its `COPYING` and `LGPL` notices. A test fails if the file changes.
- The overrides are the app's own hand-made data: `swift/Packages/AcquiroCore/Sources/ComponentsKit/CharacterOverrides.swift`. They are laid over the parsed dictionary in memory (`CharacterComponents.applying(_:)`); nothing derived from the dictionary is written back to disk or shipped as a modified copy of it.
- Each decomposition was written for this app. The standard Unicode IDS sequences (from the CJKVI/CHISE IDS database, read only to cross-check) and a stroke count were used to confirm it; no data from that database is bundled.
- [character-components-license-review.md](../character-components-license-review.md) still applies: an informed distribution assessment before public release stays open. This change does not close or reopen it.

## How an override is chosen

An entry is added only where all of these hold; otherwise the character stays unknown and nothing is invented.

1. The dictionary record has a `？` today.
2. Unicode's own IDS for the character agrees (parts and nesting), or the dictionary's own other records agree for the shared part.
3. The stroke count of the parts adds up to the character's.
4. The parts the dictionary does give are kept, in order.
5. Every part is drawn by PingFang SC (a test checks it), so a chip is never a code point.

At run time the dictionary wins: an override is ignored once its record has no `？`. A test (`everyOverrideTargetStillHasAnUnknownMarkerInTheUnmodifiedDictionary`) also fails, naming the character, so a dictionary update that supplies the part makes its override visibly obsolete.

## Coverage

Measured on the bundled Bible (`CUVS.txt`, 2026-11-21) against the pinned dictionary.

- 203 distinct characters in the Bible have a `？` in the dictionary, 132,044 occurrences: 25 are a bare `？` (人, 一, 又, 心, ... the whole character) and 178 have a `？` among other parts.
- **61 overrides** cover 61 characters and 33,572 Bible occurrences: 60 of the 178 partly unknown characters, plus 士, which the dictionary leaves as a bare ？ although it is 十 over 一.
- **118 partly unknown characters stay unknown** (60,670 occurrences), and 24 bare-`？` characters stay as they were (37,802 occurrences). The most frequent that stay partly unknown:
  不 9,433, 以 8,269, 那 5,604, 也 3,761, 与 2,754, 之 2,497, 面 2,180, 巴 1,669, 己 1,587, 长 1,472, 发 1,372, 年 1,116, 及 955, 经 952, 弟 870, 水 865, 声 801, 今 695, 世 693, 五 667, 书 639, 非 585, 临 561, 马 551, 曾 544, 派 544, 业 527, 乐 524, 奉 520, 气 412, 耳 404, 既 386, 坚 300, 甲 290, 黑 281, 畏 255, 乌 246, 才 240, 臣 229, 令 228.
  The frequent ones were left because a decomposition made of encoded characters could not be confirmed (不, 以, 那, 也, 与, 之, 巴, 己, 长, 发, 年, 水, 今, 世, 五, 书, 非, 马, 曾, 派, 业, 乐, 奉), because Unicode IDS needs a part with no code point (it uses placeholders), or because the only part that fits is one no font draws (声, 步, 后: 𠃜, 𣥂, 𠂋). 面 stays unavailable, as it was, and the existing message for it is unchanged. The bare-`？` characters left are single-piece characters.

## Every override

The override replaces the whole decomposition for the character; the dictionary column is the unmodified file. "Unicode IDS agrees" means the CJKVI/CHISE IDS sequence for the character has the same parts. Stroke counts are the usual modern counts.

| Character | Bible count | Dictionary | Override | Why it is trusted |
| --- | ---: | --- | --- | --- |
| 有 | 8,240 | `⿸？月` | `⿸𠂇月` | 𠂇 (U+20087) is the standard first part; strokes 2+4=6; Unicode IDS agrees |
| 友 | 117 | `⿸？又` | `⿸𠂇又` | same 𠂇 left-hand part as 有; strokes 2+2=4; Unicode IDS agrees |
| 右 | 253 | `⿸？口` | `⿸𠂇口` | same 𠂇; strokes 2+3=5; Unicode IDS agrees |
| 左 | 114 | `⿸？工` | `⿸𠂇工` | same 𠂇; strokes 2+3=5; Unicode IDS agrees |
| 布 | 380 | `⿸？巾` | `⿸𠂇巾` | same 𠂇; strokes 2+3=5; Unicode IDS agrees |
| 灰 | 92 | `⿸？火` | `⿸𠂇火` | same 𠂇; strokes 2+4=6; Unicode IDS agrees for the G, T, K and V forms |
| 自 | 2,139 | `⿻目？` | `⿱丿目` | 丿 over 目 is the plain reading of 自; strokes 1+5=6 |
| 白 | 359 | `⿻？日` | `⿻丿日` | 丿 on 日 is the plain reading of 白 (the dictionary's own ⿻ kept); strokes 1+4=5 |
| 用 | 2,016 | `⿵冂？` | `⿵冂⿻二丨` | 冂 around 二 crossed by 丨; strokes 2+2+1=5; Unicode IDS agrees |
| 向 | 1,828 | `⿵？口` | `⿵⿱丿冂口` | 冂 with 丿 on top, around 口; strokes 1+2+3=6; Unicode IDS agrees |
| 归 | 903 | `⿰？彐` | `⿰⿰丨丿彐` | 丨 and 丿 beside 彐; strokes 1+1+3=5; Unicode IDS agrees |
| 门 | 1,650 | `⿰⿱丶丨？` | `⿰⿱丶丨𠃌` | 丶 over 丨 beside 𠃌 (the same 𠃌 as in 刀 and 力); strokes 3; Unicode IDS agrees |
| 万 | 1,031 | `⿱一？` | `⿱一⿰丿𠃌` | 一 over 丿 and 𠃌; strokes 3; Unicode IDS agrees |
| 力 | 781 | `⿻丿？` | `⿻丿𠃌` | 𠃌 crossed by 丿; strokes 2; Unicode IDS agrees |
| 刀 | 490 | `⿹？丿` | `⿹𠃌丿` | 𠃌 around 丿; strokes 2; Unicode IDS agrees |
| 习 | 33 | `⿹？冫` | `⿹𠃌冫` | 𠃌 around 冫; strokes 1+2=3; Unicode IDS agrees |
| 司 | 991 | `⿹？口` | `⿹𠃌⿱一口` | 𠃌 around 一 over 口; strokes 1+1+3=5; Unicode IDS agrees (it writes 一口 as 𠮛) |
| 方 | 755 | `⿱亠？` | `⿱亠⿰丿𠃌` | 亠 over 丿 and 𠃌; strokes 2+2=4; Unicode IDS agrees |
| 幻 | 6 | `⿰幺？` | `⿰幺𠃌` | 幺 beside 𠃌; strokes 3+1=4; Unicode IDS agrees |
| 永 | 778 | `⿱？水` | `⿱丶水` | 丶 over 水; strokes 1+4=5 |
| 士 | 759 | `？` | `⿱十一` | 十 over 一; strokes 2+1=3; Unicode IDS agrees (the dictionary has a bare ？ for the whole character) |
| 往 | 734 | `⿰彳⿱？王` | `⿰彳⿱丶王` | 彳 beside 丶 over 王 (主 spelled out); strokes 3+1+4=8; Unicode IDS agrees |
| 击 | 628 | `⿱？凵` | `⿱⿻二丨凵` | 二 crossed by 丨 over 凵; strokes 2+1+2=5; Unicode IDS agrees |
| 乃 | 524 | `⿹？丿` | `⿹𠄎丿` | 𠄎 (U+2010E) around 丿; strokes 1+1=2; Unicode IDS agrees |
| 衣 | 516 | `⿱亠？` | `⿱亠𧘇` | 亠 over 𧘇 (U+27607, the lower part of 衣); strokes 2+4=6; Unicode IDS agrees |
| 农 | 27 | `⿻冖？` | `⿻冖𧘇` | 冖 over 𧘇, the same part as 衣; strokes 2+4=6; Unicode IDS agrees |
| 断 | 387 | `⿰⿺？米斤` | `⿰⿺𠃊米斤` | 𠃊 (U+200CA) with 米, beside 斤; strokes 1+6+4=11; Unicode IDS agrees |
| 继 | 9 | `⿰纟⿺？米` | `⿰纟⿺𠃊米` | 纟 beside 𠃊 with 米, the same 𠃊 and 米 as 断; strokes 3+1+6=10; Unicode IDS agrees |
| 亡 | 296 | `⿱亠？` | `⿱亠𠃊` | 亠 over 𠃊, the same 𠃊 as 断; strokes 2+1=3; Unicode IDS agrees |
| 族 | 659 | `⿰方⿱？矢` | `⿰方⿱𠂉矢` | 方 beside 𠂉 (U+20089) over 矢; strokes 4+2+5=11; Unicode IDS agrees |
| 每 | 320 | `⿱？母` | `⿱𠂉母` | 𠂉 over 母; strokes 2+5=7; Unicode IDS agrees |
| 伤 | 217 | `⿰亻⿱？力` | `⿰亻⿱𠂉力` | 亻 beside 𠂉 over 力; strokes 2+2+2=6; Unicode IDS agrees |
| 饰 | 56 | `⿰饣⿱？巾` | `⿰饣⿱𠂉巾` | 饣 beside 𠂉 over 巾; strokes 3+2+3=8; Unicode IDS agrees |
| 旌 | 5 | `⿰方⿱？生` | `⿰方⿱𠂉生` | 方 beside 𠂉 over 生; strokes 4+2+5=11; Unicode IDS agrees |
| 旗 | 26 | `⿰方⿱？其` | `⿰方⿱𠂉其` | 方 beside 𠂉 over 其; strokes 4+2+8=14; Unicode IDS agrees |
| 旒 | 1 | `⿰方⿱？㐬` | `⿰方⿱𠂉㐬` | 方 beside 𠂉 over 㐬; Unicode IDS agrees |
| 旋 | 30 | `⿰方⿱？疋` | `⿰方⿱𠂉疋` | 方 beside 𠂉 over 疋; strokes 4+2+5=11; Unicode IDS reads the right side as 𭻾 = 𠂉 over 疋 |
| 译 | 235 | `⿰讠？` | `⿰讠⿱又⿻二丨` | the part right of the radical is the 𠬤 shape, which Unicode IDS spells ⿱又⿻二丨 (又 over 二 crossed by 丨); no font here draws 𠬤 itself, so it is spelled out; same part in 译, 释, 择 and 驿; strokes 2+5=7 |
| 释 | 76 | `⿰釆？` | `⿰釆⿱又⿻二丨` | the part right of the radical is the 𠬤 shape, which Unicode IDS spells ⿱又⿻二丨 (又 over 二 crossed by 丨); no font here draws 𠬤 itself, so it is spelled out; same part in 译, 释, 择 and 驿; strokes 7+5=12 |
| 择 | 66 | `⿰扌？` | `⿰扌⿱又⿻二丨` | the part right of the radical is the 𠬤 shape, which Unicode IDS spells ⿱又⿻二丨 (又 over 二 crossed by 丨); no font here draws 𠬤 itself, so it is spelled out; same part in 译, 释, 择 and 驿; strokes 3+5=8 |
| 驿 | 6 | `⿰马？` | `⿰马⿱又⿻二丨` | the part right of the radical is the 𠬤 shape, which Unicode IDS spells ⿱又⿻二丨 (又 over 二 crossed by 丨); no font here draws 𠬤 itself, so it is spelled out; same part in 译, 释, 择 and 驿; strokes 3+5=8 |
| 奏 | 21 | `⿱？天` | `⿱𡗗天` | 𡗗 (U+215D7) over 天, as in 春 and 秦; strokes 5+4=9; Unicode IDS agrees |
| 春 | 10 | `⿱？日` | `⿱𡗗日` | 𡗗 over 日; strokes 5+4=9; Unicode IDS agrees |
| 秦 | 1 | `⿱？禾` | `⿱𡗗禾` | 𡗗 over 禾; strokes 5+5=10; Unicode IDS agrees |
| 散 | 233 | `⿰⿱？⺼攵` | `⿰⿱龷⺼攵` | 龷 (U+9FB7) over ⺼, beside 攵; strokes 4+4+4=12; Unicode IDS agrees |
| 黄 | 46 | `⿱？⿱由八` | `⿱龷⿱由八` | 龷 over 由 over 八; strokes 4+5+2=11; Unicode IDS agrees for G and J |
| 单 | 231 | `⿱丷？` | `⿱丷⿻甲一` | 丷 over 甲 crossed by 一; strokes 2+5+1=8; Unicode IDS agrees |
| 鬼 | 204 | `⿸？⿺乚厶` | `⿸甶⿺乚厶` | only the ？ is replaced: 甶 (U+7536) is the top; the dictionary's own 乚 and 厶 are kept; Unicode IDS agrees on 甶 |
| 番 | 73 | `⿱⿱？米田` | `⿱⿱丿米田` | 釆 is 丿 over 米, then 田; strokes 1+6+5=12; Unicode IDS reads 釆田 |
| 哉 | 72 | `⿹？口` | `⿹𢦏口` | 𢦏 (U+2298F, 戈 with 十) around 口; strokes 6+3=9; Unicode IDS agrees |
| 姊 | 63 | `⿰女？` | `⿰女𠂔` | 女 beside 𠂔 (U+20094); Unicode IDS agrees |
| 卯 | 52 | `⿰？卩` | `⿰𠂎卩` | 𠂎 (U+2008E) beside 卩; strokes 3+2=5; Unicode IDS agrees |
| 齐 | 61 | `⿱文？` | `⿱文⿰丿丨` | 文 over 丿 and 丨; strokes 4+1+1=6; Unicode IDS agrees |
| 节 | 267 | `⿱艹？` | `⿱艹卩` | 艹 over 卩 (U+5369, the part the dictionary also uses in 叩 印 即 卯); strokes 3+2=5 |
| 足 | 259 | `⿱口？` | `⿱口龰` | 口 over 龰 (U+9FB0); strokes 3+4=7; Unicode IDS agrees |
| 介 | 6 | `⿱人？` | `⿱人⿰丿丨` | 人 over 丿 and 丨; strokes 2+1+1=4; Unicode IDS agrees |
| 扁 | 5 | `⿸户？` | `⿸户册` | 户 around 册 (U+518C); strokes 4+5=9; Unicode IDS writes the same shape as 𠕁 (G) or 冊 (T) |
| 曷 | 15 | `⿱日？` | `⿱日匃` | 日 over 匃 (U+5303); strokes 4+5=9; Unicode IDS agrees |
| 先 | 1,024 | `⿱⿰？土儿` | `⿱⿰丿土儿` | 丿 and 土 stand where the dictionary has ？ and 土 (together the 𠂒 shape); 儿 below; strokes 1+3+2=6; Unicode IDS reads 丿土 as 𠂒 |
| 於 | 1,385 | `⿰方？` | `⿰方仒` | 方 beside 仒 (U+4ED2); strokes 4+4=8; Unicode IDS agrees |
| 羊 | 1,011 | `⿱丷？` | `⿱丷⿻三丨` | 丷 over 三 crossed by 丨 (three horizontals and a vertical); strokes 2+3+1=6; Unicode IDS reads 䒑 (丷 with the first 一) over ⿻二丨, the same strokes |
