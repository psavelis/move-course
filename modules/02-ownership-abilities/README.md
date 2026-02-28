# Module 02 — Ownership & Abilities

This is the single most important concept separating Move from Solidity. In the EVM, every value can be freely copied, overwritten, and forgotten. In Move, the type system controls these operations through **abilities**.

## The Four Abilities

Every struct in Move can be declared with a combination of four abilities:

| Ability | What It Allows | EVM Analogy |
|---------|---------------|-------------|
| `copy` | Value can be duplicated | Default for all Solidity value types |
| `drop` | Value can be silently discarded | Default for everything in Solidity |
| `store` | Value can exist inside another struct in persistent storage | Values in `mapping` or storage structs |
| `key` | Value can be a top-level persistent object | A deployed contract's storage root |

### Declaring Abilities

```move
// Freely copyable and discardable — behaves like a Solidity struct in memory
public struct Ticket has copy, drop, store {
    event_id: u64,
    seat: u64,
}

// A persistent object — has `key` so it can live at a top-level address.
// Requires `id: UID` as the first field on Sui.
public struct UniqueAsset has key, store {
    id: UID,
    name: String,
    value: u64,
}

// Can only be dropped — cannot be copied or stored. Ephemeral proof.
public struct Receipt has drop {
    amount: u64,
}

// No abilities — the most restrictive. MUST be explicitly unpacked.
// Cannot be copied, dropped, or stored. This is the "hot potato" pattern.
public struct HotPotato {
    value: u64,
}
```

## Resource Safety (Linear Types)

A struct **without `drop`** must be explicitly consumed before the transaction ends. The compiler enforces this — it is impossible to accidentally "lose" such a value. This is the foundation of Move's asset safety.

In Solidity, if you create a token balance in a local variable and never write it back to storage, it simply vanishes. In Move, the compiler rejects this at build time.

```move
// This will NOT compile:
fun bad_example(ctx: &mut TxContext) {
    let asset = UniqueAsset {
        id: object::new(ctx),
        name: string::utf8(b"lost"),
        value: 100,
    };
    // function ends without transferring, storing, or destroying `asset`
    // ERROR: cannot drop a value of type UniqueAsset (no `drop` ability)
}
```

You must do one of:
1. **Transfer it** — `transfer::transfer(asset, recipient)`
2. **Share it** — `transfer::share_object(asset)`
3. **Freeze it** — `transfer::freeze_object(asset)`
4. **Wrap it** — store it inside another struct
5. **Destroy it** — unpack it with a destructor function

## Hot Potato Pattern

A struct with **no abilities at all** must be both created and consumed within the same transaction. The compiler guarantees this — it cannot be stored, copied, or dropped.

This pattern enforces protocol invariants at the type level. Classic use case: flash loan receipts.

```move
public struct FlashReceipt {
    amount: u64,
    fee: u64,
}

// Borrow returns a receipt that MUST be consumed by calling repay()
public fun borrow(pool: &mut Pool, amount: u64): (Coin<SUI>, FlashReceipt) {
    let coin = /* take from pool */;
    let receipt = FlashReceipt { amount, fee: amount / 100 };
    (coin, receipt)
}

// Consuming the receipt — only way to "get rid of" the hot potato
public fun repay(pool: &mut Pool, payment: Coin<SUI>, receipt: FlashReceipt) {
    let FlashReceipt { amount, fee } = receipt;  // unpack (destroy)
    assert!(coin::value(&payment) >= amount + fee, E_INSUFFICIENT);
    // deposit payment back into pool
}
```

In Solidity, flash loan enforcement relies on runtime balance checks in the same transaction. In Move, the type system prevents the receipt from being discarded — the transaction literally cannot finish without calling `repay()`.

## Copy Semantics

When a struct has `copy`, assigning it to another variable duplicates the data:

```move
let ticket1 = Ticket { event_id: 1, seat: 42 };
let ticket2 = ticket1;  // ticket1 is copied, both exist independently

// Without `copy`, this would be a MOVE (ticket1 becomes invalid):
let asset1 = UniqueAsset { id: object::new(ctx), name: ..., value: 100 };
let asset2 = asset1;  // asset1 is MOVED — using asset1 after this is a compile error
```

This is directly analogous to Rust's ownership model. Solidity developers should think of it this way: `copy` types behave like `uint256` (value semantics), while non-`copy` types behave like a unique physical object that can only be in one place at a time.

## Why This Matters for Tokens

In EVM, a token's "scarcity" is enforced by runtime logic in the contract — if there's a bug in the transfer function, tokens can be duplicated or destroyed. In Move:

- A `Coin<T>` struct does **not** have `copy`, so it cannot be duplicated at any level.
- It does **not** have `drop`, so it cannot be silently discarded — every coin must go somewhere.
- The compiler enforces these constraints across all code that touches the type, including third-party modules.

This is a structural guarantee, not a runtime check.

## Ability Combinations in Practice

| Pattern | Abilities | Use Case |
|---------|-----------|----------|
| Value type | `copy, drop, store` | Configs, metadata, intermediate values |
| Persistent object | `key, store` | On-chain objects (NFTs, pools, registries) |
| Owned asset | `key, store` (no `copy`) | Tokens, coins — cannot be duplicated |
| Ephemeral proof | `drop` | Receipts, witnesses — used and forgotten |
| Hot potato | *(none)* | Flash loan receipts, forced callbacks |
| Capability | `key, store` | Admin caps, permissions (covered in Module 05) |

## Source Code

See [`sources/abilities.move`](sources/abilities.move) for working examples of each ability combination and [`tests/abilities_tests.move`](tests/abilities_tests.move) for tests.

## References

- [The Move Book — Abilities](https://move-book.com/move-basics/abilities-introduction.html)
- [Move Reference — Abilities](https://move-language.github.io/move/abilities.html)
- [The Move Book — Struct](https://move-book.com/move-basics/struct.html)
- [Sui Move — Object Model](https://docs.sui.io/concepts/object-model)
- [OtterSec — Auditor's Introduction to Move](https://osec.io/blog/2022-09-06-an-auditors-introduction-to-move)

---

← [Module 01 — Fundamentals](../01-fundamentals/) · [Module 03 — Generics →](../03-generics/)
