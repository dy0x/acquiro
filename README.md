# Acquiro

[![Swift verification](https://github.com/dy0x/acquiro/actions/workflows/swift.yml/badge.svg)](https://github.com/dy0x/acquiro/actions/workflows/swift.yml)
[![Join the TestFlight beta](https://img.shields.io/badge/TestFlight-join_beta-0D96F6?logo=apple&logoColor=white)](https://testflight.apple.com/join/AhnmQCFY)

Acquiro is an iPhone Bible reader for language learners. You read the Chinese Union Version with an English translation beside it and tap any word for its definition. Reading and dictionary lookup work offline.

![Acquiro reading John 3 with the KJV beside the Chinese, the hold-a-word popup for 来, and the definition sheet for 法利赛人](docs/screenshots/readme-hero.jpg)

## Features

- Read the Chinese Union Version alongside the KJV or the Berean Standard Bible.
- Tap a word to see its pinyin, definitions, frequency and character parts.
- Search verses, save passages and words, and change the layout, fonts and colours.
- Listen to spoken Chinese, transcribe it and look up words in the transcript.
- Get AI explanations of a word from Apple's on-device model on supported iPhones. It runs locally, works offline and sends nothing off your iPhone.
- Optionally use OpenAI or DeepSeek with your own key, image search and external dictionary links. These need a network connection.

## Status

Acquiro is a native SwiftUI app for iOS 26.4 and later. The supported Bible catalogue is Chinese CUV with English KJV and BSB; Latin is deferred. The release plan is a public TestFlight beta followed by an App Store release after daily-use verification. See the [confirmed release scope](docs/personal-release-scope.md) for planned refinements. The retired Flutter app is preserved on the `archive/flutter-build` branch.

## Development

You need a Mac with Xcode, XcodeGen and Python 3. Run the checks with:

```sh
swift/verify
```

This builds the offline dictionary, runs the resource checks and Swift package tests on macOS, and compiles an unsigned iOS build. `swift/verify --fast` skips the iOS build.

To build and install the development app on your iPhone, run `scripts/build-local`. It uses your one paired iPhone, or the device in `DEVICE` if you set it. `--build-only` builds without installing. Signing needs an Apple development team set up for your device.

`scripts/build-testflight` creates a production archive and IPA without uploading it. See [iOS testing](docs/ios-testing.md) for details, and the [Swift conventions](docs/swift-conventions.md) for the project layout and workflow.

## Licence

Acquiro is free software under the [GNU General Public License, version 3 or later](LICENSE). [COPYING.iOS](COPYING.iOS) permits distribution through the App Store. See [CONTRIBUTING.md](CONTRIBUTING.md) to contribute.

The Bible texts, dictionaries and fonts come from other projects and keep their own licences. See [data sources and licences](docs/data-sources/README.md).

## AI disclosure

Acquiro is written with help from AI coding agents, including its code and documentation.
