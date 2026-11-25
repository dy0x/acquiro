# Project layout

- `assets/data/`: bundled Bible texts, dictionaries, and frequency data. `chinese_blcu_frequency_yomitan/` contains the general Chinese BLCUmixed frequency rankings used in word definitions; `chinese_cuv_frequency_yomitan/` contains Bible-specific rankings. Keep each dataset's `index.json` for its title and attribution.
- `assets/images/`: runtime images, including the current app icon.
- `docs/design/reference-images/`: earlier logo drafts, retained for design history and excluded from the app bundle.
- `docs/data-sources/`: data attribution and licensing notes.
- `swift/`: native app, package tests, resource generator and verification command.
- `tool/`: shared dictionary import utilities, icon vector sources and historical KJV reconciliation data.
- `scripts/build-local`: Swift physical iPhone build and install.
- `scripts/build-testflight`: native production archive and export.

Flutter code and build tools are preserved on `archive/flutter-build`. Shared assets, licences, migration fixtures and historical documentation remain on the active branch.
