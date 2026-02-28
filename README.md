# Move Smart Contract Development Course

A hands-on course for learning [Move](https://move-language.github.io/move/introduction.html) smart contract development. Built for developers with EVM/Solidity experience transitioning to Move-based chains.

Each module contains explained concepts, working contract implementations, and tests. A [Rust gRPC API](rust-api/) demonstrates real-world off-chain integration.

## Prerequisites

- Familiarity with smart contract concepts (Solidity/EVM experience recommended)
- [Sui CLI](https://docs.sui.io/guides/developer/getting-started/sui-install) installed
- [Rust toolchain](https://rustup.rs/) (for the gRPC API module)
- Basic terminal/CLI proficiency

## Modules

| # | Module | Topics |
|---|--------|--------|
| 00 | [Setup](modules/00-setup/) | Environment, CLI installation, project structure |
| 01 | [Fundamentals](modules/01-fundamentals/) | Types, functions, control flow, references |
| 02 | [Ownership & Abilities](modules/02-ownership-abilities/) | `copy`, `drop`, `store`, `key` — resource safety vs. EVM |
| 03 | [Generics](modules/03-generics/) | Type parameters, constraints, phantom types |
| 04 | [Storage & Object Model](modules/04-storage-object-model/) | Objects, ownership types, dynamic fields |
| 05 | [Module Design Patterns](modules/05-module-patterns/) | `init`, capability pattern, visibility, events, OTW |
| 06 | [Testing](modules/06-testing/) | Unit tests, integration tests, coverage, formal verification |
| 07 | [Token Standards](modules/07-token-standards/) | Fungible tokens (`Coin<T>`), NFTs, display metadata |
| 08 | [DeFi Patterns](modules/08-defi-patterns/) | Stablecoin, escrow, flash loans, AMM |
| 09 | [Security](modules/09-security/) | Vulnerability taxonomy, do's & don'ts, audit practices |
| 10 | [Deployment & Upgrades](modules/10-deployment-upgrades/) | Publishing, `UpgradeCap`, versioned migrations, artifacts |
| 11 | [Rust SDK Integration](modules/11-rust-sdk/) | Off-chain interaction, transaction building, event streaming |
| 12 | [CI & Production](modules/12-ci-production/) | GitHub Actions, linting, mainnet deployment checklist |

## Rust gRPC API

The [`rust-api/`](rust-api/) directory contains a working gRPC server wrapping Sui JSON-RPC calls. It demonstrates how a production backend interacts with on-chain Move contracts — object reads, transaction execution, balance queries, and event streaming. See [rust-api/README.md](rust-api/README.md).

## Build & Test

Each module is a standalone Move package:

```bash
cd modules/01-fundamentals
sui move build
sui move test
sui move test --coverage
```

Run all modules:

```bash
./scripts/test-all.sh
```

## CI

GitHub Actions workflow at [`.github/workflows/ci.yml`](.github/workflows/ci.yml) builds and tests every Move package and the Rust API on push and pull request.

## References

- [The Move Book](https://move-book.com/)
- [Move Language Reference](https://move-language.github.io/move/introduction.html)
- [Sui Move Concepts](https://docs.sui.io/concepts/sui-move-concepts)
- [Aptos Move Guide](https://aptos.dev/en/build/smart-contracts)
- [Move Audit Resources](https://github.com/0xriazaka/Move-Audit-Resources)
- [Move Security Guidelines](https://aptos.dev/en/build/smart-contracts/move-security-guidelines)
- [Sui Rust SDK](https://github.com/MystenLabs/sui/tree/main/crates/sui-sdk)

## License

[MIT](LICENSE)
