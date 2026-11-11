# iOS testing and build variants

Local Flutter commands default to `dev` through `default-flavor` in `pubspec.yaml`.

| Variant | Home Screen name | Bundle ID | Icon |
| --- | --- | --- | --- |
| dev | Acquiro Dev | com.dyox.acquiro.dev | A with DEV banner |
| production | Acquiro | com.dyox.acquiro | Original Acquiro icon |

Both apps can coexist. Settings, bookmarks and saved verses are separate; existing production data is not migrated into Dev. A local production install replaces the TestFlight installation because they share an identity.

## Root scripts

Run `./build-local` to install and launch the Dev release build on iPhone `00008150-000C09C92693401C`. It uses the Dev flavor so it can coexist with TestFlight.

Run `./build-testflight` to build the production IPA. Edit `BUILD_NUMBER=2` near the top of that script before your next upload, choosing a number higher than your last uploaded build. The script does not increment it automatically or upload the app. Keep `1.0.0` in `pubspec.yaml` while testing that release.

Both scripts run from the project directory and accept extra Flutter arguments.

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

## Verification (2026-10-13)

Unsigned Dev iOS build passed. The built app plist confirms `com.dyox.acquiro.dev` and `Acquiro Dev`. Xcode resolves production to `com.dyox.acquiro`, `Acquiro`, and `AppIcon`. Physical-device installation, Dev provisioning and a production archive/upload have not been verified for this change.
