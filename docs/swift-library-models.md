# Slice 13 storage API

`LibraryKit` depends on `SettingsKit` and `BibleKit`. Neither depends on LibraryKit.
No code reads a Flutter domain, Keychain, files or transcript sessions.

## Inventory destinations

| Logical inventory keys | Destination |
| --- | --- |
| themeMode, accent, fontStyle, readingMode | Existing ReaderSettings; LegacyReaderValues.decode maps plain indexed values |
| fontSize, englishFontSize, parallelMode, showPinyin, toneColoring | Existing ReaderSettings; LegacyReaderValues.decode validates types and reports clamping |
| targetLang | SettingsKit.ExtendedSettings.language, including unavailable Hebrew |
| englishBibleVersions, englishBibleVersionOrder, englishBibleVersion | ExtendedSettings.englishVersions and englishVersionOrder; legacy index fallback only when modern list is absent |
| blurTranslation, wordsOfJesusMode, readerGuidanceDismissed, premiumEnabled | ExtendedSettings; premiumEnabled conveys no entitlement |
| transcriptFontSize, transcriptEnglishFontSize, transcriptShowPinyin, transcriptToneColoring, transcriptShowTranslation, transcriptTranslationMode | ExtendedSettings transcript fields; finite sizes retain their original range |
| aiProvider, openAiModel, deepSeekModel | ExtendedSettings AI fields; unknown provider uses apple with raw diagnostic |
| mandarinVoiceId | ExtendedSettings.mandarinVoiceId; installed-voice validation waits until use |
| savedVerses | LibraryKit.ReferenceCollection with kind savedVerses |
| readerBookmarks | LibraryKit.ReferenceCollection with kind studyTabs |
| searchHistory | LibraryKit.SearchHistory |
| openAiApiKey, deepSeekApiKey, esvApiKey | Excluded; CredentialsKit and the migration runner own credential handling |
| readingPosition | Existing SettingsKit ReadingPosition? unchanged; never derived from tabs |

## Calling and persistence

`StoredValue` accepts JSON/plist primitive values via its throwing Any initializer.
The runner supplies logical, unprefixed keys to `ExtendedSettings(values:)` and
`LegacyReaderValues.decode`. ExtendedSettings retains only its explicit allowlist.
`updating` applies subsequent edits through the same validation boundary.

`ReferenceCollection(json:kind:bible:)` accepts nested legacy JSON text.
`ReferenceCollection(source:kind:bible:)` accepts parsed plain values.
`LibraryRecord` retains the raw entry, its source index, original text, optional
reference and reason. Reference IDs ignore text. Duplicates retain the first entry;
diagnostics and the original source retain later entries. Unknown books, invalid
coordinates and unavailable corpus coordinates remain ordered records. Tab limits
count unresolved records as slots; overflow remains in diagnostics and source.
Reordering requires a complete permutation of record IDs.

A nil Bible produces unvalidatedCoordinate for otherwise valid coordinates.
Persistence stores the source and order, then reconstructs validated models on load.
Corpus validation is transient: call `resolving(using:)` after loading with the
selected Bible. This avoids trusting stale resolution against another corpus.
Malformed nested JSON stays a raw string. All persisted input is revalidated on load.

`removing(id:bible:)` drops a record and every source entry the loader reads as the
same reference, so a stored duplicate cannot take its place; unresolved entries always
stay, and other records keep their order. It also returns a `ReferenceRemoval`, which
`restoring(_:bible:)` applies to the store's current contents to put the entries back
where they were, keeping anything saved since. A malformed collection cannot be edited. `savedVerseRows` gives the
Saved Verses list's rows: the Chinese book name and verse ("创世记 1:1"), the saved
text, and a reader location only for references the Chinese Bible has. Records with
no reference stay in the store but have no row.

`togglingSaved(_:bible:)` is the reader's Save verse toggle, as in Flutter. A reference
that is already saved, with any text, is removed along with every stored copy. Otherwise
`{bookAbbr, chapter, verse, text}` is appended with the text the reader shows, unchanged,
and every other entry keeps its place. Study tabs and malformed or non-list collections
cannot be toggled. `ReaderVerse` gives Copy verse's clipboard text (the reference with the
Chinese book name, a newline, then the text) and the menu preview, which cuts the text to
119 characters and an ellipsis when it runs over 120.
`SavedVersesEditor` is how the app's one owner of the store edits it: each edit reads the
store first, never writes over a store it cannot read, and reports a failed write.

`SearchHistory` retains the source list and exposes at most 20 normalized entries.
`adding` puts a new query first. Folding uses locale-independent lowercase and the
Flutter single/double quote substitutions, without diacritic folding.

`CodableStore<Value>` is main-actor confined and has throwing load/save operations.
`UserDefaultsCodableStore` takes a key and injectable UserDefaults suite;
`InMemoryCodableStore` uses the same protocol. Public aliases specialize these for
reference collections, search history and extended settings. Use separate Swift
keys, for example library.savedVerses.v1, library.studyTabs.v1,
library.searchHistory.v1 and settings.extended.v1. Missing values load as nil;
corrupt data throws and stays untouched. The runner owns initialization/conflicts.

The remaining device rehearsal, unsupported-language presentation, transcript
adapter, transactional checkpoints and source-domain discovery belong to later
slices. This slice does not decide those milestone gates.
