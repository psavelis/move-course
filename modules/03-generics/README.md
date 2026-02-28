# Module 03 — Generics & Phantom Types

Generics in Move work like Solidity generics would if Solidity had them — they let you write type-safe code that works across multiple types without sacrificing compile-time guarantees. The closest EVM analogy is using different ERC-20 contract addresses to distinguish token types, except Move does it at the compiler level.

## Type Parameters

Functions and structs can accept type parameters:

```move
/// A container that can hold any storable type.
public struct Box<T: store> has key, store {
    id: UID,
    item: T,
}

/// Works with any type that has `drop`
public fun destroy_and_ignore<T: drop>(value: T) {
    // T has `drop`, so this is valid — value is discarded
}
```

### Constraints

Type parameters can be constrained to require specific abilities:

```move
fun needs_copy<T: copy>(x: T): (T, T) {
    (copy x, x)     // only works if T has `copy`
}

fun needs_all<T: copy + drop + store>(x: T) {
    // T must have all three abilities
}
```

Without constraints, no operations that require abilities are allowed on the type parameter. This is the opposite of Solidity where everything is implicitly copyable.

## Conditional Abilities

A generic struct's abilities depend on its type parameters:

```move
public struct Wrapper<T> has copy, drop, store {
    inner: T,
}
```

`Wrapper<T>` only has `copy` if `T` has `copy`, only has `drop` if `T` has `drop`, and so on. This means `Wrapper<Coin<SUI>>` does **not** have `copy` (because `Coin` doesn't), even though `Wrapper` itself is declared with `copy`.

This prevents a class of bugs that are common in EVM: wrapping a valuable asset in a generic container should not magically make it copyable.

## Phantom Type Parameters

A type parameter marked `phantom` does not affect the struct's runtime representation or ability derivation. It exists only for type-level distinction.

```move
/// Currency markers — zero-size, used only at the type level
public struct USD has drop {}
public struct EUR has drop {}

/// Amount tagged with a currency type.
/// `phantom` means Currency has no runtime footprint — it only
/// exists for the compiler to distinguish TypedAmount<USD> from
/// TypedAmount<EUR>.
public struct TypedAmount<phantom Currency> has copy, drop, store {
    value: u64,
}
```

Now the compiler prevents mixing currencies:

```move
fun add_amounts<C>(a: TypedAmount<C>, b: TypedAmount<C>): TypedAmount<C> {
    TypedAmount { value: a.value + b.value }
}

// This compiles:
add_amounts<USD>(usd_a, usd_b);

// This does NOT compile — type mismatch:
// add_amounts(usd_amount, eur_amount);
```

In Solidity, mixing up different ERC-20 token amounts is a runtime bug (wrong contract address passed to a function). In Move, it is a compile-time error.

### Why `phantom` Matters

Without `phantom`, a type parameter must appear in at least one field. With `phantom`, it can be purely a type-level tag. This is essential for the coin/token pattern used across the entire Move ecosystem:

```move
// From the Sui framework — this is how Coin<T> actually works
public struct Coin<phantom T> has key, store {
    id: UID,
    balance: Balance<T>,
}
```

`T` is the coin type (e.g., `SUI`, `USDC`). It has no runtime data — it is a phantom parameter that prevents you from treating a `Coin<SUI>` as a `Coin<USDC>`.

> **🔶 Aptos**: The same `phantom` keyword works identically. Aptos `coin::Coin<CoinType>` uses the same pattern.

## Multiple Type Parameters

```move
public struct Pair<A: store, B: store> has key, store {
    id: UID,
    first: A,
    second: B,
}

public struct Pool<phantom X, phantom Y> has key {
    id: UID,
    reserve_x: Balance<X>,
    reserve_y: Balance<Y>,
}
```

This is the foundation of AMM pool types — `Pool<SUI, USDC>` is a completely different type from `Pool<SUI, ETH>`, enforced at compile time.

## Source Code

See [`sources/generics.move`](sources/generics.move) for working implementations and [`tests/generics_tests.move`](tests/generics_tests.move) for test coverage.

## References

- [The Move Book — Generics](https://move-book.com/move-basics/generics.html)
- [Move Reference — Generics](https://move-language.github.io/move/generics.html)
- [The Move Book — Phantom Type Parameters](https://move-book.com/advanced-topics/phantom-type-parameters.html)
- [Zellic — Top 10 Aptos Move Bugs (phantom types)](https://www.zellic.io/blog/top-10-aptos-move-bugs/)

---

← [Module 02 — Ownership & Abilities](../02-ownership-abilities/) · [Module 04 — Storage & Object Model →](../04-storage-object-model/)
