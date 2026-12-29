# Product

<!-- impeccable:product-schema 1 -->

## Platform

iOS

## Users

Acquiro is for language learners who want to read the Bible. Chinese learners are the current focus, including the creator.

## Product purpose

Help readers study scripture in a language they are learning, with English translations and word definitions available while reading.

## Positioning

Acquiro combines Bible reading with language lookup. Chinese is the current focus. Ancient Greek and Latin remain deferred in the native app.

## Operating context

Readers browse scripture by verse or paragraph, consult English translations, and look up unfamiliar words. Search and saved verses help readers return to passages. Saved verses retain their references and original text across app restarts.

## Capabilities and constraints

- iOS 26.4 or later only. The app uses native Swift ([ADR 0003](docs/adr/0003-native-swift-rewrite.md)). Android and web are out of scope; a separate native Kotlin app is the route if Android is wanted later.
- Bible texts and bundled dictionaries support offline reading and lookup. Optional AI services and external dictionary links can use the network.
- Chinese reading uses the CUV 1919, with the Deuterocanon from the Chinese Anglican edition of 1933, and CC-CEDICT. The Deuterocanon has no English yet. English reading offers KJV and BSB. Greek and Latin source assets are retained but are not available in the active app.
- Readers can adjust the font, theme, and reading mode.

## Evidence on hand

The application and bundled data are in `swift/` and `assets/`. See `README.md` for setup and [docs/data-sources](docs/data-sources/README.md) for data sources.

## Planned release scope

The [confirmed personal release scope](docs/personal-release-scope.md) defines the next beta. It adds passage-reference search, recovery refinements, bilingual sharing, saved words with context, and Anki CSV export. These are planned capabilities, not claims about the current build. Keep Listen and optional AI in their current places. Release through TestFlight before an App Store 1.0; Latin remains deferred.

## Product principles

- Keep scripture reading central to language learning.
- Make definitions and English translations available in context.
- Keep Bible reading and bundled dictionary lookup usable offline.
- Keep the reading experience minimal and adaptable.
