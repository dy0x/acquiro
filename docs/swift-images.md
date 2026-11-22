# Images in word lookup (Swift)

Issue #79 (parent #67). The definition sheet's Images section, next to AI, shows pictures for the selected word in its verse or transcript passage. It ports Flutter's `image_search_service.dart`, `AiService.planImageQuery` and `_ImagesContent` in `definition_panel.dart`.

## How it works

1. **Section.** `DefinitionSection.images` is offered with the AI Powered switch, before AI, as in Flutter: Meaning, Characters, Images, AI.
2. **Planning** (`ImageQueryPlanner`, AIKit). The meanings come from `AISelection(imagesOf:)` (LookupKit), not the definition sheet's order. When CC-CEDICT's first sense is only a namesake (a constellation, star sign, surname or township) and another sense is ordinary, the ordinary sense leads, the namesake's first meaning comes second and nothing is dropped (#96): 井 plans from "a well" before "Jing, one of the 28 constellations", 狮子 from "lion" before "Leo (star sign)", and a failed plan falls back to "well" or "lion". A passage about the stars can still pick the constellation. A word with only namesake senses (狮子座) keeps them. Two dictionary identities in a Bible selection skip the model (`ImageQueryAnchor`). A primary gloss of exactly `God` becomes `Christian God`, for 神, 上帝 and any other word with that gloss, unless the verse mentions other gods. A primary gloss that is only a name, such as "(name) David", "Peter (name)" or "Jerusalem", becomes "biblical David": searched alone, a name finds lettering and namesakes. A name with another qualifier ("Leo (star sign)") and any transcript selection go to the model. For the rest, Apple's on-device model gets Flutter's data (the word, the language, up to three meanings and the clipped passage). The meanings lose classifier notes, pinyin, Chinese cross-references and "(name)" first, because the model pictured 头 ("head") from "CL:頭|头[tóu]". The prompt asks for a photograph or painting of the selected meaning: an object, animal, plant or place named without an action; an action as a visible person or thing with the -ing verb; a feeling or quality as a person showing it; never words, quotes, logos or diagrams. It contains no example subject, because the model copied an earlier "sheep" example into unrelated words. FoundationModels guided generation gives `{"query": "<1–3 English words>"}` or `{"query": null}`, and a decline word ("null", "none", "no image" and similar) counts as null.

   Each phrase is then checked against the meanings (`ImageQueryGrounding`). It must share a content word with them, compared loosely: "praying" names "to pray", "joyful" names "joy", "confident" names "confidence", "dying" names "to die". A phrase that names only a verb meaning must show the action, with an -ing word ("person praying") or a leading verb and its object ("feed lambs"). A past form ("life lost", "Moses raised") or a bare verb ("die", which means dice) does not count. A phrase that adds God or the Lord to another meaning fails too. A phrase that fails, or is malformed, is asked for once more with the reason spelled out. If the second phrase names the action wrongly again, or adds God again, it is never searched. If it still shares no word with the meaning, the model gets one structured yes-or-no question: would the pictures show this meaning? Yes keeps synonyms and irregular forms such as "wise people" for wisdom and "proud people" for pride; no rejects them. This check is lenient with loose associations, so it only sees phrases that failed the word check twice. When Apple's guardrails refuse the passage (`AppleOnDeviceError.refused`), the word and its meanings are asked for once without it.

   Valid answers, `null` included, are kept (128); invalid and rejected ones are not. Contextual generation uses the Apple model, whichever AI provider is chosen, and shares the AI section's generator, so only one generation runs at a time. Identical plans share work; cancelling one caller leaves the others running, and cancelling the last caller allows an immediate fresh request.
