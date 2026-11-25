# Image search provider research

Research date: 2026-11-12. Scope: item #25 in `TODO.md` (on `archive/flutter-build`), optional online images for Chinese Bible lookup.

## Decision

Keep Wikipedia and Commons for now: their public read APIs need no personal key and returned useful candidates for several biblical terms. Improve query selection and allow editing. Prefer no result to a misleading one. Openverse is a possible fallback for concrete objects, but Chinese results and its anonymous quota make it premature to add as an automatic fallback. A paid search API would require operator credentials and introduce costs and privacy obligations; no quality advantage was established.

## Practical providers

| Provider | Reader key / operator setup | Cost and limits | Terms and suitability |
| --- | --- | --- | --- |
| Wikipedia + Wikimedia Commons | Public read API works without a key; identify app with a useful User-Agent/contact | No paid subscription needed for tested public reads; respect throttling and usage policy | Best initial fit for encyclopedia subjects, historical art and objects. Individual file licenses differ; retrieve creator, license and attribution metadata. No general safe-image guarantee. [API policy](https://foundation.wikimedia.org/wiki/Policy:Wikimedia_Foundation_API_Usage_Guidelines), [reuse guidance](https://commons.wikimedia.org/wiki/Commons:Reusing_content_outside_Wikimedia). |
| Openverse | Anonymous API supported; optional application credentials for higher limits, with secret kept confidential | Free; live response headers were **20/minute and 200/day anonymous**. Treat these as observations, not permanent contractual quotas | Returns creator, attribution, license, source and mature metadata. Good candidate for concrete-object fallback; includes Commons, so deduplicate across sources. API explicitly prohibits scraping and limits pagination. Verify each original work’s license. [Official API](https://api.openverse.org/v1/), [terms](https://docs.openverse.org/terms_of_service.html). |
| Brave Images | Subscription token required; app operator can fund backend so readers need no key | Current Search plan: **$5/1,000 requests**, $5 monthly credits; payment information required. Two paid requests per lookup would be $10/1,000 lookups before credits | Real web image API with strict SafeSearch default. Standard terms allow transient operational storage but restrict broader caching/storage; storage rights depend on agreement. Search access does not grant copyright rights in third-party images. [Pricing](https://brave.com/search/api/), [endpoint](https://api-dashboard.search.brave.com/api-reference/images/image_search), [terms](https://api-dashboard.search.brave.com/terms-of-service). |
| Pixabay | Required API key; operator-owned integration possible | Free; default 100 requests/60 seconds per key | Supports `lang=zh` and SafeSearch (default false: set explicitly). Requires 24-hour request caching, prohibits systematic mass downloads and permanent image hotlinking; temporary search-result display allowed. Stock library fit for sheep/plants is plausible, biblical artifacts unproven. [Official API and usage rules](https://pixabay.com/api/docs/). |
| Pexels | API key required | Free; default 200/hour and 20,000/month | Stock photography, therefore secondary candidate for concrete vocabulary rather than Bible artifacts. Follow API source/photographer credit requirements and content license. No authenticated result test performed. [API docs](https://www.pexels.com/api/documentation/), [official free-tier statement](https://help.pexels.com/hc/en-us/articles/47677890260761-Is-the-Pexels-API-free-to-use). |
| Google Custom Search JSON | Key and search-engine configuration required | Closed to new customers; existing customers must migrate by Jan 1, 2027 | Reject for a new integration. [Official notice](https://developers.google.com/custom-search/v1/overview). |
| Bing Search API | Unavailable as former API product | Retired Aug 11, 2025 | Reject; the proposed AI grounding replacement is not the former image-results API. [Microsoft retirement notice](https://learn.microsoft.com/en-us/lifecycle/announcements/bing-search-api-retirement). |


## Live endpoint evidence

Made 24 unauthenticated requests from this environment using Python `requests`: six Chinese terms and six corresponding English queries against each of Commons and Openverse. **All returned HTTP 200.** These are real CUV vocabulary examples selected for evaluation, not a claim that the exact English phrases are the bundled dictionary’s first gloss. References: 羊 John 10:11; 葡萄树 John 15:1; 无花果 Matthew 21:19; 约柜 Hebrews 9:4; 芥菜种 Matthew 13:31; 义 Matthew 5:6.

Commons request parameters: `action=query`, `generator=search`, `gsrsearch="<query>" filetype:bitmap`, `gsrnamespace=6`, `gsrlimit=5`, `prop=imageinfo`, `iiprop=url`, `iiurlwidth=400`, `format=json`. Openverse: `/v1/images/?q=<query>&page_size=5&mature=false`. User-Agent: `AcquiroResearch/1.0 (https://github.com/dy0x/Acquiro)`. Commons rows below describe the returned set: JSON page-object iteration was not explicitly sorted by rank. Openverse examples follow response order.

| Chinese / English | Commons returned examples | Openverse returned examples |
| --- | --- | --- |
| 羊 / sheep | Chinese: orchids, spider and lamb-food filename among five. English: `Flock of sheep.jpg`, `Sheep grazing on grass.jpg`, sheep skeleton | Chinese: lamb hotpot, cumin lamb, alpaca cosplay among five. English: `sheep`, `Sheep`, `Sunrise with the sheep` |
| 葡萄树 / vine | Chinese: two files including `山东乡村的葡萄树.jpg`. English: climbing plants, buildings, `Merremia peltata`, author Ruth Rendell | Chinese: four returned rows including grapevine blossom and two Portuguese-community results (reported count 6). English: `Very Old Vine`, `Hodgsonia heteroclita vine`, `Grape-Vine` |
| 无花果 / fig | Chinese: several Ficus trees plus `Syconycteris australis.jpg`. English: three `Ficus carica` photos and botanical illustration | Chinese: Ficus auriculata and fig orchard photos. English: figs, Moreton Bay fig, `Figs for lunch 4` |
| 约柜 / Ark of the Covenant | Both: ark replicas, Tissot biblical artwork, `BezalelLogomodified.png` | Chinese: one unrelated `计算机历史博物馆·个人计算机`. English: `Ark of the Covenant De-Coded 5`, Beit Shemesh, other “De-Coded” images |
| 芥菜种 / mustard seed | Chinese: five biblical parable illustrations. English: three `Senf-Variationen` versions, `Sinapis alba graines.JPG`, spice box | Chinese: zero. English: `Mustard seeds`, `083/365 - Mustard Seeds`, `Faith the Size of a Mustard Seed`, germinating seeds, blossoms |
| 义 / righteousness | Chinese: unrelated portraits/diagrams. English: religious art plus horse, map and portrait | Chinese: anime merchandise, melon painting and unrelated places. English: quote/religious titles; titles do not establish a useful visual definition |

The responses and ranking change. This comparison inspected titles and metadata, not rendered thumbnails. It does not establish visual relevance, safety, image loading, or latency. Keyed providers were not tested.

## Privacy and follow-up

Direct requests disclose the query and network address to Wikimedia and image hosts; send only the search term. Wikimedia's [privacy policy](https://foundation.wikimedia.org/wiki/Policy:Privacy_policy) covers request information. Individual images have different licenses; link to the file's source and license.

The current Commons filename filter can exclude relevant results, including `Ficus carica` for fig. Removing it without a better relevance signal also admits unrelated results. Openverse remains a possible fallback, but its observed anonymous quota and privacy terms need further investigation. Inspect loaded images for the examples above and verify the interaction, loading and attribution on iPhone before treating relevance as established.
