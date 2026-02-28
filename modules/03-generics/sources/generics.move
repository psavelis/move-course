/// Module 03 — Generics & Phantom Types
///
/// Demonstrates generic structs, type constraints, phantom type parameters,
/// and conditional abilities. These patterns underpin the entire Move token
/// and DeFi ecosystem.
module generics::generics;


// === Currency Marker Types (phantom type tags) ===

/// Zero-size marker types. These have no fields and no runtime cost.
/// They exist purely so the compiler can distinguish between different
/// currency denominations at the type level.
public struct USD has drop {}
public struct EUR has drop {}
public struct BRL has drop {}

// === TypedAmount — phantom type parameter demo ===

/// An amount tagged with a currency type.
///
/// `phantom Currency` means:
/// 1. Currency does not appear in any field.
/// 2. Currency does not affect runtime layout or ability derivation.
/// 3. The compiler still treats TypedAmount<USD> and TypedAmount<EUR>
///    as completely different, incompatible types.
public struct TypedAmount<phantom Currency> has copy, drop, store {
    value: u64,
}

public fun new_amount<C>(value: u64): TypedAmount<C> {
    TypedAmount { value }
}

public fun amount_value<C>(amount: &TypedAmount<C>): u64 {
    amount.value
}

/// Add two amounts of the SAME currency. The compiler rejects
/// attempts to add TypedAmount<USD> + TypedAmount<EUR>.
public fun add<C>(a: TypedAmount<C>, b: TypedAmount<C>): TypedAmount<C> {
    TypedAmount { value: a.value + b.value }
}

/// Subtract. Aborts on underflow (Move arithmetic property).
public fun subtract<C>(a: TypedAmount<C>, b: TypedAmount<C>): TypedAmount<C> {
    TypedAmount { value: a.value - b.value }
}

/// Scale an amount by a multiplier.
public fun scale<C>(amount: TypedAmount<C>, multiplier: u64): TypedAmount<C> {
    TypedAmount { value: amount.value * multiplier }
}

// === Generic Container — non-phantom type parameter ===

/// A box that can hold any storable item. The type parameter T is NOT
/// phantom because it appears in the `item` field.
///
/// Conditional abilities: Box<T> has `store` only if T has `store`.
/// Box<T> never has `copy` or `drop` regardless of T — it's a unique object.
public struct Box<T: store> has key, store {
    id: UID,
    item: T,
}

/// Wrap an item in a Box. The item is moved into the box.
public fun wrap<T: store>(item: T, ctx: &mut TxContext): Box<T> {
    Box {
        id: object::new(ctx),
        item,
    }
}

/// Unwrap a Box, returning the item and destroying the box.
public fun unwrap<T: store>(box: Box<T>): T {
    let Box { id, item } = box;
    object::delete(id);
    item
}

/// Read the item inside a Box without consuming it.
public fun peek<T: store>(box: &Box<T>): &T {
    &box.item
}

// === Generic Pair ===

/// A pair of two storable values, potentially of different types.
public struct Pair<A: store + copy + drop, B: store + copy + drop> has copy, drop, store {
    first: A,
    second: B,
}

public fun new_pair<A: store + copy + drop, B: store + copy + drop>(
    first: A,
    second: B,
): Pair<A, B> {
    Pair { first, second }
}

public fun first<A: store + copy + drop, B: store + copy + drop>(
    pair: &Pair<A, B>,
): A {
    pair.first
}

public fun second<A: store + copy + drop, B: store + copy + drop>(
    pair: &Pair<A, B>,
): B {
    pair.second
}

/// Swap the elements in a pair. Only works when both types are the same.
public fun swap<T: store + copy + drop>(pair: Pair<T, T>): Pair<T, T> {
    let Pair { first, second } = pair;
    Pair { first: second, second: first }
}

// === Generic utility functions ===

/// Identity function — returns the value unchanged. Demonstrates that
/// generic functions work with any type matching the constraints.
public fun identity<T>(x: T): T {
    x
}

/// Destroys a value that has `drop`. Useful for discarding unwanted results.
public fun discard<T: drop>(_value: T) {
    // T has `drop`, so it vanishes when this function returns.
}

/// Duplicates a value that has `copy`.
public fun duplicate<T: copy>(x: &T): (T, T) {
    (*x, *x)
}
