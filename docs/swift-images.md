# Images in word lookup (Swift)

Issue #79 (parent #67). The definition sheet's Images section, next to AI, shows pictures for the selected word in its verse or transcript passage. It ports Flutter's `image_search_service.dart`, `AiService.planImageQuery` and `_ImagesContent` in `definition_panel.dart`.

## How it works

1. **Section.** `DefinitionSection.images` is offered with the AI Powered switch, before AI, as in Flutter: Meaning, Characters, Images, AI.
2. **Planning** (`ImageQueryPlanner`, AIKit). Apple's on-device model gets Flutter's prompt (the word, the language, up to three meanings and the clipped passage) and must answer `{"query": "<1–3 English words>"}` or `{"query": null}`. An answer over three words is asked for once more. Valid answers, `null` included, are kept (128); invalid ones are not. It always uses the Apple model, whichever AI provider is chosen, and shares the AI section's generator, so only one generation runs at a time. Identical plans share work; cancelling one caller leaves the others running, and cancelling the last caller allows an immediate fresh request.
3. **Fallback** (`ImageLookup`, ImageSearchKit). Planning gets 12 seconds. If it fails or times out, the first dictionary meaning is searched as a phrase, but only when it has no capitals or brackets (`ImageQueries.fallback`), so "Lot (nephew of Abraham)" never becomes car parks. A `null` from the model is trusted: no fallback.
4. **Search** (`ImageSearchService`, ImageSearchKit). Bing's image results page first (strict SafeSearch, redirects refused, challenge pages and pages over 2 MB ignored, only quoted `<a class="iusc">` attributes read). If Bing fails or finds nothing: the English Wikipedia article's lead picture (free licences only, disambiguation pages skipped), then Wikimedia Commons files whose name (and, for a planned query, description) matches the query. Up to eight results, kept in memory by query and kind; failures are not kept. Every address must be `http(s)` with a host and no user name.
5. **Errors.** Bing's trouble is silent. When the fallback search has no pictures and either Wikipedia or Commons fails, the section shows an error: offline, timed out, or sources unavailable, each with Retry. A failed plan with a qualified meaning says that Apple Intelligence could not suggest a search, with the model's availability text when known (for example "Enable Apple Intelligence in your device settings."), and offers Retry. An empty search names the query; the model's `null` says the meaning is hard to show in a picture.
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

## Still to check on the iPhone

See [swift-pending-checks.md](swift-pending-checks.md).
