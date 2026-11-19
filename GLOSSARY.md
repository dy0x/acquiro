# Acquiro

An iOS-first Bible reader for language learners, with bundled lookup that works offline. This glossary covers the language used to talk about how the interface is built.

## Language

**Glass surface**:
A control or bar drawn by iOS itself as Liquid Glass, such as the tab bar, a floating button, a menu or an alert.
_Avoid_: Native control, native widget, glass effect

**Flutter surface**:
Anything drawn by Flutter, including content that matches the look of a Glass surface without being one.
_Avoid_: Dart UI, custom widget

**Platform skin**:
The per-platform styling of Flutter surfaces: matching Liquid Glass on iOS, Material 3 on Android. Layout, type and reading themes are shared.
_Avoid_: Theme (that means the reading themes), adaptive style

**Shell**:
The part of the app that owns navigation: the tab bar, navigation bars, sheets, menus and alerts. Content screens sit inside it.
_Avoid_: Chrome, scaffold, frame

**Bridge**:
The contract through which Flutter asks iOS to show a Glass surface and receives its events back.
_Avoid_: Plugin, platform channel, native plugin
