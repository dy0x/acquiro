# Swift rewrite plan

Decision: [ADR 0003](adr/0003-native-swift-rewrite.md). Conventions: [swift-conventions.md](swift-conventions.md).

The Swift app replaces the Flutter app at 1:1 functionality, with a similar look built from native components. This is a personal iPhone tool. Android and web are out of scope. iPad works through adaptive layouts first; dedicated iPad features wait until the iPhone version is satisfactory.

## Process

- Work is grouped into milestones. A milestone is a set of slices. The owner tests at the milestone gate, not after each slice.
- Each slice has its own branch named `swift-rewrite/NN-name`, cut from `swift-native-rewrite`, with its own PR into `swift-native-rewrite`. A slice PR is merged once its checks and review pass. Nothing goes to `master`.
- The owner tests when convenient. Anything built but not yet seen on a phone is tracked in [swift-pending-checks.md](swift-pending-checks.md), and work continues to the next group without waiting.
- A gate is a final PR that is left open for the owner: a build installed on the iPhone, what works, automated results, and a checklist of iPhone checks. The owner merges it.
- UI work is done by Claude Opus 5.5 at medium effort. No simulators. Visual quality, performance and device behaviour are only claimed after they are seen on the device.

## Milestone 1: offline Chinese reader (first iPhone gate)

Goal: an installable app for judging the native reading experience.

| Slice | Content | PR |
| --- | --- | --- |
| 01 foundation | Xcode project, `AcquiroCore` package, verify script, signed install, docs. | #12 |
| 02 bible-data | Book metadata, CUV and BSB parsing, references, integrity tests against the Flutter app's data. | #14 |
| 03 dictionary | CC-CEDICT lookup, offline index built at build time, overrides, frequency, pinyin and tones. | #15 |
| 04 settings-store | Reading position, preferences, theme and font data model, persistence. | #13 |
| 05 identity | The Swift app uses the Acquiro Dev identity; verify guards the production ID. | #16 |
| 06 reader-shell | Book and chapter navigation, the reader with Chinese and English, remembered position. | #17 |
| 07 word-lookup | Tap to look up, definition sheet, pinyin and tone colours. | #19 |
| 08 reader-settings | System and reading themes, accent, fonts, text size, accessibility. | #18 |
| 09 gate-1 | Build, install, checklist ([swift-gate-1.md](swift-gate-1.md)). Left open for the owner. | this PR |

Included in Milestone 1: offline Chinese reading, book and chapter navigation, remembered position, English alongside Chinese, tap-to-lookup definitions, pinyin and tone colours, a System theme and the existing reading themes, the system font by default plus reader font choice (including Chinese fonts), text size and Dynamic Type.

Not in Milestone 1 (these exist in the Flutter app and are still to come): search, saved verses, other languages (Greek, Latin) and English versions beyond the first, audio, transcription and the Listen tab, AI features, external dictionary links, character components, word frequency views, images, settings beyond the reader's.

## Milestone 2: migration

Prove early that saved verses, positions, settings and credentials can carry over. Test a real upgrade from the Flutter Dev build to the Swift build, which share `com.dyox.acquiro.dev`, and repeat it under the production identity in a controlled scenario before any cutover. Never touch the daily TestFlight app during ordinary testing. If Keychain credentials cannot move reliably, document why and provide a re-entry path.

Contract and proposed slices: [swift-migration.md](swift-migration.md).

| Slice | Content |
| --- | --- |
| 12 migration-research | Persistence inventory, Keychain evidence, fixtures and rehearsal protocol. |
| 13 migration-models | Saved verses, study tabs, history and remaining settings stores before their Milestone 3 UI. |
| 14 credentials-store | Legacy Keychain reader and explicit failure states. |
| 15 migration-runner | Recoverable import, checkpoints, conflict handling and transcript adapter. |
| 16 migration-status | Inspect counts, unresolved records, retry and credential presence without secrets. |
| 17 gate-2 | Owner-run Dev upgrade and rollback; controlled production rehearsal before cutover. Gate remains open for owner. |

## Milestone 3: remaining functionality

Grouped milestones, each with its own iPhone gate. Likely groups after group A: other languages and versions; audio and Listen; AI and external lookup; the rest of More.

