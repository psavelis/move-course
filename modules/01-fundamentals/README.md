# Module 01 — Fundamentals

Core language primitives. If you know Solidity, you already understand the goals — Move achieves them with different mechanics and stronger compile-time guarantees.

## Primitive Types

| Move | Size | Solidity Equivalent | Notes |
|------|------|---------------------|-------|
| `bool` | 1 byte | `bool` | Same semantics |
| `u8` | 1 byte | `uint8` | |
| `u16` | 2 bytes | `uint16` | |
| `u32` | 4 bytes | `uint32` | |
| `u64` | 8 bytes | `uint64` | Most common for balances/counters in Move |
| `u128` | 16 bytes | `uint128` | |
| `u256` | 32 bytes | `uint256` | Available but less common than in EVM |
| `address` | 32 bytes | `address` (20 bytes) | 32-byte vs 20-byte. No implicit methods like `.transfer()` |
| `vector<T>` | dynamic | `T[]` | Dynamic arrays. `vector<u8>` is the byte-string type |
| `bool` | — | — | No `string` primitive; use `std::string::String` (wrapper over `vector<u8>`) |

Key differences from Solidity:
- **No implicit conversions.** `u8` does not auto-promote to `u64`. Use explicit casts: `(x as u64)`.
- **Arithmetic aborts on overflow/underflow.** No `unchecked` blocks, no wrapping math by default. The VM traps on overflow for `+`, `-`, `*`, `/`. Exception: `<<` (left shift) does **not** abort on overflow.
- **No `null`/`nil`.** Use `std::option::Option<T>` for optional values (like Rust's `Option`).

## Variables & Constants

```move
// Immutable binding
let x: u64 = 42;

// Mutable binding
let mut counter: u64 = 0;
counter = counter + 1;

// Type inference
let name = std::string::utf8(b"alice");  // inferred as String

// Constants — must be primitive or vector<u8>
const MAX_SUPPLY: u64 = 1_000_000;
const E_INVALID_AMOUNT: u64 = 0;  // error code convention: E_ prefix
```

In Solidity, all state variables are mutable by default. In Move, local bindings are immutable unless explicitly declared `let mut`. There are no global/state variables — persistent state lives inside objects (covered in [Module 04](../04-storage-object-model/)).

## Functions

```move
// Public function — callable from other packages
public fun add(a: u64, b: u64): u64 {
    a + b
}

// Package-internal function — callable within this package only
public(package) fun internal_helper(): bool {
    true
}

// Private function — callable only within this module
fun private_impl(x: u64): u64 {
    x * 2
}

// Entry function — callable from transactions (CLI/SDK) but NOT from other Move code
entry fun do_something(value: u64) {
    // ...
}
```

| Visibility | Solidity Equivalent | Callable From |
|------------|---------------------|---------------|
| `public` | `external` / `public` | Any package |
| `public(package)` | `internal` | Same package only |
| `fun` (private) | `private` | Same module only |
| `entry` | — | Transactions only (CLI/SDK). Cannot be composed with other Move calls |

> **🔶 Aptos**: Uses `public(friend)` with `friend` module declarations instead of `public(package)`. The 2024 edition (`edition = "2024.beta"`) replaces this with `public(package)` on both chains.

## Control Flow

```move
// if/else — these are EXPRESSIONS (they return values)
let label = if (value < 100) {
    string::utf8(b"low")
} else if (value < 1000) {
    string::utf8(b"medium")
} else {
    string::utf8(b"high")
};

// while loop
let mut i = 0;
while (i < 10) {
    i = i + 1;
};

// loop (infinite, break to exit)
let mut result = 0;
loop {
    result = result + 1;
    if (result >= 100) break;
};
```

No `for` loops. Use `while` with an index counter, or `vector::for_each` (functional style). No `try/catch` — errors abort the transaction (similar to Solidity's `revert` without a catch mechanism).

## Abort & Assert

```move
// abort — immediately halts execution with an error code
// Similar to Solidity's revert("message"), but uses numeric codes
if (amount == 0) {
    abort E_INVALID_AMOUNT
};

// assert! — syntactic sugar for conditional abort
assert!(amount > 0, E_INVALID_AMOUNT);
// equivalent to: if (!(amount > 0)) abort E_INVALID_AMOUNT;
```

Unlike Solidity's `require(condition, "message")`, Move uses numeric error codes. Convention is to define error constants with an `E_` prefix at the top of the module.

## References

Move uses Rust-style references for borrowing values without taking ownership:

```move
// Immutable reference — read-only access
fun read_value(counter: &Counter): u64 {
    counter.value
}

// Mutable reference — read-write access
fun increment(counter: &mut Counter) {
    counter.value = counter.value + 1;
}
```

Key rules:
- References cannot be stored in structs (no `store` ability).
- References cannot be returned from entry functions.
- At any point, a value can have **either** one `&mut` reference **or** multiple `&` references — not both. Enforced at compile time (similar to Rust's borrow checker).

In Solidity, `storage` pointers behave like mutable references, and `memory` is always a copy. Move makes this explicit and enforced.

## Source Code

See [`sources/fundamentals.move`](sources/fundamentals.move) for the working implementation and [`tests/fundamentals_tests.move`](tests/fundamentals_tests.move) for test coverage.

## References

- [The Move Book — Primitive Types](https://move-book.com/move-basics/primitive-types.html)
- [The Move Book — Control Flow](https://move-book.com/move-basics/control-flow.html)
- [Move Reference — Integer Types](https://move-language.github.io/move/integers.html)
- [Move Reference — References](https://move-language.github.io/move/references.html)
- [Sui Move Concepts](https://docs.sui.io/concepts/sui-move-concepts)

---

← [Module 00 — Setup](../00-setup/) · [Module 02 — Ownership & Abilities →](../02-ownership-abilities/)
