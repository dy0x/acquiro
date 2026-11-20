# What the AI features send

Facts for the Privacy Policy rewrite (see "Before any release" in [swift-rewrite-plan.md](swift-rewrite-plan.md)). They describe `AIKit` as built in slice 36, which matches the Flutter app's `ai_service.dart`. Nothing here is a legal statement. Since slice 39 the definition sheet's AI section calls it: a request is sent when the reader opens a tool there (Explain, Examples, Sentence, Translate) with AI Powered features on and a cloud provider ready. A tool asks as soon as it shows, with no button to press, and while the AI section stays open every word shown sends its own verse, including each step with previous and next.

## The default (slice 41)

On a fresh install, with nothing saved for AI Powered features, the switch counts as on and the provider is Apple on-device, when Apple's model can be used (available, still downloading, or Apple Intelligence turned off, in which case the section shows "Enable Apple Intelligence in your device settings."). This sends nothing off the phone: the on-device model runs locally, and no cloud provider is ever selected by default, so no request goes to OpenAI or DeepSeek without a key the reader saved and a provider the reader chose. The default is worked out when the settings are read and is not saved; the reader's own choice, on or off, is saved and always wins. A device that cannot run the model keeps the switch off. Flutter's default is off.

Examples asks the on-device model a second time by itself when the first answer has no sentence in it. That is a second local generation, with no network and no cost. A cloud provider is never asked again except by the reader's Retry, which is a new request with the same data as the first.

## When anything is sent

Only when the caller asks for an answer, and only for a cloud provider (OpenAI or DeepSeek) that has a key saved in the Keychain. The on-device provider sends nothing off the phone. With no key, or with a selection over 600 characters, nothing is sent and the reader sees a message.

## What leaves the device, per task

The four tasks (Explain, Examples, Sentence breakdown, Translate) send the same data. The task only changes the instruction text.

| Sent | Detail | Limit |
| --- | --- | --- |
| The selected word or phrase | As selected, unmodified | Refused over 600 UTF-16 code units |
| The passage | The verse the word is in, or the transcript passage for spoken Mandarin. Longer than 1,000 units, it is cut to a window of 1,000 around the word, with an ellipsis where text was dropped. With no passage, the selection alone. | 1,000 units |
| The reading | The pinyin from the dictionary, when there is one | 64 characters |
| Dictionary meanings | The first three meanings from the bundled dictionary | 3 meanings, 80 characters each |
| The language | Named in the instruction ("Biblical Chinese", "spoken Mandarin"), and the answer language ("English") | |
| The model name | The one saved in settings | |
| The API key | In the `Authorization` header, to the provider the user chose. It goes to no one else. | |

Every request also reveals the phone's IP address and the usual connection details to the provider, as any HTTPS request does.

## What does not leave the device

The book, chapter and verse number; saved verses; the reading position; search history; settings; the other provider's key. The app adds no identifier, account or analytics to the request.

## What the providers are asked

- OpenAI (`https://api.openai.com/v1/responses`): the request sets `store: false`, which asks OpenAI not to keep the response for later retrieval. That is a request flag. What OpenAI does with the data is set by its own terms.
- DeepSeek (`https://api.deepseek.com/chat/completions`): no equivalent flag exists. DeepSeek is a third-party service whose hosting and data terms have not been reviewed here. Decide whether to offer it before the Privacy Policy names it.

## What stays on the device

Answers are kept in memory for the session, 128 at most, and are gone when the app quits. Nothing is written to disk by the AI code. The network session is ephemeral: no cache, cookies or credential storage. The API key is read from the Keychain for each request and held only as long as the request. It is never written to a log, an error message, a cache key or a description. Unlike the Flutter app, the cache key does not contain the API key.

## Not covered here

The Images feature (search queries and the reader's address go to Bing and Wikimedia) and the external dictionary links are separate and are not part of `AIKit`. The links send only the selected word, in the address, when the reader taps one: Pleco gets it through its own app, and Wiktionary and MDBG load in an in-app Safari sheet (`SFSafariViewController`).
