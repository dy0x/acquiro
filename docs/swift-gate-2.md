# Gate 2: migration rehearsal

> **Waived by the owner on 2026-11-20.** The owner is the only user, has no data worth carrying over from the Flutter app, and chose to skip this rehearsal. The migration code (#23 to #27) is merged and tested on the Mac with fixtures, but it has not been proved on a phone, and the Keychain question (can the Swift app read API keys the Flutter app saved?) is still open. Keep this checklist: run it before replacing the TestFlight app if anyone else's data would need to carry over. Until then, API keys are simply entered again in the Swift app.

This gate proves that your data carries over from the Flutter app to the Swift app. It runs on the **Acquiro Dev** identity (`com.dyox.acquiro.dev`) with throwaway data. The TestFlight app is not touched at any point. The full protocol and the reasoning are in [swift-migration.md](swift-migration.md); this page is the short version for you.

The migration code is verified on the Mac with realistic fixtures. Nothing below has been seen on a phone: whether your saved verses, settings, search history and API keys really survive an in-place upgrade is exactly what you are testing.

## Phase A: fill the Flutter Dev app with test data

Claude installs the Flutter Dev build first (it uninstalls the Swift Dev build, then runs `./scripts/build-flutter-device`). Then, in **Acquiro Dev** on the phone:

1. **Saved verses.** Hold Genesis 1:1, choose Save verse. Hold John 3:16, choose Save verse. Open More → Saved Verses to confirm both are there.
2. **Search history.** Search for `grace`, then search for `光`.
3. **Reader settings.** Open reader settings and set: theme Sepia, accent Plum, font Serif, Chinese text size 24, English text size 18. Turn on show English alongside, pinyin and tone colours.
4. **Fake API keys.** Open More → AI API and save these two throwaway strings, exactly as written. They are not real keys and nothing should be sent anywhere:
   - OpenAI: `FAKE-MIGRATION-OPENAI-NOT-A-KEY`
   - DeepSeek: `FAKE-MIGRATION-DEEPSEEK-NOT-A-KEY`

   Then force-quit and reopen the app and check both are still shown as saved.
5. **Optional extras** (they widen the test, skip them if you want a fast pass): add Genesis 1:1 and John 3:16 as study tabs if the reader offers it; switch the language to Latin, then Greek, then back to Chinese; set the English versions to ASV then KJV.

Write down anything you want to compare later (the two verse texts as shown, your tab order, the search order). Tell Claude when Phase A is done.

## Phase B: install the Swift build over it

Claude runs `swift/build-device`, which installs the Swift build over Acquiro Dev. Do not uninstall Acquiro Dev yourself. Then open the app and check:

- [ ] The app opens on the book list and reading works as before.
- [ ] Reader settings opens a **Data from the old app** row. Open it. The overall state reads complete (or says what is still pending).
- [ ] **Saved verses:** 2 imported. **Search history:** 2 imported, newest first (`光`, then `grace`).
- [ ] **Reader settings:** the theme is Sepia, accent Plum, font Noto Serif, Chinese size 24, English size 18, with English, pinyin and tone colours on. The reader looks like that without you touching anything.
- [ ] **API keys:** both show as found. Under Advanced, tap **Check rehearsal keys (fake test keys only)**: both should say matches.
- [ ] **Kept for later** shows only things the Swift app cannot use yet (for example the Latin or Greek choice if you changed it). Nothing is listed under broken records.
- [ ] Force-quit and reopen twice: the counts stay the same, nothing doubles.
- [ ] Change one setting in Swift (for example the theme), reopen: your change stays and the status does not re-import over it.
- [ ] The settings button shows no warning dot (the dot only appears when an import is partial or failed).

If the API keys show as **needs attention**, **phone locked**, or an access error with a status number, write down the exact wording and number and tell Claude. That is the one result that decides whether keys can carry over or need re-entering.

## Rollback

If something looks wrong, tell Claude. It reinstalls the Flutter Dev build in place; your Flutter data is never changed by the migration, so it is still there. Do not uninstall the app yourself: an uninstall can delete the data.

## After the gate

If everything above passes, the migration rehearsal on Acquiro Dev is done. What remains before replacing the TestFlight app is a controlled rehearsal under the production identity, with options and a recommendation in the "Controlled production cutover options" section of swift-migration.md. That needs a decision from you; nothing is installed under the production identity before then. The temporary rehearsal key check is removed once keys are proven.
