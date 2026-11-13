# Reading UX improvement plan

Status: confirmed for implementation. Derived from the navigation, lookup, reading, settings, search and listening critiques and the user's decisions. Source reviews do not establish iPhone appearance or VoiceOver behavior.

## Order of work

Fix correctness and data retention first, then accessibility and recovery, then settings clarity. Keep interface copy short and apply the unslop skill to new or changed text.

## Saved verses and study tabs

- Persist the saved-verse library across restarts. Keep each saved item's original book, chapter, verse and text when the reading language changes. Preserve existing items through state updates.
- Keep Saved Verses accessible when empty and explain briefly how to save. Make removal update the open list immediately and offer Undo.
- Keep study tabs distinct from saved verses: four reorderable tabs for quick study navigation, persisted across restarts. Improve naming and accessible removal; do not add a separate tab library or Undo requirement.

## Reading and passage navigation

- Keep book → chapter → verse navigation; do not add shortcuts in this work.
- Add clear, actionable loading/error recovery without losing navigation.
- Preserve the word preview's current hold-to-show, release-to-dismiss behavior. Constrain it to the safe viewport for narrow screens, large text and long definitions. Keep the existing definition tool order and labels.
- Improve VoiceOver names and actions for word lookup, chapter/verse choices, bookmark controls and settings. Review large text, safe areas, touch targets and both themes. Verify actual behavior on iPhone; source-only findings are hypotheses until tested.

## Search and recovery

- Invalidate obsolete searches immediately when input changes or clears so delayed responses cannot replace current results.
- Add user-initiated retry for AI and transcript load failures; preserve the selection, existing text and recordings. Avoid automatic repeated network requests.
- Clarify transcript translation resource states: ready, downloading and failed, with concise next steps. Do not change recording behavior.

## KJV and ESV

- Remove ESV from the app, including reader/search service, settings, credentials and relevant documentation.
- Make KJV the default English version for new installs, first in settings, and the fallback when removal leaves an ESV-only selection. Preserve other existing non-ESV selections and their order. Default English search and parallel reading use KJV unless another version is selected. Explain the requirement to keep an English version selected.
- Remove the stored ESV API key. Breaking changes are acceptable, but avoid silently altering unrelated saved preferences.

## Settings and credentials

- Move word-audio settings from AI API to a dedicated Audio entry in More; retain the in-context voice picker.
- Store OpenAI and DeepSeek API keys securely. Clear old keys in preferences and require re-entry; do not migrate their values. Never expose keys in logs or error messages. Clearly handle secure-storage failure.

## Verification and release

- Add focused tests for saved-verse persistence and removal/Undo, delayed search results, preference defaults and ESV removal, credential clearing/storage, retry behavior, and relevant accessibility semantics. Run flutter pub get, flutter analyze and flutter test.
- Test on a physical iPhone before claiming native behavior: VoiceOver word selection and controls, large text, small-screen popup bounds, both reader modes/themes, offline KJV, settings, audio, transcript resource states, and retry with data preserved. Use the iOS testing guides and preserve recordings and reading state.
- The existing components data licensing review remains separate. Do not interpret this plan as clearance for public iOS distribution.

## Out of scope

Navigation shortcuts, changing study tabs to session-only, changing the hold-to-preview gesture, redesigning the definition tool row, Anki export, WEB, and the deferred internet-features switch.
