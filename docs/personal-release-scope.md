# Personal release scope

Status: scope confirmed, 25 November 2026. This is the implementation brief from the completed interview, not a record of implemented features.

## Settled decisions

- Keep the current Listen and optional AI features in their current places.
- Keep Latin deferred until the owner has a concrete use. The supported Bible catalogue remains CUV, KJV, and BSB.
- Keep the name Acquiro and describe it as a Chinese–English Bible reader.
- Release through TestFlight beta before an App Store 1.0, after the owner's daily-use checks pass.
- Define feature completeness around the owner's personal use. Public release readiness is a separate assessment.
- Add minimally invasive passage-reference recognition to Search.
- Recognize Chinese and English book names and common abbreviations, including `约3:16`, `John 3:16`, and `Jn 3:16`. Support chapters and single verses. Show a Go to result above ordinary text matches in the existing Search screen.
- Label capped search results so the displayed count does not imply completeness.
- Add recovery actions for failed loading states while preserving existing data and context.
- Add bilingual copy and share.
- Preserve existing Copy and Share. Add explicit Copy with English and Share with English actions using the selected English translation and its version label.
- Add a saved-word list and export for importing saved vocabulary into Anki.
- Each saved-word entry opens with the word by itself, its pinyin and definition, followed by its saved context.
- Keep one entry per word and pronunciation, with multiple saved contexts. Export one card using the first saved context.
- Export an Anki-compatible CSV through the share sheet for AnkiMobile or desktop import. Saving to Files is also supported. Verify the generated file in Anki before claiming compatibility.
- Use recognition cards: Chinese word on the front; pinyin, meanings, original Chinese passage, and its reference or source on the back.
- Large text and VoiceOver checks are outside the owner's requested personal verification scope. Their behavior remains unverified; this decision does not establish accessibility readiness.
- GPL-3.0-or-later with the existing App Store permission remains the recorded licensing direction in ADR 0004.

## Delivery order and acceptance

1. Complete the owner's separately invoked architecture assessment against this scope. Preserve existing features and user data.
2. Add reference recognition, capped-result labels, and loading recovery. Verify valid and invalid references, chapter and verse boundaries, ordinary text search, and preservation of context and data during retry. A capped result set must not appear exhaustive.
3. Add explicit bilingual copy and share. Verify the passage, selected English version, reference, and version label. Preserve the original actions.
4. Add saved words with persistent definitions and contexts, then Anki export. Verify persistence after relaunch, grouping by word and pronunciation, multiple contexts, and export of one recognition card per entry using its first context. Repeated saves of the same context must not duplicate it. Preserve Chinese text and safely encode punctuation and line breaks in CSV.
5. Run appropriate automated checks and the owner's focused physical-iPhone checks. Cover offline launch and lookup, navigation, restoring place after relaunch, saved verses and words, Search to reader, recovery, bilingual sharing, and actual CSV import into AnkiMobile. Check a repeated import for unwanted duplicate cards. Report automated evidence separately from device evidence.
6. Prepare the TestFlight beta through the existing release workflow. Public distribution still requires the existing signing, bundled-data licensing, and release checks. App Store submission follows a satisfactory beta.

Search and sharing can be implemented independently. Anki export depends on the saved-word model. Any parallel implementation must coordinate shared lookup and library surfaces; this document does not dispatch agents.

The source critique established candidates for improvement, not rendered or device behavior. No fresh automated or device verification was performed during this interview.

## iPad

Status: scope confirmed, 25 November 2026, in an interview. Nothing here is implemented.

- The iPad is for the owner's own use and is judged on the owner's iPad. The beta build is already universal; this scope makes it correct and adds a regular-width layout.
- Order: after step 5, the iPhone device checks, and before App Store submission. The TestFlight beta may carry the adaptive fixes.
- Layout follows size class (compact or regular width), never `UIDevice`. Support portrait, landscape, Split View and Slide Over. The iPhone layout must not change, and the compact-or-regular rule has host tests.
- Shell: `TabView` with `.tabViewStyle(.tabBarOnly)`: a floating tab bar at the top on iPad, no sidebar (the owner found the sidebar wasted space, 15 December 2026). The same four destinations; no new top-level navigation.
- Reader: a readable-width cap on the text column, centred, as a host-tested value. At regular width with Show English on and the Verse layout, side-by-side verses: one scroll, a row per verse, English first or Chinese first by setting (English first by default, #173), each column capped. Paragraph layout stays Chinese only. Compact width keeps English under each verse. The study-tab strip is unchanged.
- Definition: a side panel at regular width, on the right by default or on the left by setting (#173); a bottom sheet at compact width.
- Other screens: minimum adaptation only (readable width, sensibly sized sheets). The share sheet and Anki export need an anchor on iPad and are called out on the owner checklist.
- Verification: host tests for layout rules, plus an iPad owner checklist covering portrait, landscape, Split View and Slide Over. No simulators. Report automated and device results separately.
- Deferred past 1.0: hardware-keyboard shortcuts, Pencil, multi-window, and a Mac app. The size-class rule keeps the Mac option open; no Mac target, Catalyst or Designed-for-iPad work before 1.0.
- Release checklist: at App Store submission, decide whether the iPad app is available on Apple-silicon Macs. Recommended off until the Mac app exists; this is a store setting, not code.

## Scope boundaries

No Latin or Greek release, in-app spaced repetition, Anki account integration, audio or image card export, reverse cards, pinyin search, or new top-level navigation is planned for this beta. iPad scope is in the iPad section above. Reference ranges are deferred. Keep Listen and AI as they are. This brief does not authorize an architecture rewrite or deployment.

## Relationship to earlier plans

This scope concerns the active native Swift app. The historical Flutter reading UX plan excluded navigation shortcuts and Anki export; both are now accepted for this scope. The interview is complete. The owner plans to invoke a separate architecture improvement skill next; no application code was changed during the interview.
