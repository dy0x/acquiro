# iOS testing and release builds

Use Xcode and XcodeGen. `swift/verify` runs Mac package tests and an unsigned iOS device compile. No simulator is needed.

`scripts/build-local` builds and installs Acquiro Dev (`com.dyox.acquiro.dev`) on a physical iPhone. `--build-only` skips installation. Root `build-local` and `swift/build-device` forward to it. Install only when authorized and preserve the existing data container.

`build-testflight` forwards to `scripts/build-testflight`. It archives the native production app (`com.dyox.acquiro`) and exports an IPA without uploading or installing. Use `--unsigned` for an unsigned archive without export. `VERSION`, `BUILD_NUMBER` and `OUTPUT` override defaults; see `--help`. A production install replaces TestFlight and needs separate authorization.

Signed export requires the team's Xcode account, distribution certificate with private key and App Store profile. The previous signed archive succeeded but export failed for missing account/distribution credentials. No upload-ready IPA was produced.

Run `python3 scripts/test-build-testflight.py` to check command construction with fake tools. This does not establish signing or distribution readiness.

Device checks cover offline launch and lookup, saved-state restoration, VoiceOver, large text, microphone permissions, translation setup, background recording and audio routes. Record observed results separately from owner acceptance. Never include API keys in logs or screenshots.

Flutter build and migration rehearsal instructions remain in `archive/flutter-build`. Existing migration fixtures remain supported by Swift.
