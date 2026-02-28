# Module 10 — Deployment & Upgrades

Publishing Move packages, managing upgrades safely, and understanding build artifacts.

## Package Lifecycle

```
Write Code → Build → Test → Publish → (Upgrade)* → (Freeze)
```

### Build

```bash
sui move build
```

Compiles all modules, runs the bytecode verifier, and produces artifacts under `build/`:

```
build/
├── my_package/
│   ├── bytecode_modules/      # Compiled .mv files
│   ├── source_maps/           # Debug source maps
│   ├── sources/               # Original source (for verification)
│   ├── BuildInfo.yaml         # Build metadata (see below)
│   └── bytecode_modules_publish_order  # Module publish ordering
```

### BuildInfo

`BuildInfo.yaml` contains the exact compiler version, dependency hashes, and build flags used to produce the bytecode. This is critical for:

- **Reproducible builds** — anyone can verify the bytecode matches the source.
- **Source verification** — on-chain source verification services compare `BuildInfo` against the published bytecode.
- **Audit trail** — records the exact dependency versions locked at build time.

### Publish

```bash
sui client publish --gas-budget 100000000
```

Returns:
- **Package ID** — the on-chain address of the published package (immutable once published).
- **UpgradeCap** — a capability object authorizing future upgrades. **Protect this.**

### Upgrade

```bash
sui client upgrade --upgrade-capability <CAP_ID> --gas-budget 100000000
```

Creates a **new** package version. The old version remains on-chain and functional. Existing objects that reference the old package continue working.

## Upgrade Compatibility Rules

| Change | Allowed? | Notes |
|--------|----------|-------|
| Add new modules | ✅ | |
| Add new functions | ✅ | |
| Add new structs | ✅ | |
| Change function implementations | ✅ | Core reason for upgrading |
| Change `public fun` signatures | ❌ | Breaking change for downstream packages |
| Change struct field layouts | ❌ | Existing objects would be invalid |
| Change struct abilities | ❌ | |
| Remove a module | ❌ | |
| Add fields to existing structs | ❌ | Use dynamic fields for extensibility |
| Change private/package fun signatures | ✅ | No external dependents |

> **🔶 Aptos**: Similar compatibility rules apply. Aptos uses `PackageMetadata` for upgrade policies. See [Aptos Package Upgrades](https://aptos.dev/en/build/smart-contracts/book/package-upgrades).

## Upgrade Policies

### Default (Permissive)

The `UpgradeCap` owner can upgrade at any time. Suitable for development; risky for production.

### Immutable (No Upgrades)

Destroy the `UpgradeCap` to make the package permanently immutable:

```move
use sui::package;

entry fun make_immutable(cap: package::UpgradeCap) {
    package::make_immutable(cap);
}
```

Once called, no one can ever upgrade the package. Use this for contracts that should never change (e.g., token definitions).

### Custom Policies

For production, implement governance-controlled upgrades:

```move
/// Only allow upgrades after a timelock period
public struct TimelockPolicy has key {
    id: UID,
    upgrade_cap: UpgradeCap,
    min_delay: u64,
    proposed_at: u64,
}
```

## Versioned Shared Objects

The most important production pattern for upgradeable contracts. Shared objects must version-gate their functions to prevent stale-version access after an upgrade.

```move
const VERSION: u64 = 1;

public struct Counter has key {
    id: UID,
    version: u64,
    value: u64,
}

public fun increment(c: &mut Counter) {
    assert!(c.version == VERSION, E_WRONG_VERSION);
    c.value = c.value + 1;
}

/// Called once after upgrade to migrate state to the new version.
entry fun migrate(c: &mut Counter, cap: &UpgradeCap) {
    assert!(c.version < VERSION, E_NOT_UPGRADE);
    c.version = VERSION;
}
```

**Why this matters:** After upgrading, the old package's functions still exist on-chain. Without version gating, users could call old functions on shared objects, bypassing new logic. The version check ensures only the latest package version's functions can operate on shared state.

## Deployment Checklist

### Pre-Deployment

- [ ] All tests pass (`sui move test`)
- [ ] Build with lint enabled (`sui move build --lint`)
- [ ] Coverage is adequate (`sui move test --coverage`)
- [ ] Error codes are documented and sequential
- [ ] Events are emitted for all state changes
- [ ] Shared objects use version gating
- [ ] `UpgradeCap` recipient is a multisig or governance address
- [ ] Dependencies are pinned to specific revisions (not branches)
- [ ] `init()` function creates all required state correctly

### Post-Deployment

- [ ] Record the Package ID and UpgradeCap ID
- [ ] Verify source on-chain (if a source verification service is available)
- [ ] Test all entry functions against the live deployment
- [ ] Set up monitoring for emitted events
- [ ] Store `UpgradeCap` in a secure multisig wallet
- [ ] Document the upgrade procedure for the team

## Source Code

See [`sources/versioned.move`](sources/versioned.move) for a complete versioned shared object pattern and [`tests/upgrade_tests.move`](tests/upgrade_tests.move) for migration tests.

## References

- [Sui Package Upgrades](https://docs.sui.io/concepts/sui-move-concepts/packages/upgrade)
- [Sui Custom Upgrade Policies](https://docs.sui.io/concepts/sui-move-concepts/packages/custom-policies)
- [The Move Book — Package Upgrades](https://move-book.com/concepts/packages.html)
- [Aptos Package Upgrades](https://aptos.dev/en/build/smart-contracts/book/package-upgrades)
- [Sui Source Verification](https://docs.sui.io/concepts/sui-move-concepts/packages/source-verification)

---

← [Module 09 — Security](../09-security/) · [Module 11 — Rust SDK Integration →](../11-rust-sdk/)
