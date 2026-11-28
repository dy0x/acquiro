# iOS testing and release builds

Use Xcode and XcodeGen. `swift/verify` runs Mac package tests and an unsigned iOS device compile. No simulator is needed.

`scripts/build-local` builds and installs Acquiro Dev (`com.dyox.acquiro.dev`) on a physical iPhone. `--build-only` skips installation. Install only when authorized and preserve the existing data container.

`scripts/build-testflight` archives the native production app (`com.dyox.acquiro`) and exports an IPA without uploading or installing. Use `--unsigned` for an unsigned archive without export. `VERSION`, `BUILD_NUMBER` and `OUTPUT` override defaults; see `--help`. A production install replaces TestFlight and needs separate authorization.

Signed export requires the team's Xcode account, distribution certificate with private key and App Store profile. The previous signed archive succeeded but export failed for missing account/distribution credentials. No upload-ready IPA was produced.

Run `python3 scripts/test-build-testflight.py` to check command construction with fake tools. This does not establish signing or distribution readiness.

Device checks cover offline launch and lookup, saved-state restoration, VoiceOver, large text, microphone permissions, translation setup, background recording and audio routes. Record observed results separately from owner acceptance. Never include API keys in logs or screenshots.

Flutter build and migration rehearsal instructions remain in `archive/flutter-build`. Existing migration fixtures remain supported by Swift.

## Build storage

Build entry points run `scripts/build-storage.py` before generating build outputs. The minimum free-space planning budgets are 2 GiB for fast verification, 8 GiB for full verification or Dev builds, and 12 GiB for archives and export. These are conservative starting budgets, not measured peak guarantees. Custom output volumes are checked too.

Run `python3 scripts/build-storage.py report` to list disposable caches in this checkout. After stopping active builds, `python3 scripts/build-storage.py clean` removes only those listed package and DerivedData caches. The next build regenerates them. Archives and IPA exports are retained: inspect `swift/build/testflight` and any custom `OUTPUT` directory and remove only task outputs you no longer need. Source assets and migration fixtures are never cleanup targets.

CI runs `swift/verify --fast` on the Xcode 27 runner with Xcode 27.2 pinned for pull requests and pushes to master, including resource inputs and release-command tests. Full unsigned iOS compilation remains part of local `swift/verify`.

## Selected device tests

After device installation/testing is authorized, run `scripts/device-test AcquiroUITests/ListenUITests/testName` (multiple selectors are accepted). It selects the single paired physical iPhone or takes `--device UDID`, builds signed Debug tests incrementally in `swift/build/DeviceTestDerivedData`, and retains a unique result bundle under `swift/build/results`. `--derived PATH` selects an existing cache. `--reuse` runs `test-without-building`: use it only when that cache already contains signed tests for the current source and device. Unsigned VerifyDerivedData cannot be reused for execution. `--result PATH` chooses a new result bundle path. `--dry-run --device UDID` prints the command without touching a phone.

This command installs and launches Acquiro Dev through Xcode's test runner; it preserves the app container. It does not grant device authorization. Host command-construction checks run through `swift/verify`; physical execution remains separate evidence.
