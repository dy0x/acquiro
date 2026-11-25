---
status: accepted
---

# License Acquiro under GPL-3.0-or-later with an App Store permission

Acquiro's code is licensed under the GNU GPL, version 3 or later, with a short `COPYING.iOS` permission that allows distribution through Apple's App Store. The owner wants anyone who changes and distributes the app to share their source. The App Store's terms add restrictions that the GPL forbids, so a plain GPL app can be pulled when any copyright holder complains, as GNU Go (2010) and VLC (2011) were. The permission is a promise from every copyright holder not to pursue that conflict, and contributions are accepted under it. The wording follows Nextcloud iOS, and KDE Connect iOS and iSH use the same approach.

## Considered options

- **AGPL-3.0.** It adds a duty to share the source with people who use a modified version over a network. Acquiro runs on the phone with no server, so AGPL adds nothing over the GPL here.
- **MPL-2.0.** One file and no App Store conflict, but copyleft covers only the files that were changed, not the whole app.
- **PolyForm Noncommercial.** Bans commercial use, but it is not open source and does not require changes to be shared.
- **MIT, BSD or the Unlicense.** No conflict, but a company could ship a closed version.
- **Plain GPL-3.0, as Immich does with AGPL.** One file, but App Store distribution depends on every contributor never complaining.

## Consequences

- The permission must be in place before the first outside contribution. Adding it later would need every contributor's agreement.
- The licence covers Acquiro's code only. Bundled data keeps its own terms, listed in [docs/data-sources](../data-sources/README.md).
- The permission sits in a separate file, so GitHub still recognises `LICENSE` as GPL-3.0.
