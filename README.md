# Acquiro

Acquiro is a native Swift iOS Bible reader for language learners. The owner accepted parity on 22 November 2026. `archive/flutter-build` preserves the retired Flutter app and its history. Production signing and export remain a release gate.

Bible reading and bundled dictionary lookup work offline. Optional AI and external dictionary features use the network.

## Development

Install Xcode and XcodeGen. Run `swift/verify` for Mac package tests and an unsigned iOS device build, without simulators. See [Swift conventions](docs/swift-conventions.md) and [the rewrite plan](docs/swift-rewrite-plan.md).

`scripts/build-local` builds, installs and launches Swift **Acquiro Dev** on the physical iPhone. Override `DEVICE` as needed; `--build-only` skips install and launch. Root `build-local` and `swift/build-device` are compatibility wrappers. Install only when requested: it replaces Flutter Dev using `com.dyox.acquiro.dev` and its existing data container. TestFlight keeps `com.dyox.acquiro`.

`build-testflight` forwards to `scripts/build-testflight` for a native production archive and IPA export. It does not install or upload. See [iOS testing](docs/ios-testing.md).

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
