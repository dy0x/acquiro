---
status: superseded by 0003-native-swift-rewrite.md
---

# Flutter stays the host; Liquid Glass comes through a Bridge

Acquiro keeps Flutter as the app's host and draws Liquid Glass through the Bridge. Tab bar, floating buttons, menus, action sheets and simple alerts become Glass surfaces. The simplest sheets (saved verses, acknowledgements, voice picker) become real SwiftUI sheets once a proof of concept passes on an iPhone. The other sheets and the reader stay Flutter surfaces with a Platform skin. We are deferring the move to Swift. Android stays a live target, and Swift would make it a second full build.

Further native exceptions are allowed one surface at a time, and each must pass an iPhone test first. The definition panel and the reader are not candidates for now.

## Considered options

- **Swift becomes the Shell, Flutter becomes content.** Gives glass everywhere with no popup-hiding workaround, but forces a rewrite of navigation, deep links and shared state, and makes Android a separate app.
- **Separate SwiftUI app, cut over at once.** Same Android cost, and nothing is shared until cutover.
- **Skip (Swift to Compose).** Could share Swift logic with Android, but it does not cover the reader's custom text or the speech and on-device AI features, and it has not been tried here.
- **UIKit sheet hosting a second Flutter view.** Rejected: one Flutter engine drives one view controller at a time, and UIKit sheet drags conflict with Flutter scrolling.

Revisit after an Android build exists on a real device.

## Consequences

Glass surfaces drawn as platform views must hide while Flutter popups are open (`popupRouteDepth`), because a popup's backdrop blur cannot sample across a native view. Each new such Glass surface adds to that work. Alerts and action sheets are presented by UIKit above Flutter and worked from branch routes and from a Flutter sheet on an iPhone. A `UIMenu` cannot be opened from code with public API: three attempts failed, so an anchored menu must be a platform-view menu button (a `UIButton` with a `UIMenu`), which did render and work inside a Flutter sheet.

Every real SwiftUI sheet needs a defined way to receive its data and return changes, and Android keeps the Flutter version, so each one is maintained twice.
