# Project layout

- `assets/data/`: bundled Bible texts, dictionaries, and frequency data. `chinese_blcu_frequency_yomitan/` contains the general Chinese BLCUmixed frequency rankings used in word definitions; `chinese_cuv_frequency_yomitan/` contains Bible-specific rankings. Keep each dataset's `index.json` for its title and attribution.
- `assets/images/`: runtime images, including the current app icon.
- `docs/design/reference-images/`: earlier logo drafts and image references, retained for design history and excluded from the app bundle.
- `docs/licenses/`: data attribution and licensing notes.
- `tool/`: development utilities and data-generation scripts. `tool/generate_app_icon.sh` regenerates the production and dev-flavor iOS app icons (light, dark, tinted) and `assets/images/app_icon.png` from the vector source in `tool/app_icon/`.
- `scripts/build-local`: Swift physical iPhone build/install, with root `build-local` compatibility wrapper.
- `scripts/build-flutter-device` and `build-testflight`: Flutter device and distribution builds.

Flutter caches (`build/`, `.dart_tool/`, and generated platform files) are ignored and regenerated as needed. Keep them during development to avoid unnecessary rebuilds. IDE and assistant configuration directories remain in place.

The SQL/XML/ZIP Bible imports in `assets/data/` are ignored source downloads. The app bundles their declared text files, not those downloads. The accompanying HTML, CSS, and signature files are retained as source metadata.
