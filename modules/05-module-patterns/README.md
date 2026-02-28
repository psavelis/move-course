# Module 05 — Module Design Patterns

Production Move contracts rely on a small set of well-established patterns for initialization, access control, and inter-module communication. These are the equivalents of OpenZeppelin's `Ownable`, `AccessControl`, and event patterns in Solidity.

## Module Initializer (`init`)

Every Move package can include a special `init` function that runs **exactly once** at package publication time. It is the constructor for your entire package.

```move
fun init(ctx: &mut TxContext) {
    // Create admin capabilities, shared state, etc.
    transfer::transfer(
        AdminCap { id: object::new(ctx) },
        tx_context::sender(ctx),
    );
}
```

Key rules:
- `init` runs only on the first publish — **not** on upgrades.
- It must have the signature `fun init(ctx: &mut TxContext)` or `fun init(witness: OTW, ctx: &mut TxContext)`.
- It is always private (no visibility modifier).
- It cannot be called from other functions.

> **🔶 Aptos**: Uses `fun init_module(account: &signer)` instead. The `signer` parameter provides the publishing account's authority.

## Capability Pattern

Instead of Solidity's `require(msg.sender == owner)` runtime checks, Move uses **capability objects** — unique objects whose possession proves authorization.

```move
/// Whoever owns this object is the admin.
public struct AdminCap has key, store {
    id: UID,
}

/// Requires AdminCap as proof of authorization.
/// The `_cap` parameter is never read — its presence in the
/// signature is the access check.
public fun admin_only_action(_cap: &AdminCap, registry: &mut Registry) {
    // caller has proven they own the AdminCap
}
```

Advantages over Solidity's `onlyOwner` modifier:
- **No storage lookups.** The check is structural (the object is a transaction input), not a runtime `SLOAD`.
- **Transferable.** Admin rights can be transferred by transferring the cap object.
- **Composable.** Multiple caps can represent different permission levels.
- **Irrevocable by design.** Destroying the cap permanently removes the privilege.

## One-Time Witness (OTW)

A pattern for proving that a function runs only once — during `init`. The OTW is a struct named after the module (UPPERCASED) with only `drop`:

```move
/// OTW — struct name matches module name in UPPERCASE.
/// Has only `drop`. The framework passes it to `init` exactly once.
public struct MY_MODULE has drop {}

fun init(witness: MY_MODULE, ctx: &mut TxContext) {
    // `witness` proves this is the initial publication.
    // Used by coin::create_currency, display::new, etc.
}
```

The OTW is consumed during `init` and can never be created again. This is how the Sui framework ensures a coin type (`Coin<MY_TOKEN>`) can only be registered once.

## Visibility Rules

| Modifier | Who Can Call | Use Case |
|----------|-------------|----------|
| `fun` (private) | Same module only | Internal logic, helpers |
| `public(package) fun` | Any module in the same package | Shared internal utilities |
| `public fun` | Any module in any package | Public API (composable) |
| `entry fun` | Transactions only (CLI/SDK) | User-facing actions; not composable from other Move code |

Best practice: **start with the most restrictive visibility and widen only when needed.** An `entry` function that should be composable? Make it `public`. A helper that only your package needs? Use `public(package)`.

> **🔶 Aptos**: Uses `friend` module declarations with `public(friend) fun` in place of `public(package)`. The 2024 edition replaces this with `public(package)` on both chains.

## Events

Move events are emitted with `sui::event::emit()` and are indexed off-chain by RPC nodes:

```move
use sui::event;

public struct ItemCreated has copy, drop {
    item_id: ID,
    creator: address,
    value: u64,
}

public fun create_item(ctx: &mut TxContext) {
    // ...
    event::emit(ItemCreated {
        item_id: object::id(&item),
        creator: tx_context::sender(ctx),
        value: 100,
    });
}
```

Event structs must have `copy` and `drop`. They are not stored on-chain — they exist only in the transaction's event log (similar to Solidity `emit`).

> **🔶 Aptos**: Uses `event::emit(MyEvent { ... })` from `aptos_framework::event`. Same concept, slightly different import path.

## Source Code

See [`sources/capability.move`](sources/capability.move) for the AdminCap and Registry pattern with events, and [`tests/patterns_tests.move`](tests/patterns_tests.move) for tests.

## References

- [Sui — Module Initializer](https://docs.sui.io/concepts/sui-move-concepts/init)
- [The Move Book — Capability Pattern](https://move-book.com/programmability/capability.html)
- [The Move Book — One-Time Witness](https://move-book.com/programmability/one-time-witness.html)
- [Sui Events](https://docs.sui.io/concepts/events)
- [Move Reference — Visibility](https://move-language.github.io/move/modules.html)
- [Move Security Guidelines — Function Visibility](https://aptos.dev/en/build/smart-contracts/move-security-guidelines)

---

← [Module 04 — Storage & Object Model](../04-storage-object-model/) · [Module 06 — Testing →](../06-testing/)
