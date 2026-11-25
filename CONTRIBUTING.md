# Contributing

Contributions are licensed under the [GNU GPL, version 3 or later](LICENSE), including the App Store permission in [COPYING.iOS](COPYING.iOS). By opening a pull request you agree to those terms. No separate agreement is needed.

Before a pull request, read [AGENTS.md](AGENTS.md) and the [Swift conventions](docs/swift-conventions.md), then run:

```sh
swift/verify
```

## Agent skills

Acquiro is developed with AI coding agents, guided by [AGENTS.md](AGENTS.md). The project uses these skill sets, installed globally rather than in this repository:

- [Impeccable](https://impeccable.style) for interface design
- [Matt Pocock's skills](https://github.com/mattpocock/skills) for planning, domain modelling and reviews
- [pstack](https://github.com/pmwoz/t3-pstack) for agent workflows
