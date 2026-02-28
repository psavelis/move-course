# Module 00 — Environment Setup

This module covers installing the toolchain, configuring your editor, and understanding the Move package layout.

## Install Sui CLI

The Sui CLI includes the Move compiler, test runner, and client for interacting with Sui networks.

```bash
# macOS / Linux
curl -fLsS https://sui.io/install.sh | sh

# Verify installation
sui --version
sui client --version
```

> **🔶 Aptos**: Install the Aptos CLI separately via `curl -fsSL "https://aptos.dev/scripts/install_cli.py" | python3` or `brew install aptos`. The Aptos CLI provides `aptos move build`, `aptos move test`, and `aptos move publish`. See [Aptos CLI docs](https://aptos.dev/en/build/cli).

## Configure Sui Client

```bash
# Connect to testnet (interactive setup)
sui client new-env --alias testnet --rpc https://fullnode.testnet.sui.io:443
sui client switch --env testnet

# Create a new address (or import existing)
sui client new-address ed25519

# Request testnet tokens
sui client faucet
```

## Install Rust Toolchain

Required for the Rust gRPC API module and for building Sui from source.

```bash
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
rustup update stable
```

## Editor Setup

### VS Code

Install the **Move Analyzer** extension for syntax highlighting, go-to-definition, and diagnostics:

- [Move Analyzer (Sui)](https://marketplace.visualstudio.com/items?itemName=mysten.move) — recommended
- [Move Analyzer (MoveBit)](https://marketplace.visualstudio.com/items?itemName=MoveBit.sui-move-analyzer)

> **🔶 Aptos**: Use the [Aptos Move Analyzer](https://marketplace.visualstudio.com/items?itemName=MoveBit.aptos-move-analyzer) extension instead.

## Move Package Structure

Every Move package follows this layout:

```
my_package/
├── Move.toml          # Package manifest (name, dependencies, addresses)
├── sources/           # Production module source files
│   └── my_module.move
├── tests/             # Test-only modules (compiled only during `sui move test`)
│   └── my_module_tests.move
└── build/             # Compiler output (gitignored)
```

### Move.toml

The package manifest declares the package name, edition, dependencies, and named addresses:

```toml
[package]
name = "my_package"
edition = "2024.beta"

[dependencies]
Sui = { git = "https://github.com/MystenLabs/sui.git", subdir = "crates/sui-framework/packages/sui-framework", rev = "framework/testnet" }

[addresses]
my_package = "0x0"
```

| Field | Purpose |
|-------|---------|
| `name` | Package identifier; used as the first segment in `module name::module_name` |
| `edition` | Move language edition. `2024.beta` enables modern syntax (required visibility, `public(package)`, receiver syntax) |
| `[dependencies]` | External packages. `Sui` framework is the standard dependency for Sui Move |
| `[addresses]` | Named addresses. `"0x0"` is a placeholder replaced at publish time with the actual on-chain package address |

> **🔶 Aptos**: The `Move.toml` format is the same, but the framework dependency differs:
> ```toml
> [dependencies.AptosFramework]
> git = "https://github.com/aptos-labs/aptos-framework.git"
> rev = "mainnet"
> subdir = "aptos-framework"
> ```

## CLI Cheat Sheet

| Command | Description |
|---------|-------------|
| `sui move new <name>` | Scaffold a new Move package |
| `sui move build` | Compile the package |
| `sui move build --lint` | Compile with linter warnings |
| `sui move test` | Run all tests |
| `sui move test --coverage` | Run tests and generate coverage report |
| `sui move test -f <name>` | Run tests matching `<name>` |
| `sui client publish` | Publish the package to the active network |
| `sui client call --package <ID> --module <MOD> --function <FN>` | Call an on-chain function |

## References

- [Sui Installation Guide](https://docs.sui.io/guides/developer/getting-started/sui-install)
- [Sui Client CLI Reference](https://docs.sui.io/references/cli/client)
- [Move.toml Reference](https://docs.sui.io/concepts/sui-move-concepts/packages)
- [Aptos CLI Reference](https://aptos.dev/en/build/cli)
- [The Move Book — Getting Started](https://move-book.com/before-we-begin/install-sui.html)

---

Next: [Module 01 — Fundamentals →](../01-fundamentals/)
