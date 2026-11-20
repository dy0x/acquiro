# Synthetic Flutter migration fixtures

`flutter-observer.json` was captured on the host by a temporary Flutter test on 2026-11-20. It used SharedPreferences.setMockInitialValues({}), a ProviderContainer with the real PrefsObserver, and the real saved verse, bookmark, search and reading preference providers. The temporary test passed and was removed. No capture script is shipped.

The test saved Gen 1:1 then John 3:16 with synthetic original text, added John 3:16 then Gen 1:1 tabs, searched grace then 光, selected sepia and serif, set base size 24 and enabled pinyin. It exported prefs.getKeys()/get() with the plugin's flutter. prefix restored. This proves the Dart observer/model encodings, not an iOS write.

`flutter-observer.plist` is an XML plist derived from that JSON using Python plistlib, preserving integer 2/1, real 24.0 and Boolean true. The pinned native plugin stores these typed values directly in UserDefaults. A scratch host Swift PropertyListSerialization check verified these types and decoded the nested JSON strings. This is a representative domain snapshot, not a byte-for-byte copy of an iPhone preferences file. Key order and plist serialization are not migration contracts.

Expected results: two saved records in Gen/John order with text unchanged; two tabs in John/Gen order; search history [光, grace]; theme sepia; font serif; base size 24; pinyin true. All missing preferences use the legacy defaults when the importer identifies a legacy installation. No credentials or personal data are included.
