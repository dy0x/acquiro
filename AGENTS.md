# Acquiro

Acquiro is an iOS-focused Bible reader for language learners. Bible reading and bundled dictionary lookup should work offline. Optional AI and external dictionary features can use the network.

The repository holds two apps. The Flutter app (`lib/`, `ios/`) is the reference and the current production app. The native Swift rewrite (`swift/`) is replacing it, on `swift-native-rewrite` and `swift-rewrite/*` branches, never `master`. Check which one a task is about before reading the rest.

- For the Swift rewrite, read [docs/adr/0003-native-swift-rewrite.md](docs/adr/0003-native-swift-rewrite.md), [docs/swift-rewrite-plan.md](docs/swift-rewrite-plan.md) and [docs/swift-conventions.md](docs/swift-conventions.md). Run `swift/verify` before a PR. Each slice gets its own `swift-rewrite/NN-name` branch and PR into `swift-native-rewrite`; milestone gates are left open for the owner. UI work uses Claude Opus 5.5 at medium effort.
- For the Flutter app: for reader, navigation, theme, and Bible data conventions, read [docs/agent-conventions.md](docs/agent-conventions.md).
- For product goals and supported platforms, read [PRODUCT.md](PRODUCT.md).
- For the Liquid Glass overhaul, read [docs/liquid-glass-plan.md](docs/liquid-glass-plan.md) and [GLOSSARY.md](GLOSSARY.md). Work on the `glass-overhaul` branch, never `master`.
- For verification, device testing, and changes to Bible text, read [docs/agent-verification.md](docs/agent-verification.md).
- For iPhone testing and release checks, read [docs/ios-testing.md](docs/ios-testing.md). For transcription testing, read [docs/ios-transcription-testing.md](docs/ios-transcription-testing.md).

For the Flutter app, run `flutter pub get` to install dependencies, `flutter analyze` to check the code, and `flutter test` to run the tests. Report what you tested and any device checks that remain.
