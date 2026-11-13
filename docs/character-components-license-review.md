# Character components: distribution review

Reviewed 2026-11-13. This is an engineering inventory, not a legal conclusion or approval to distribute.

Acquiro bundles the unmodified Make Me a Hanzi `dictionary.txt` at the pinned commit documented in `character-components-prototype.md`. The upstream [COPYING](https://github.com/skishore/makemeahanzi/blob/bddc96d41bef78427ed0e034e9f7e31d71fd1b92/COPYING) identifies the dictionary as LGPL-3.0-or-later and cites Unihan and cjklib. Graphics data is not included. The upstream dictionary, source notice and LGPL/GPL texts are in the app assets; More → Acknowledgements provides the notices and license text. The source notice identifies the upstream repository and commit.

The upstream cjklib maintainer noted that character-decomposition data has multiple contributors in a [licensing discussion](https://github.com/cburgmer/cjklib/issues/6). This is a provenance question to investigate, not evidence that the upstream grant is invalid.

The [LGPL v3](https://www.gnu.org/licenses/lgpl-3.0.html) incorporates GPL v3 terms and includes conditions for combined works, modification and replacement in circumstances where those provisions apply. Whether and how these provisions apply to this bundled data and its use by Acquiro needs specialist assessment; do not assume the app is a linked library or that replacement is required solely because the asset is bundled. In particular, the app loads an asset from its signed bundle and offers no user-facing data replacement mechanism. Confirm the actual distribution obligations and technical feasibility before implementing one.

Apple's [standard application EULA](https://www.apple.com/legal/internet-services/itunes/dev/stdeula/) contains an exception for permissions under open-source component licenses. It does not by itself resolve all interaction between the LGPL, signed iOS bundles, App Store distribution and this particular data. Apple's [review guidelines](https://developer.apple.com/app-store/review/guidelines/#intellectual-property) require rights to included material.

Before public distribution, obtain an informed license assessment covering the upstream data's provenance, the license's application to data and application, source and notice delivery, and any required ability to modify or replace the asset under the chosen iOS distribution method. Retain the pinned source and notices in the meantime. Do not treat the in-app acknowledgment as proof that all obligations are satisfied.
