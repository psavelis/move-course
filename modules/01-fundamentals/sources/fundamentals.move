/// Module 01 — Fundamentals
///
/// Demonstrates basic Move types, functions, control flow, and references.
/// Each function is public(package) so it can be tested from the test module.
module fundamentals::basics;

use std::string::{Self, String};

// === Error Codes ===
// Convention: prefix with E_ and use sequential u64 values.
// In Solidity you'd use `require(cond, "message")` — Move uses numeric codes.

const E_INVALID_AMOUNT: u64 = 0;
const E_OVERFLOW: u64 = 1;

// === Constants ===

const MAX_SUPPLY: u64 = 1_000_000;

// === Structs ===

/// A simple counter with a label.
/// `copy`  — value can be duplicated (like Solidity value types).
/// `drop`  — value can be discarded without explicit destruction.
/// `store` — value can be stored inside other structs.
///
/// In Solidity terms, this behaves like a plain struct in memory — freely
/// copyable and forgettable. Module 02 covers what happens when you remove
/// these abilities.
public struct Counter has copy, drop, store {
    value: u64,
    label: String,
}

// === Constructor ===

/// Creates a new Counter with value 0.
public fun new(label: String): Counter {
    Counter { value: 0, label }
}

// === Accessors ===

/// Returns the current count.
public fun value(counter: &Counter): u64 {
    counter.value
}

/// Returns a reference to the label.
public fun label(counter: &Counter): &String {
    &counter.label
}

// === Mutators ===

/// Increments the counter. Aborts on overflow past MAX_SUPPLY.
///
/// Note: Move arithmetic aborts on overflow automatically, but this
/// explicit check gives a meaningful error code and enforces a domain
/// constraint (max supply) — similar to a Solidity `require`.
public fun increment(counter: &mut Counter, amount: u64) {
    assert!(counter.value + amount <= MAX_SUPPLY, E_OVERFLOW);
    counter.value = counter.value + amount;
}

/// Resets the counter to zero.
public fun reset(counter: &mut Counter) {
    counter.value = 0;
}

// === Control Flow Examples ===

/// Classifies a value into a bucket label.
/// Demonstrates if/else as an expression — the result is assigned directly.
/// Solidity equivalent would need a local variable + multiple assignments.
public fun classify(value: u64): String {
    if (value < 100) {
        string::utf8(b"low")
    } else if (value < 1000) {
        string::utf8(b"medium")
    } else {
        string::utf8(b"high")
    }
}

/// Sums all elements in a vector using a while loop.
/// Move has no `for` loop — use `while` with an index.
public fun sum(values: &vector<u64>): u64 {
    let mut total: u64 = 0;
    let len = values.length();
    let mut i: u64 = 0;
    while (i < len) {
        total = total + values[i];
        i = i + 1;
    };
    total
}

/// Integer division that aborts on division by zero.
/// Move's `/` operator already aborts on zero, but this gives a
/// domain-specific error code for better diagnostics.
public fun safe_divide(a: u64, b: u64): u64 {
    assert!(b != 0, E_INVALID_AMOUNT);
    a / b
}

/// Demonstrates early return. Finds the first value in a vector
/// that exceeds `threshold`, or aborts if none found.
public fun first_above(values: &vector<u64>, threshold: u64): u64 {
    let mut i: u64 = 0;
    let len = values.length();
    while (i < len) {
        if (values[i] > threshold) {
            return values[i]
        };
        i = i + 1;
    };
    abort E_INVALID_AMOUNT
}

// === Type Casting ===

/// Widens a u8 to u64. Move requires explicit casts — no implicit promotion.
/// In Solidity, uint8 auto-promotes to uint256 in arithmetic.
public fun widen(x: u8): u64 {
    (x as u64)
}

/// Narrows a u64 to u8. Aborts if the value exceeds u8::MAX (255).
public fun narrow(x: u64): u8 {
    assert!(x <= 255, E_OVERFLOW);
    (x as u8)
}
