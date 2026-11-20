# Noto Sans SC and Noto Serif SC

The reader fonts in `assets/fonts` are Google's Noto Sans SC and Noto Serif SC, both
under the SIL Open Font License 1.1. The Flutter app and the Swift app bundle the same
four files; the Swift app references them from `assets/fonts` in `swift/project.yml`
and registers them under `UIAppFonts`.

| File | PostScript name | Copyright (name table) |
| --- | --- | --- |
| NotoSansSC-Regular.ttf | NotoSansSC-Regular | (c) 2014-2021 Adobe, with Reserved Font Name 'Source' |
| NotoSansSC-Bold.ttf | NotoSansSC-Bold | (c) 2014-2021 Adobe, with Reserved Font Name 'Source' |
| NotoSerifSC-Regular.ttf | NotoSerifSC-Regular | (c) 2017-2024 Adobe |
| NotoSerifSC-Bold.ttf | NotoSerifSC-Bold | (c) 2017-2024 Adobe |

The OFL lets the fonts be bundled with software if each copy carries the copyright
notice and the licence. The files' name tables hold the copyright and a link to the
licence (https://openfontlicense.org), not the full text. The Flutter app names the
fonts and the licence in More > Acknowledgements.

The Swift app ships the full text as [ofl-1.1.txt](ofl-1.1.txt): the copyright notices
above, then the OFL 1.1 exactly as SIL publishes it. The licence part was copied from the
`OFL.txt` in Homebrew's `font-noto-sans` 2.015 cask, which is SIL's text; the repository
held no copy before. `swift/project.yml` bundles the file, and More > Acknowledgements
shows it. An AboutKit test checks that it is bundled and complete.

A modified copy of Noto Sans SC, such as a subset, may not use the reserved name
"Source".
