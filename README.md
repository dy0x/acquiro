# Acquiro

[![Swift verification](https://github.com/dy0x/Acquiro/actions/workflows/swift.yml/badge.svg)](https://github.com/dy0x/Acquiro/actions/workflows/swift.yml)

An iPhone Bible reader for language learners.

Acquiro helps you read scripture in Chinese with English translations and word definitions close at hand. Bible texts and bundled dictionaries work offline.

## What you can do

- Read the Chinese Union Version with an English translation and look up words as you read.
- Search for verses, save passages and adjust the reading layout, fonts and colours.
- Listen to spoken Chinese, transcribe it and look up words in the transcript.
- Use optional AI tools, image search and links to external dictionaries for further study.

AI services, image search and external dictionary links may require a network connection.

## Project status

Acquiro is a native Swift app for iOS 26.4 and later. Chinese reading on iPhone is the current focus. Greek and Latin are deferred. The retired Flutter app and its history are preserved in `archive/flutter-build`.

The owner accepted Swift parity on 22 November 2026. Production signing and export remain a release gate; outstanding checks and follow-ups are in the [parity audit](docs/swift-parity-audit.md).

## Development

Install Xcode, XcodeGen and Python 3 on a Mac, then run:

```sh
swift/verify
```

This builds the offline dictionary, runs resource and command checks and Swift package tests on macOS, and compiles an unsigned iOS build. Use `swift/verify --fast` to skip the iOS build. See the [Swift conventions](docs/swift-conventions.md) for the project structure and development workflow.

To build and install the Swift development app on a connected iPhone, use `scripts/build-local`. Set `DEVICE` to your device identifier if needed. `scripts/build-local --build-only` skips installation. The development bundle ID shares the existing Flutter Acquiro Dev data container. Signing requires an Apple development team configured for your device. The production TestFlight app uses a separate bundle ID.

`build-testflight` creates a native production archive and IPA without installing or uploading it. See [iOS testing](docs/ios-testing.md) for device builds and distribution.

## Data sources and licences

Acquiro includes Bible texts, dictionaries and fonts from other projects. Each source has its own terms.

| Source | Licence or notes |
| --- | --- |
| Chinese Union Version 1919 | Public domain |
| King James Version | Public domain in the United States; see [text provenance](docs/licenses/kjv-text.md) |
| Latin Vulgate from LukeSmithxyz/vul | Public domain |
| CC-CEDICT | CC BY-SA 4.0, MDBG |
| wty Latin Yomitan dictionary | See the source licence |
| Noto Sans SC and Noto Serif SC | SIL Open Font Licence 1.1 |

See [Greek dictionary licences](docs/licenses/greek-dictionaries.md) and [KJV speech annotations](docs/licenses/kjv-speech.md) for their sources and terms. Check the asset metadata and licence files for other bundled sources.

## AI disclosure

AI coding tools have assisted with Acquiro's development, including code and documentation.
