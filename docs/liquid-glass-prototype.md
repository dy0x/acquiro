# Native tab bar experiment

Branch: `dev/liquid-glass` in an isolated Codex worktree, based on the committed `dev/ios-transcription` checkout. Uncommitted changes from other chats were not copied.

The iOS bottom bar uses UIKit's `UITabBar` through a Flutter platform view. UIKit supplies the system appearance on iOS 26 and its older appearance on earlier systems. No third-party glass dependency is added. Flutter navigation remains responsible for the four tabs, repeated-tab reset, and hiding navigation in the reader. Other platforms retain the existing Flutter bar.

Content extends behind navigation when no recording banner is showing. Recording keeps the existing stacked banner layout. Native colors follow the app's semantic colors and light/dark brightness.

Before merging, check on an iPhone running iOS 26:

- All four tabs and tapping the selected tab to return to its root.
- Floating glass appearance and background sampling over scrolling Flutter content.
- Last list items remain accessible above the bar and home indicator.
- Reader hides the bar; active recording and return-to-transcript controls remain usable.
- Light, sepia, dark, AMOLED, and system themes, VoiceOver, larger text, and Reduce Transparency.

Flutter analysis and the existing 92 tests passed. The new Swift platform view also passed an independent simulator SDK type check. This does not establish visual fidelity or device behaviour.
