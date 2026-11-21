# iOS testing and build variants

Local Flutter commands default to `dev` through `default-flavor` in `pubspec.yaml`.

| Variant | Home Screen name | Bundle ID | Icon |
| --- | --- | --- | --- |
| dev | Acquiro Dev | com.dyox.acquiro.dev | A with DEV banner |
| production | Acquiro | com.dyox.acquiro | Original Acquiro icon |

Both apps can coexist. Settings and bookmarks are separate; existing production data is not migrated into Dev. A local production install replaces the TestFlight installation because they share an identity.

## Build scripts

Swift development targets master. `scripts/build-local` builds and installs Swift Dev on a physical iPhone; `--build-only` skips installation. Root `build-local` and `swift/build-device` forward to it. The Flutter instructions below remain for reference and migration rehearsals.

Run `./scripts/build-flutter-device` to install and launch the Dev release build on iPhone `00008150-000C09C92693401C`. It uses the Dev flavor so it can coexist with TestFlight.

Run `./build-testflight` to archive the native Swift app under the production identity and export an App Store Connect IPA without installing or uploading it. `--unsigned` produces only an unsigned archive. `BUILD_NUMBER` defaults to YYYYMMDD; use YYYYMMDD.1 for another build that day. `VERSION` defaults to 0.1.0. Check both against App Store Connect before distribution. See `scripts/build-testflight --help` for signing prerequisites and output paths. Ordinary Swift builds still use Dev.

The Flutter commands below are retained as the reference until owner parity acceptance.

## Local testing

```sh
flutter run
flutter run --flavor dev
flutter run --flavor dev --release
```

Use debug for fast edits and hot reload. Use local release for standalone use and performance checks. Add `-d DEVICE_ID` when multiple devices are available.

## TestFlight

```sh
flutter build ipa --flavor production --build-number NEXT_BUILD_NUMBER
```

Replace NEXT_BUILD_NUMBER with an unused increasing number. Upload the resulting archive using Xcode Organizer, or the IPA using Transporter. Building does not upload automatically. Always specify production for distribution: an unqualified build defaults to Dev too.

## Xcode

Open `ios/Runner.xcworkspace`. Select the shared `dev` or `production` scheme. Each has Debug, Profile and Release configurations. The legacy Runner scheme remains production; use the named schemes for new work.

The Dev bundle ID needs its own development provisioning profile. With the existing Apple team selected, Xcode automatic signing can register/provision it on the first signed build. No separate App Store Connect app is needed for local Dev use.

## Implementation

Names and icons come from build settings, not runtime detection. All Dev build modes keep the Dev identity, including release mode. CocoaPods maps both variants to their matching debug/release settings. Android flavors are not configured.

Reference: https://docs.flutter.dev/deployment/flavors-ios

## API credentials

OpenAI and DeepSeek keys use the iOS Keychain through `flutter_secure_storage`.
On first launch after this change, plaintext preference keys are deleted without
migration; users must enter them again in More → AI API. Dev and production use
separate bundle identities and default Keychain access groups.

On an iPhone, verify key save, restart, replacement and removal in both flavors.
Check that a storage failure shows a generic message and preserves the active key.
Verify More → Audio and the word lookup voice picker, large text and VoiceOver.
Do not record keys in screenshots or diagnostic output.
