# Acquiro

Acquiro is a native Swift iOS Bible reader for language learners. Bible reading and bundled dictionary lookup work offline. Optional AI and external dictionary features use the network.

- For development, read [Swift conventions](docs/swift-conventions.md), [ADR 0003](docs/adr/0003-native-swift-rewrite.md) and [the rewrite plan](docs/swift-rewrite-plan.md). Run `swift/verify` before a PR. Use a `feature/<name>` branch (`fix/<name>` for a bug fix) targeting `master`. UI work uses Claude Opus 5.5 at medium effort.
- For product scope, read [PRODUCT.md](PRODUCT.md).
- For verification or Bible text changes, read [verification](docs/agent-verification.md). For device builds and release commands, read [iOS testing](docs/ios-testing.md). Never boot simulators.
- For migration, read [the migration runner](docs/swift-migration-runner.md). Preserve legacy import fixtures and source data.
- For historical Flutter behaviour, consult `archive/flutter-build` and [the parity audit](docs/swift-parity-audit.md). Flutter is retired from the active branch.

Report automated results and device checks separately. Install on a physical device only when authorized; ordinary testing uses the Dev identity.

## Agent skills

- For issue tracker operations, read [docs/agents/issue-tracker.md](docs/agents/issue-tracker.md).
- For triage labels, read [docs/agents/triage-labels.md](docs/agents/triage-labels.md).
- For domain terminology and decisions, read [docs/agents/domain.md](docs/agents/domain.md).
