# Liquid Glass overhaul plan

Historical Flutter reference. Commands and source paths below refer to `archive/flutter-build`. For current development use `swift/verify` and docs/swift-conventions.md. Existing unchecked device results remain historical, not passes.

> The Swift rewrite ([ADR 0003](adr/0003-native-swift-rewrite.md)) supersedes this plan for new work. It stays as the record of the Flutter app's overhaul.

Decisions are in [ADR 0001](adr/0001-flutter-host-with-glass-bridge.md) and [ADR 0002](adr/0002-ios-26-minimum.md); terms are in [GLOSSARY.md](../GLOSSARY.md).

## Settled

- Flutter stays the host. Glass comes through a thin Bridge: Flutter owns routes, reading state and actions; UIKit only presents controls and returns typed results, including explicit cancel and error.
- iOS 26 minimum. Android stays a live target on Google Play.
- Menus, action sheets and simple alerts become Glass surfaces.
- If the proof of concept passes, the easy sheets (saved verses, acknowledgements, voice picker) become real SwiftUI sheets. Flutter versions stay for Android.
- Other sheets and the reader stay Flutter surfaces with a Platform skin: matching glass on iOS, Material 3 on Android. The definition panel and the reader stay Flutter for now.
- All four reading themes and five accents stay.
- All work goes on one separate branch, never `master`; the owner builds from that branch. Nothing is committed to `master` automatically.
- No simulators. Each slice ends with an iPhone check.
- Android is not built or checked during the overhaul. Any drift is handled in the Android slice.
- The word-data conversion is out of this overhaul.

## Slices

Each slice is its own commit series on the overhaul branch.

1. **Dependencies and imports.** Replace `package:flutter/material.dart` and `cupertino.dart` with `material_ui` and `cupertino_ui` (95 warnings). Check that third-party packages work, add a compatibility bridge if needed, and verify existing screens on iPhone.
2. **iOS 26 floor.** Raise the deployment target in the Xcode project. Verify the build on iPhone.
3. **Decision docs.** Commit GLOSSARY.md, the ADRs and this plan. Update PRODUCT.md (Android on Play, iOS 26) and `docs/agent-conventions.md`. The floor landed in slice 2.
4. **Proof of concept (gate).** Disposable, on iPhone. An anchored menu from a Flutter sheet and a destructive alert from a branch route. Check navigating away, cancelling, an open keyboard, large text and repeated presentation. If it fails, stop and fall back to Flutter-only styling. *Result (iPhone log): alerts work from root, branch and nested routes and from a sheet, including the busy path and leaving a screen mid-alert; the platform-view menu button works inside a sheet; opening a menu from code does not.*
5. **Bridge foundation.** Inventory every popup site first. Then a thin presenter with typed requests and results. Android falls back to Material.
6. **Convert menus.** In three steps: the 5 dropdowns become native menu buttons, the 2 action sheets become `UIAlertController` action sheets, and the 3 simple alerts become `UIAlertController` alerts. The 2 dialogs with custom content stay Flutter.
7. **Easy real sheets.** Saved verses, acknowledgements, voice picker as SwiftUI sheets, with data through the Bridge. Only if slice 4 passed.
8. **Platform skin (iOS).** Concentric radii, capsule controls, SF Symbols, inset grouped lists, system spring motion, for the remaining Flutter surfaces. Order: More, Search, Listen, pickers, sheets, reader last.
9. **Acceptance matrix (gate).** Representative combinations during each slice, then a full pass before the overhaul is done: four themes by five accents over real scripture, VoiceOver, large text, reduced transparency, Chinese word taps, and offline reading.
10. **Android.** When the phone arrives: flavors, signing, Kotlin versions of transcription, on-device AI and TTS, the Material 3 skin. Measure the compressed Play bundle (about 274 MB of assets) before deciding on asset delivery.
11. **Cleanup sweep.** Dead code, leftover Material controls on iOS paths, remaining lints. Keep the non-iOS fallbacks.
12. **Revisit.** The medium sheets one at a time, the Swift migration, and the word-data conversion. The conversion should cover both the BSB and KJV generators, inventory every Bible version's format first, and check text and annotations for equivalence.

Audit fixes continue on their own branches. Slices that touch the reader wait for the daily-use audit.

## Open items

- DESIGN.md is recorded after slice 9, from what shipped.