3. **Fallback** (`ImageLookup`, ImageSearchKit). Planning gets 12 seconds. If it fails or times out, the first dictionary meaning is searched as a phrase, but only when it is plain English: no capitals, brackets or non-ASCII, and not a verb (`to …`) or a cross-reference (`see …`, `variant …`) (`ImageQueries.fallback`). So "Lot (nephew of Abraham)" never becomes car parks and "to die" never becomes dice. A `null` from the model is trusted: no fallback. A phrase rejected by the checks shows "No useful picture" without a search; the bare dictionary word is not tried either, because these are mostly abstract meanings ("pride" found rainbow flags, "honor" found Honor phones). When the guardrails refuse both the passage and the bare word, a plain noun meaning is still searched from the dictionary ("cross"), and anything else shows "No useful picture".
4. **Search** (`ImageSearchService`, ImageSearchKit). Bing's image results page first (strict SafeSearch, redirects refused, challenge pages and pages over 2 MB ignored, only quoted `<a class="iusc">` attributes read). If Bing fails or finds nothing: the English Wikipedia article's lead picture (free licences only, disambiguation pages skipped), then Wikimedia Commons files whose name (and, for a planned query, description) matches the query. Up to eight results, kept in memory by query and kind; failures are not kept. Every address must be `http(s)` with a host and no user name.
5. **Errors.** Bing's trouble is silent. When the fallback search has no pictures and either Wikipedia or Commons fails, the section shows an error: offline, timed out, or sources unavailable, each with Retry. A failed plan (other than a refusal or a rejected phrase) with a qualified meaning says that Apple Intelligence could not suggest a search, with the model's availability text when known (for example "Enable Apple Intelligence in your device settings."), and offers Retry. An empty search names the query. The model's `null` and a rejected phrase show "No useful picture" and say the meaning is hard to show clearly in a picture.
6. **UI** (`ImagesSection`, `RemoteImage`). A line saying what was searched (and "from the dictionary meaning" for a fallback), two columns of square thumbnails with the site under each, and a note that pictures belong to their sites. A tap opens a sheet with the picture (pinch or double-tap zoom in a `UIScrollView`), its title, "From site · via provider", and View source, which opens the page in the app's Safari sheet. Pictures load through an ephemeral session (no cookies, no disk cache) and are decoded at display size, never full resolution. Downloads stop at 25 MiB, including responses without a content length; the decoded image cache is bounded to 32 MiB. If the original fails, the viewer keeps the available thumbnail with Retry and View source.

Deliberate differences from Flutter: the site is shown under each picture instead of Bing's page title over it (the titles are mostly page headlines; the title is in the viewer and VoiceOver label); the query is shown above the grid; the reason for a failed plan is shown; Retry repeats planning as well as the search (a successful plan is cached, so only a failed one is asked again); View source opens in the app's Safari sheet rather than Safari.

Current limitation: provider fallback responds to search failure or no search results. If Bing returns results but every thumbnail host fails to load, the grid shows placeholders; it does not automatically search Wikipedia and Commons. HTTP image addresses also remain subject to iOS App Transport Security.

## What leaves the phone

For the Privacy Policy rewrite. Planning sends nothing: the model runs on the phone. The search sends the planned or dictionary English query (one to three words, or the cleaned first meaning) to `www.bing.com`, then, if needed, `en.wikipedia.org` and `commons.wikimedia.org`, with the phone's IP address and `User-Agent: Acquiro/1.0 (https://github.com/dy0x/Acquiro)`. Loading the pictures contacts each picture's own host (for Bing results, any website). No Chinese text, verse, reference, account or identifier is sent. No cookies are kept and nothing is cached on disk.

## Provider check, 2026-11-21 (from a Mac, not the phone)

Real requests through `URLSessionImageTransport` with representative words, using the query each would plausibly get (plain meanings as dictionary queries, descriptive ones as planned queries). The Apple model's actual plans were not available, so relevance of planned queries is still a phone check.

