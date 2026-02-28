# Module 04 — Storage & Object Model

In Solidity, all persistent state lives in contract storage slots — key-value mappings tied to a contract address. Move takes a fundamentally different approach.

## Object-Centric vs. Account-Centric Storage

| | EVM / Solidity | Move (Sui) |
|-|----------------|------------|
| Storage unit | Contract storage slot (256-bit key → 256-bit value) | Object (unique 32-byte ID, typed struct) |
| Who owns data | Contract address | Object owner (address, shared, or immutable) |
| Access pattern | `contract.method()` routes to a single storage root | Transaction declares all object inputs upfront |
| Parallelism | Sequential (every tx may touch same slot) | Parallel (non-overlapping object sets run concurrently) |
| Identity | Contract address | Per-object `UID` |

> **🔶 Aptos**: Uses the original Move **account-based** global storage model with `move_to`, `move_from`, `borrow_global`, and `exists<T>`. Resources are stored under account addresses. Sui replaced this entirely with the object model — none of these global storage operators exist in Sui Move.

## Defining Objects

Any struct with the `key` ability is an object. On Sui, the first field **must** be `id: UID`:

```move
public struct Profile has key, store {
    id: UID,         // globally unique identifier — required first field
    name: String,
    bio: String,
    score: u64,
}
```

The `UID` is assigned at creation time via `object::new(ctx)` and is guaranteed unique across the entire network.

## Ownership Types

Every object has exactly one ownership state:

### 1. Address-Owned

Owned by a specific address. Only the owner can use it in a transaction. **Fastest execution** — no consensus needed (single-writer).

```move
transfer::transfer(profile, tx_context::sender(ctx));
```

EVM analogy: like an ERC-721 token — one owner, only they can transfer it.

### 2. Shared

Accessible by anyone. Every transaction touching a shared object goes through **full consensus** (slower, but necessary for shared state like AMM pools).

```move
transfer::share_object(profile);
```

EVM analogy: like a contract's public state — anyone can call functions that modify it.

### 3. Immutable (Frozen)

Can never be mutated, transferred, or deleted. Readable by anyone with no consensus cost.

```move
transfer::freeze_object(profile);
```

EVM analogy: like a constant in a contract, or an immutable configuration.

### 4. Wrapped

Stored as a field inside another object. Not directly accessible on-chain — must go through the parent.

```move
public struct Wallet has key {
    id: UID,
    coin: Coin<SUI>,  // Coin is "wrapped" inside Wallet
}
```

## Dynamic Fields

Objects can have dynamically-typed fields added at runtime — similar to `mapping(key => value)` in Solidity, but attached to a specific object:

```move
use sui::dynamic_field as df;

// Add a field
df::add(&mut profile.id, b"reputation", 100u64);

// Read a field
let rep: &u64 = df::borrow(&profile.id, b"reputation");

// Mutate a field
let rep: &mut u64 = df::borrow_mut(&mut profile.id, b"reputation");
*rep = 200;

// Remove a field
let rep: u64 = df::remove(&mut profile.id, b"reputation");
```

Dynamic Object Fields (`dynamic_object_field`) are similar but the value must be an object (has `key` + `store`). The child object retains its own `UID` and can be queried independently.

## Receiving Objects

Objects transferred to another object's address can be received using `transfer::receive`:

```move
public fun accept_item(parent: &mut Wallet, item: Receiving<Item>) {
    let received = transfer::receive(&mut parent.id, item);
    // ... do something with received
}
```

This enables mailbox-style patterns where objects are "sent" to other objects.

## Source Code

See [`sources/objects.move`](sources/objects.move) for implementations of owned, shared, and immutable objects with dynamic fields, and [`tests/objects_tests.move`](tests/objects_tests.move) for scenario-based tests.

## References

- [Sui Object Model](https://docs.sui.io/concepts/object-model)
- [Sui Object Ownership](https://docs.sui.io/concepts/object-model/object-ownership)
- [Dynamic Fields](https://docs.sui.io/concepts/dynamic-fields)
- [The Move Book — Object Model](https://move-book.com/object/)
- [Aptos Global Storage](https://move-language.github.io/move/global-storage-operators.html)

---

← [Module 03 — Generics](../03-generics/) · [Module 05 — Module Design Patterns →](../05-module-patterns/)
