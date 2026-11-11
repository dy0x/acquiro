# Native tab bar experiment

Branch: `dev/liquid-glass` in an isolated Codex worktree. Updated with local `dev/ios-transcription` commit `5751fdc` on 2026-10-13.

The iOS bottom bar uses UIKit's `UITabBar` through a Flutter platform view. UIKit supplies the system appearance on iOS 26 and its older appearance on earlier systems. No third-party glass dependency is added. Flutter navigation remains responsible for the four tabs and repeated-tab reset. The native bar stays available in the reader and slides below the screen on downward reading scrolls, returning on upward scrolls. Other platforms retain the existing Flutter bar.

Bible screens extend behind navigation when no recording banner is showing, so book names and reading text remain behind the glass. Other screens, including Listen, reserve the full navigation height. Recording keeps the existing stacked banner layout. Native icon colors follow the app's semantic colors and light/dark brightness.

The old chapter toolbar is replaced with 48-point themed circular previous/next chapter buttons above the native bar, including cross-book transitions. Arrows and navigation share one visibility state and the same slide distance, duration, and curve; both move below the screen rather than resizing in place. Verse and paragraph reading modes include trailing space so the last verse can clear the controls.

Before merging, check on an iPhone running iOS 26:

- All four tabs and tapping the selected tab to return to its root.
- Floating glass appearance and background sampling over scrolling Flutter content.
- Last list items remain accessible above the bar and home indicator.
- Reader hides the glass bar and chapter arrows on downward scroll and restores them on upward scroll; active recording and return-to-transcript controls remain usable.
- Light, sepia, dark, AMOLED, and system themes, VoiceOver, larger text, and Reduce Transparency.

Flutter analysis and the existing 92 tests passed. The new Swift platform view also passed an independent simulator SDK type check. This does not establish visual fidelity or device behaviour.
