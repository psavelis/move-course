# Module 09 — Security & Audit Practices

Move eliminates entire vulnerability classes that plague Solidity (reentrancy, integer overflow in arithmetic, uninitialized storage). But it introduces its own set of risks. This module covers the full vulnerability taxonomy, do's and don'ts, and audit resources.

## What Move Eliminates

| Vulnerability | EVM Status | Move Status | Why |
|---------------|------------|-------------|-----|
| Reentrancy | Common | Impossible (Sui) | No callbacks, no external calls during execution |
| Integer overflow (arithmetic) | Historical | Impossible | VM aborts on overflow for `+`, `-`, `*`, `/` |
| Uninitialized storage | Possible | Impossible | All struct fields must be initialized |
| Type confusion | Runtime checks | Compile-time | Phantom generics + abilities |
| Double-spend | Logic bug | Impossible | `Coin<T>` has no `copy` ability |
| Token loss (accidental) | Logic bug | Impossible | `Coin<T>` has no `drop` ability |

> **⚠️ Exception**: Left shift `<<` does **not** abort on overflow. Use with caution.

> **🔶 Aptos**: Reentrancy is now possible via function values (Move 2.2+). The VM provides some locking guarantees, but auditors should review callback patterns carefully.

## What Move Does NOT Eliminate

### 1. Access Control Bugs

The most common vulnerability in Move contracts. The capability pattern helps, but misuse leads to privilege escalation.

**Don't:**
```move
// BAD: anyone can call this
public fun admin_action(registry: &mut Registry) {
    registry.is_paused = true;
}
```

**Do:**
```move
// GOOD: requires AdminCap proof
public fun admin_action(_cap: &AdminCap, registry: &mut Registry) {
    registry.is_paused = true;
}
```

### 2. Ability Misuse

Granting wrong abilities to token types undermines the entire safety model.

**Don't:**
```move
// BAD: tokens with `copy` can be duplicated (infinite money)
public struct BadToken has key, store, copy { id: UID, value: u64 }

// BAD: flash loan receipt with `drop` can be discarded (no repayment)
public struct BadReceipt has drop { amount: u64 }
```

**Do:**
```move
// GOOD: no `copy` — token cannot be duplicated
public struct Token has key, store { id: UID, value: u64 }

// GOOD: no abilities — must be consumed via repay()
public struct FlashReceipt { amount: u64, fee: u64 }
```

### 3. Arithmetic Precision

Division truncates (rounds down). Attackers can exploit this to make fees round to zero.

**Don't:**
```move
// BAD: fee rounds to zero for small amounts
let fee = amount / 1000;  // amount=999 → fee=0
```

**Do:**
```move
// GOOD: round up to prevent zero-fee exploitation
let fee = (amount * fee_bps + 9999) / 10000;
// Or: enforce minimum
assert!(fee >= MIN_FEE, E_FEE_TOO_LOW);
```

### 4. Front-Running

Move transactions are not immune to front-running. Shared object transactions go through consensus and are ordered by validators.

**Mitigations:**
- Use commit-reveal patterns for sensitive operations.
- Implement slippage protection on swaps (see AMM in Module 08).
- Combine operations into single PTBs where possible.

### 5. Oracle Manipulation

Same risk as EVM. Never rely on a single price source.

**Do:**
- Use multiple oracles with a tiered design (primary + fallback).
- Implement staleness checks on oracle data.
- Use TWAP (Time-Weighted Average Price) for on-chain price feeds.

### 6. Shared Object Contention

Shared objects require consensus, creating potential bottlenecks and ordering attacks.

**Mitigations:**
- Minimize shared object usage — prefer owned objects when possible.
- Use owned-object patterns for user-specific state.
- Be aware that validators control transaction ordering for shared objects.

## Do's and Don'ts Checklist

### Do

- ✅ Use the capability pattern for all privileged operations.
- ✅ Make tokens non-copyable and non-droppable.
- ✅ Use `public(package)` instead of `public` for internal functions.
- ✅ Validate all arithmetic edge cases (zero inputs, MAX values).
- ✅ Round fees **up** (ceiling division) to prevent zero-fee attacks.
- ✅ Implement pause functionality for emergency response.
- ✅ Use `assert!` with named error constants for all preconditions.
- ✅ Test with `#[expected_failure]` for all error paths.
- ✅ Emit events for all state-changing operations.
- ✅ Use `entry` for randomness-consuming functions (prevents test-and-abort).
- ✅ Design for upgradeability from day one (versioned shared objects).

### Don't

- ❌ Give `copy` to any value representing an asset or currency.
- ❌ Give `drop` to receipts, tickets, or obligations that must be honored.
- ❌ Expose `ConstructorRef`, `TransferRef`, or `UpgradeCap` in public functions.
- ❌ Use `public` visibility when `public(package)` or `entry` suffices.
- ❌ Iterate over unbounded, publicly-appendable vectors.
- ❌ Trust client-supplied timestamps — use `sui::clock::Clock`.
- ❌ Use `<<` (left shift) without explicit overflow guards.
- ❌ Store secrets or private keys in on-chain objects.
- ❌ Rely on a single oracle for price data.

## Security Tools

| Tool | Provider | Purpose |
|------|----------|---------|
| [Sui Move Analyzer](https://www.movebit.xyz/analyzer) | MoveBit | Static analysis for Sui Move |
| [Move Scanner](https://www.movebit.xyz/scanner) | MoveBit | Automated vulnerability detection |
| [Move Prover](https://aptos.dev/en/build/smart-contracts/prover) | Aptos | Formal verification |
| [Sui Fuzzer](https://github.com/FuzzingLabs/sui-fuzzer) | FuzzingLabs | Fuzz testing for Move contracts |

## Audit Resources

- [Move Audit Resources](https://github.com/0xriazaka/Move-Audit-Resources) — curated list of audit reports, tools, and security blog posts
- [Zellic — Top 10 Aptos Move Bugs](https://www.zellic.io/blog/top-10-aptos-move-bugs/)
- [Zellic — Move Fast Break Things](https://www.zellic.io/blog/move-fast-break-things-part-1/)
- [OtterSec — Auditor's Introduction to Move](https://osec.io/blog/2022-09-06-an-auditors-introduction-to-move)
- [Aptos Move Security Guidelines](https://aptos.dev/en/build/smart-contracts/move-security-guidelines)
- [SharkTeam — Move Security Analysis Series](https://www.sharkteam.org/)

## Source Code

See [`sources/access_control.move`](sources/access_control.move) for secure access control patterns and [`sources/secure_math.move`](sources/secure_math.move) for safe arithmetic. Tests in [`tests/security_tests.move`](tests/security_tests.move) demonstrate both vulnerable and secure patterns.

## References

- [Move Security Guidelines](https://aptos.dev/en/build/smart-contracts/move-security-guidelines)
- [Move Audit Resources](https://github.com/0xriazaka/Move-Audit-Resources)
- [Sui Object Safety](https://docs.sui.io/concepts/sui-move-concepts/packages#object-and-package-versioning)
- [CertiK — Move Prover Analysis](https://www.certik.com/resources/blog/2wSOZ3mC55AB6CYol6Q2rP-formal-verification-the-move-language-and-the-move-prover)

---

← [Module 08 — DeFi Patterns](../08-defi-patterns/) · [Module 10 — Deployment & Upgrades →](../10-deployment-upgrades/)