- Bing answered all 16 searches with 8 results each (HTTP 200, 220–620 KB pages): 羊 sheep, 羔羊 lamb, 牧人 shepherd, 无花果 fig, 橄榄 olive, 饼 flatbread, 灯 oil lamp, 十字架 wooden cross, 圣殿 jerusalem temple, 旷野 desert wilderness, 方舟 noah's ark, 葡萄园 vineyard, 鸽子 dove, 荆棘 thorn bush, 神 christian god, 义 scales of justice.
- Relevance was good for concrete nouns. Weak spots: "dove" alone returns Dove soap and lotion (the planner's phrase, such as "white dove", is what avoids this); many Bing results are stock, wallpaper, AI-generated or shop pages; "christian god" gives devotional stock art of Jesus.
- With Bing forced to fail, Wikipedia and Commons answered all 16: 1 to 8 results each. "fig" gave only the article picture; "lamb" gave mostly lamb dishes; "christian god" gave 3 (article plus two book scans). Commons results are encyclopedic but often repetitive (several files from one photographer).

## Apple planning regression, 2026-11-21

The owner saw dictionary-fallback pictures for 羊 and "No picture search for this meaning" for 神. A live macOS FoundationModels probe through `ImageQueryPlanner` and `ImageLookup` reproduced both: all four free-text generations wrapped complete JSON in Markdown fences, for example:

````text
```json
{
  "query": "God hand"
}
```
````

The strict parser correctly rejected this response. 神's capitalised dictionary meaning then prevented fallback. Responses took 8.26 seconds cold and about 0.65 seconds warm, below the 12-second deadline; the captured failures were formatting, with no token truncation or generation error.

Only image planning now calls `generateImageQuery`, which uses an Apple `@Generable` response and explicitly encodes its optional query as JSON null. Ordinary AI tools still generate free text. The 64-token budget, 12-second planning deadline, strict English query validation, single retry and cancellation queue are unchanged. [Apple's guided-generation documentation](https://developer.apple.com/documentation/foundationmodels/generating-swift-data-structures-with-guided-generation) describes the schema guarantee.

The same live Mac probe passed twice after the change (four planned queries each, including three fresh 神 generations), and a further 24 fresh 神 generations passed, with no dictionary fallback. This proves response formatting, not picture relevance: the generated terms still varied, including "God hand", "hand-work" and "sheep god". The captured fenced response remains a strict-validator regression in `ImageQueryPlannerTests`, alongside a public planner test that requires the structured generation path.

On the owner's iPhone 17 (iOS 27.2.1), the final foreground/idle-phone run passed both integration tests with no skips: three fresh 神 requests planned "God hand" in 0.37–2.35 seconds and 羊 planned "sheep god" in 0.42 seconds. The search seam returned no pictures deliberately, proving the query was planned rather than using dictionary fallback; live image retrieval and relevance were not part of this check.

An earlier device run's first generation was interrupted. Its trace recorded foreground active, an app-background event, then `AppleOnDeviceError.interrupted`; subsequent requests succeeded. This is intentional lifecycle cancellation, which switching apps during the test can trigger, not a structured-response or timeout failure. The final check required an active host and the owner left the phone idle. Production cancellation remains unchanged.

`swift/DeviceTests/ImagePlannerDeviceTests.swift` is an opt-in integration check of the actual app adapter, structured null mapping and the full 12-second planning path on a physical iPhone. It does not search the network, reset data or change settings. Leave the phone unlocked and idle. Run from `swift/` after generating the project:

```sh
xcodebuild -project AcquiroSwift.xcodeproj -scheme Acquiro \
  -destination 'id=PHYSICAL_DEVICE_UDID' -allowProvisioningUpdates \
  -only-testing:AcquiroDeviceTests test
```

## Selected-meaning regression, 2026-11-21

After the formatting fix, the owner still saw craft/jewellery images for 神 because the model planned "hand-making" from the creation verse. The earlier integration check only proved valid structured planning; accepting "God hand" or "sheep god" did not establish semantic relevance.

The bundled dictionary's actual primary sense for 神 is exactly `God`; generic deity/spirit senses are a separate alternative. 上帝 also has the primary gloss `God`. That unambiguous proper meaning in a Bible selection now yields `Christian God` before model generation, without substituting for every occurrence of a Han character. Transcripts, other senses, Holy Spirit and explicit other-gods wording do not inherit this anchor. The remaining model prompt now says to search for the selected concept, using context to disambiguate it, rather than replacing it with another actor or action in the passage.

The public `ImageLookup` regression first failed because "hand-making" reached search; it now asserts the exact `Christian God` query for both 神 and 上帝. Separate regressions preserve other senses and transcripts. The device check reads the actual bundled dictionary, and the real-model sheep check now uses a passage containing 羊 and requires sheep in the planned phrase.

On the physical iPhone, the updated bundled-dictionary integration check passed for both 神 and 上帝: each primary gloss was exactly `God`, and each lookup passed the exact `Christian God` query to search. The separate schema/null test also passed. A concurrent sheep-model check was interrupted by an app-background event, so that run is not evidence of general model relevance.

A live search through the public lookup/service returned eight Bing results for `Christian God`. All eight downloaded thumbnails were visually inspected on the Mac: Christian devotional imagery, including Jesus, crosses and Trinity/God depictions, with no craft/jewellery results. Some are stock or AI artwork; this verifies this search snapshot, not every future result or every word's relevance. Source pages continue to supply attribution and licence details.

## Relevance regression, 2026-11-22

The owner's Matthew 10:38–40 screenshots: 失 ("to lose") showed sheep, 丧生 ("to die") showed dice from the dictionary meaning "die", 接待 ("to receive; to entertain; to host…") showed SQL and set-theory pictures for "null", and 十字架 showed crosses from the dictionary meaning (correct). A Mac probe through the real `ImageQueryPlanner` and `ImageLookup`, with the bundled dictionary's glosses and the real verses on macOS 27.2's model, reproduced each one independently, with no UI, network or race involved:

- 失: the model answered "sheep" 4 times out of 4. The prompt's own example ("a word meaning sheep must still search for sheep") was copied into an unrelated word, and nothing checked the phrase against the meaning. 接待 also got "sheep" 2 times out of 4.
- 丧生 and 十字架: Apple's guardrails refused the death and crucifixion verses every time (`LanguageModelError.refusal` "May contain sensitive content" and `.guardrailViolation` "May contain unsafe content"), reported as a generic generation failure. Fallback then searched the first meaning; cleaning turned "to die" into the noun "die". "cross" was correct only because the first meaning was already a plain noun.
- 接待: guided generation wrote the string "null" in the optional field 2 times out of 4, and validation accepted it as a one-word query.

The selection itself was right in every case: the glosses passed to the planner were the selected word's primary dictionary sense, and the loader already drops a late outcome for an earlier word (a public regression now covers switching from 失 to 十字架 while a plan is in flight). The segmenter splitting 失丧 (lose) into 失 and 丧生 in this verse is a separate dictionary and segmentation issue, not an image one.

After the fix, three live runs of 25 Bible words (concrete nouns, actions, abstract words and names) on the Mac gave no sheep, null or bare verb searches. The four screenshot words gave: 失 no picture or "life failing"; 丧生 no picture (refused) or "life lost"; 接待 "host guests" or "guest receiving"; 十字架 "cross carrying", or "cross" from the dictionary when refused. 神 and 上帝 stayed `Christian God`; 羊 planned "sheep grazing". Real Bing searches were made for twelve of these queries through `ImageSearchService`, and the first four thumbnails of eight were downloaded and inspected on the Mac: "cross carrying" (Jesus carrying the cross), "Jesus weeping", "disciples gathering", "Moses raised" (Moses raising his staff at the sea) and dictionary "stone" were on-topic; "guest receiving" showed hotel reception desks, a fair picture of receiving guests; "followers walking" mixed Jesus with followers and two stick-figure graphics. The result titles for "sheep grazing" were flocks of sheep. An earlier "cross bear" plan returned teddy bears, which led to the noun-phrase and -ing instruction.

Known limits: abstract senses can still be grounded and unhelpful. "life lost" and "life failing" return statistics and self-help graphics, "love affection" returns psychology diagrams, and a bare noun with a commoner English sense ("favor") returns wedding favours. Synonyms that are not in the dictionary meaning ("debt forgiveness" for 赦免 "to pardon") are rejected, so some words show no picture rather than a reasonable one. A primary sense that is only a cross-reference (平安 "see 平安區") cannot be checked. Guardrail refusals vary between runs and between prompts.

`ImagePlannerDeviceTests.testRealPlannerKeepsMatthewTenSelectionsOnTheirMeaning` repeats the four screenshot words on the iPhone with the bundled dictionary and real model. On the owner's iPhone 17 (iOS 27.2.1, 2026-11-22), with the phone unlocked and idle: the first run planned 丧生 "life lost", 接待 "guest receiving" and 十字架 "cross carrying", but 失 ended as "No picture search for this meaning" (a planning failure with no reason; that run did not record the adapter's response, so its cause is unknown). The rerun with the adapter recorded passed: 失 "life lost" twice, rejected as ungrounded, so no picture; 丧生 "life loss"; 接待 "guest welcoming"; 十字架 "cross bearing". The 神 and 上帝 `Christian God` check passed again. No refusals happened on the phone in these runs.

## Reliability pass, 2026-11-22 (evening)

The checks above replaced most of the "Known limits" in the previous section. The owner asked for clear dictionary meanings over invented metaphors, die/dice kept apart, "No useful picture" when a meaning cannot be searched reliably, and a balance that does not turn most words into no picture. Proof was a host probe on the Mac (macOS 27.2), not the phone: the real `ImageQueryPlanner` and `ImageLookup` with the Apple model, the bundled dictionary's glosses, real CUV verses, the live `ImageSearchService`, and the first four thumbnails of each search downloaded and looked at.

Each run was scored by what the thumbnails show. Useful means at least three of four show the selected meaning. Weak means on topic but mixed, such as quote graphics or emoji. Misleading means most show another sense or thing. No picture means nothing was searched. Abstaining cannot pass this as useful, so coverage and relevance are both visible.

The held-out set was 46 words the earlier rounds never used, with their first CUV verse: nouns (骆驼, 冠冕, 驴, 蛇, 山, 星, 杖, 弓, 井, 狮子), actions (医治, 洗, 撒种, 跪下, 唱, 收割, 建造, 喂, 跌倒, 死, 印), abstract words (盼望, 喜乐, 信心, 谦卑, 智慧, 罪, 怜悯, 忍耐, 荣耀, 骄傲, 惧怕, 饶恕, 保守), names (大卫, 亚伯拉罕, 伯利恒, 埃及, 彼得, 挪亚) and biblical terms (洗礼, 逾越节, 安息日, 天使, 先知, 税吏). The same probe on the branch before this pass gave, for one run each:

| Set | Runs | Useful | Weak | Misleading | No picture |
| --- | --- | --- | --- | --- | --- |
| Held-out, before | 46 | 21 | 6 | 12 | 7 |
| Held-out, after | 92 (2 each) | 55 | 19 | 11 | 7 |
| Earlier and screenshot words, after | 50 (2 each) | 37 | 9 | 2 | 2 |

Before, the misleading pictures were snakehead fish ("snake head", from the classifier 头), "David name" lettering, quote and slide graphics for abstract words ("guilt act", "wisdom words"), rainbow flags ("prideful eyes"), and dictionary fallbacks after refusals or rejected phrases: "honor" (Honor phones), "staff" (office staff), "joy" (an animated character), "pride". After, names show the biblical figure or place (Egypt shows Exodus maps), abstract words mostly show people expressing them ("joyful people", "humble people bowing", "person crying afraid"), and actions show people doing them.

The screenshot words: 失 shows no useful picture (the model kept offering "life lost", now rejected; its later attempts, "person running away" and "angel flying", were rejected by the yes-or-no check). 丧生 plans "person dying" or "man dying" (hospital deathbed photos, no charts). 接待 shows guests being entertained or arriving at hotel desks. 十字架 shows crosses, planned or from the dictionary when refused. 神 and 上帝 still search `Christian God`. In the final runs the yes-or-no check accepted 4 phrases (1 useful, 2 weak, 1 misleading) and rejected 7.

Remaining misleading runs, all from this probe:

- 井 and 狮子: the bundled dictionary's first sense is wrong for the verse ("Jing, one of the 28 constellations", "Leo (star sign)"), and Images pictures that sense. This is a dictionary sense-order issue, 4 of the 11 held-out misleading runs.
- 杖: refused, then planned without the verse as "cane holder" (shop photos of walking canes, not a staff or rod).
- 医治 "illness treatment": firefighters and old medical drawings.
- 星 "eastern star" once: Masonic emblems.
- 怜悯 "people pity sheep": Bing found nothing, and Wikimedia Commons matched unrelated files.
- 赦免: the yes-or-no check accepted "debt forgiven", and the pictures are about financial debt.

Weak runs are mostly abstract words: quote graphics for 饶恕 and 安息日, emoji for 罪 and 骄傲, heart sculptures for 爱 ("love object"), elegant hands for 恩典 ("graceful hands"), stick figures for 跟从. "ray of light" includes a Madonna album cover. Results vary between runs: the same word can plan a good phrase once and a weak one the next time, and guardrail refusals come and go. This is one Mac snapshot of Bing; it does not prove every word or every future result.

## Still to check on the iPhone

See [swift-pending-checks.md](swift-pending-checks.md).
