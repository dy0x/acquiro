# Verification

Choose checks that cover the behavior changed. Add focused tests for changes to Bible text, parsing, segmentation, or persistence when automated tests can check the behavior. Extend an existing test when it covers the same behavior.

For reader changes, consider which languages, reading modes, themes, text sizes, and navigation paths are affected. Check the relevant combinations.

Inspect visual changes in the app when possible. Widget tests do not establish that a screen looks or behaves as intended.

Test microphone use, speech recognition, translation performance, battery use, and heat on a physical iPhone before claiming they work as intended. Report device checks that remain alongside automated results.

Before installing or resetting an app, identify the target device and build flavor. Preserve recordings, reading state, and other user data during testing. Check the existing iPhone testing guides for device and release procedures.

Update or remove documentation when a change makes it inaccurate. During migrations, reviewers compare `PRODUCT.md` capability claims with the active app configuration and bundled resources. Retained source assets alone do not establish an available feature. Document decisions and constraints that are difficult to find in the code.
