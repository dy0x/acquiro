# Images in word lookup (Swift)

Issue #79 (parent #67). The definition sheet's Images section, next to AI, shows pictures for the selected word in its verse or transcript passage. It ports Flutter's `image_search_service.dart`, `AiService.planImageQuery` and `_ImagesContent` in `definition_panel.dart`.

## How it works

1. **Section.** `DefinitionSection.images` is offered with the AI Powered switch, before AI, as in Flutter: Meaning, Characters, Images, AI.
2. **Planning** (`ImageQueryPlanner`, AIKit). A Bible selection whose primary dictionary gloss is exactly `God` is anchored to `Christian God`, across source words such as 神 and 上帝; transcripts, other dictionary senses and passages explicitly mentioning other gods keep contextual planning. For the remaining selections, Apple's on-device model gets Flutter's data (the word, the language, up to three meanings and the clipped passage) with instructions to picture the selected meaning, include a word from it, write a natural noun phrase with an -ing form for an action, and not add God unless the meaning is God. The prompt contains no example subject: the model copied an earlier "sheep" example into unrelated words. FoundationModels guided generation gives a one-field response, `{"query": "<1–3 English words>"}` or `{"query": null}`, followed by strict validation; a query that is only a decline word ("null", "none", "no image" and similar) counts as null. The phrase must then name the selected meaning (`ImageQueryGrounding`): it must share a content word with the meanings, compared loosely ("praying" names "to pray", "sunlight" names "light"), and a verb meaning needs more than the bare verb, because "die" alone means dice. A phrase over three words or one that names nothing from the meaning is asked for once more, with the limit or the meaning's own words spelled out; a second ungrounded phrase is never searched. Valid answers, `null` included, are kept (128); invalid and ungrounded ones are not. Contextual generation uses the Apple model, whichever AI provider is chosen, and shares the AI section's generator, so only one generation runs at a time. Identical plans share work; cancelling one caller leaves the others running, and cancelling the last caller allows an immediate fresh request.
3. **Fallback** (`ImageLookup`, ImageSearchKit). Planning gets 12 seconds. If it fails or times out, the first dictionary meaning is searched as a phrase, but only when it is plain English: no capitals, brackets or non-ASCII, and not a verb (`to …`) or a cross-reference (`see …`, `variant …`) (`ImageQueries.fallback`). So "Lot (nephew of Abraham)" never becomes car parks and "to die" never becomes dice. A `null` from the model is trusted: no fallback. When Apple's guardrails refuse the passage (`AppleOnDeviceError.refused`) or the phrase stays ungrounded, asking again would not help: a plain noun meaning is still searched from the dictionary, and anything else shows that the meaning is hard to picture, without a network request.
4. **Search** (`ImageSearchService`, ImageSearchKit). Bing's image results page first (strict SafeSearch, redirects refused, challenge pages and pages over 2 MB ignored, only quoted `<a class="iusc">` attributes read). If Bing fails or finds nothing: the English Wikipedia article's lead picture (free licences only, disambiguation pages skipped), then Wikimedia Commons files whose name (and, for a planned query, description) matches the query. Up to eight results, kept in memory by query and kind; failures are not kept. Every address must be `http(s)` with a host and no user name.
5. **Errors.** Bing's trouble is silent. When the fallback search has no pictures and either Wikipedia or Commons fails, the section shows an error: offline, timed out, or sources unavailable, each with Retry. A failed plan (other than a refusal or an ungrounded phrase) with a qualified meaning says that Apple Intelligence could not suggest a search, with the model's availability text when known (for example "Enable Apple Intelligence in your device settings."), and offers Retry. An empty search names the query; the model's `null` says the meaning is hard to show in a picture.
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

## Still to check on the iPhone

See [swift-pending-checks.md](swift-pending-checks.md).