Group A: search, saved verses and More.

| Slice | Content | Status |
| --- | --- | --- |
| 18 search-engine | `SearchKit`: Flutter's verse search over a prebuilt index. Package only. | In progress |
| 19 saved-verses-ui | Saving a verse from the reader, and the saved verses store's add path. | To do |
| 20 search-ui | The Search tab: search tab role, results with highlighted matches, recent searches, and the match highlighted in the opened verse. | This PR |
| 21 more-tab | The More tab: app version, Saved Verses list (open, swipe to remove, undo), Reader settings and Data from the old app, Acknowledgements with the full OFL text, Privacy Policy. | This PR |

Proposed groups for the rest of the word definition panel, from [swift-definition-panel.md](swift-definition-panel.md). All slices below are proposed; numbers after 24 are not reserved and the owner has not agreed the order.

Group B (proposed): word study, offline.

| Slice | Content | Status |
| --- | --- | --- |
| 24 definition-panel-research | Inventory of the Flutter word panel and a grouping of what is left. Documentation only. | This PR |
| 26 word-audio-core | `WordAudioKit`: Mandarin voice selection and a speaker protocol. Package, plus a small `AVSpeechSynthesizer` adapter. Branch `swift-rewrite/28-word-audio-core`. | This PR |
| 25 components-data | `ComponentsKit`: character components from the bundled Make Me a Hanzi data, with licence notices. Package only. Branch `swift-rewrite/27-components-data`. | This PR |
| 27 study-links | External dictionary links (Pleco, Wiktionary, MDBG) in `DictionaryKit` and the `plecoapi` query scheme. Branch `swift-rewrite/29-study-links`. | This PR |
| 28 panel-sections | Section state in `LookupModel` (the picker appears once a second section exists), Save verse in the verse context header, and External sources under Meaning. Branch `swift-rewrite/31-panel-sections`. | This PR |
| 29 characters-ui | The Characters section: the segmented section picker (Meaning, Characters), component chips with the radical marked, Flutter's notes and unavailable states, the standalone-entry alert, and load failure with Retry. Branch `swift-rewrite/32-characters-ui`. | This PR |
| 30 word-audio-ui | The pronounce button beside the reading (tap again to stop; a failed play is an alert with Flutter's message, including where to download a voice), and More → Audio: every Mandarin voice best first with the choice saved, Preview voice and "Add more voices". Branch `swift-rewrite/33-word-audio-ui`. | This PR |
| 31 gate-4 | iPhone gate for group B. Left open for the owner. | Proposed |

English versions. The owner needs only the CUV and the KJV; the Swift app has the BSB and no KJV. Slice numbers here follow the order work was started and may be renumbered when group B is scheduled.

| Slice | Content | Status |
| --- | --- | --- |
| 26 kjv-parser | `KJVParser` in `BibleKit`, `BibleVersion.kjv`, and tests against the Flutter parser's output (identical except Mal 4:6, which drops a stray heading). Package only; licence notes in [licenses/kjv-text.md](licenses/kjv-text.md). | This PR |
| 30 english-versions-ui | Bundle `kjv.txt`, the KJV in Acknowledgements, an English version picker in reader settings (KJV default, as in Flutter; BSB the alternative), and reading and search with the chosen version, switched without a relaunch. One English version at a time; Flutter can show several. | This PR |

Later groups (proposed, slices and order to be confirmed): group C, AI tools in the panel (parsers, provider core, Apple on-device model, AI settings, panel UI, gate); group D, images (search core, UI, gate). Other languages, Listen and the rest of More stay as listed above.

### Before any release

The Privacy Policy shown in More (`assets/legal/privacy_policy.txt`) is the Flutter app's, and it is false for the Swift app: saved verses are kept between launches, API keys will be stored in the Keychain, and the Listen, AI and network features it describes are not built yet. Rewrite it before any release build.

## Later milestones

3. **The rest of Milestone 3.** The groups after group A, each with its own iPhone gate.
4. **Parity and release readiness.** Feature parity, offline behaviour, accessibility, migration and release checks before proposing to retire the Flutter app.
5. **iPad.** Dedicated iPad features after the iPhone experience is satisfactory.
