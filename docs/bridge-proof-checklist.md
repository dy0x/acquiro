# Bridge proof of concept: iPhone checklist

Historical Flutter reference. Commands and source paths below refer to `archive/flutter-build`. For current development use `swift/verify` and docs/swift-conventions.md. Existing unchecked device results remain historical, not passes.

This is the gate for slice 4 of [liquid-glass-plan.md](liquid-glass-plan.md). It tests whether native UIKit alerts and menus can be presented safely from Flutter routes and sheets.

The proof code is on the throwaway branch `glass-overhaul-poc`, not on `glass-overhaul` or `master`. Build and run that branch on an iPhone running iOS 26 or later, then open **More → Developer → Bridge proof (temporary)**. Each button runs one check and writes timestamped lines to a log. Tap **Copy log** after each pass and paste it back.

## Passes

1. **Normal pass, light theme**
   - Branch route: run the destructive alert and choose each action. Run "alert, then leave this screen after 3 seconds" and do not touch the alert; the screen should close with the alert still up, then the alert should disappear. Run "present the alert 5 times in a row" and answer all five; the log should say the busy path is OK. Push the second screen and show the alert from there.
   - Flutter sheet: open the sheet, then use the Voice menu button (approach A), "Show menu (approach B)" and "Show destructive alert".
2. **Keyboard open.** In the sheet, tap the text field, then repeat the three sheet controls. Also swipe the sheet down while a menu is open.
3. **Largest text.** Turn on Larger Accessibility Sizes at the maximum (Settings → Accessibility → Display & Text Size → Larger Text). Repeat the alert and the sheet checks. Text should stay readable and unclipped, and the Voice button should grow taller.
4. **Dark mode, then the sepia theme** (More → Settings). Repeat the alert and sheet checks. The alert and menu should match the theme and show the accent colour.
5. **Repeat quickly.** Tap each sheet control many times in a row, and close the sheet while a menu is open.

## What to report

- The copied log from each pass, and screenshots of anything that clips, flickers or lands in the wrong place.
- Whether the approach B menu appeared next to its button. Approach B uses no documented public call, so it may report `menu-did-not-open`; that is an acceptable result.
- If the log says `busy` after a hot restart, fully quit and relaunch the app.

## Decision

The gate passes if alerts and the approach A menu button behave correctly in every pass. If they do not, slices 5 to 7 stop and the plan falls back to Flutter-only styling. Approach B only decides how an anchored menu is opened, so its failure alone does not fail the gate.
