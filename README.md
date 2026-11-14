# Acquiro

Acquiro is an iOS-focused Flutter Bible reader for language learners. It supports Chinese, Ancient Greek, and Latin reading with English translations and word lookup. Chinese is the current focus; Greek and Latin are alpha features.

Bible reading and bundled dictionary lookup work offline. Optional AI services and external dictionary links use the network. Settings persist across restarts. Saved verses currently remain in memory for the app session.

## Getting started

Install Flutter and Xcode, then run:

```bash
flutter pub get
flutter run
```

The Bible texts, dictionaries, and fonts declared in `pubspec.yaml` are in the repository. See [the project layout](docs/project-layout.md) for data and development files.

Run the checks with:

```bash
flutter analyze
flutter test
```

For iPhone testing, see [the iOS testing guide](docs/ios-testing.md). The `build-local` and `build-testflight` scripts use specific device or build settings; inspect them before use.

## AI disclosure

AI coding tools have assisted with Acquiro's development, including code and documentation.

## Data sources and licences

| Source | Licence |
|---|---|
| Chinese Union Version 1919 | Public domain |
| King James Version | Public domain |
| Latin Vulgate from LukeSmithxyz/vul | Public domain |
| CC-CEDICT | CC BY-SA 4.0, MDBG |
| wty Latin Yomitan dictionary | See the source licence |
| Noto Sans SC and Noto Serif SC | SIL Open Font Licence 1.1 |

See [Greek dictionary licences](docs/licenses/greek-dictionaries.md) for Greek sources. Check the asset metadata and licence files for other bundled sources.

KJV speech annotations use GPL-marked CrossWire data. See [license, provenance and bundled corresponding source](docs/licenses/kjv-speech.md).
