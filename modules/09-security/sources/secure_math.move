/// Module 09 — Secure Math
///
/// Safe arithmetic utilities that handle precision, rounding, and
/// edge cases correctly. Addresses the division truncation and
/// overflow pitfalls described in the security module.
module security::secure_math;

// === Error Codes ===

const E_DIVISION_BY_ZERO: u64 = 0;
const E_OVERFLOW: u64 = 1;

// === Constants ===

const BPS_DENOMINATOR: u64 = 10_000;
const MAX_U64: u64 = 18_446_744_073_709_551_615;

// === Safe Division ===

/// Division that rounds UP (ceiling). Prevents zero-fee attacks
/// where integer truncation reduces fees to 0.
///
/// Solidity equivalent: (a + b - 1) / b
/// Move equivalent: same formula, but overflow-safe.
public fun div_ceil(a: u64, b: u64): u64 {
    assert!(b != 0, E_DIVISION_BY_ZERO);
    if (a == 0) {
        0
    } else {
        (a - 1) / b + 1
    }
}

/// Standard floor division with explicit zero check.
public fun div_floor(a: u64, b: u64): u64 {
    assert!(b != 0, E_DIVISION_BY_ZERO);
    a / b
}

// === Basis Points ===

/// Calculates a fee in basis points, rounding UP.
/// 1 bps = 0.01%. 100 bps = 1%. 10000 bps = 100%.
///
/// This is the correct pattern for fee calculations in DeFi.
/// Rounding up ensures the protocol always collects at least 1 unit
/// of fee on any non-zero amount.
public fun fee_ceil(amount: u64, fee_bps: u64): u64 {
    if (amount == 0 || fee_bps == 0) return 0;
    div_ceil(amount * fee_bps, BPS_DENOMINATOR)
}

/// Fee in basis points, rounding DOWN. Use when the rounding
/// should favor the user (e.g., reward calculations).
public fun fee_floor(amount: u64, fee_bps: u64): u64 {
    if (amount == 0 || fee_bps == 0) return 0;
    (amount * fee_bps) / BPS_DENOMINATOR
}

// === Safe Multiplication ===

/// Multiplies two u64 values, aborting if the result overflows.
/// Move's `*` already aborts on overflow, but this function
/// documents the intent and provides a named error code.
public fun safe_mul(a: u64, b: u64): u64 {
    if (a == 0 || b == 0) return 0;
    let result = a * b;
    // Verify no overflow occurred (redundant with VM check, but
    // provides a domain-specific error code for debugging)
    assert!(result / a == b, E_OVERFLOW);
    result
}

// === Min / Max ===

public fun min(a: u64, b: u64): u64 {
    if (a < b) a else b
}

public fun max(a: u64, b: u64): u64 {
    if (a > b) a else b
}

/// Clamps a value to a range [lower, upper].
public fun clamp(value: u64, lower: u64, upper: u64): u64 {
    if (value < lower) lower
    else if (value > upper) upper
    else value
}

// === Percentage ===

/// Calculates `value * numerator / denominator` with overflow protection.
/// Uses u128 intermediate to avoid overflow on large values.
public fun mul_div(value: u64, numerator: u64, denominator: u64): u64 {
    assert!(denominator != 0, E_DIVISION_BY_ZERO);
    let result = ((value as u128) * (numerator as u128)) / (denominator as u128);
    assert!(result <= (MAX_U64 as u128), E_OVERFLOW);
    (result as u64)
}

/// mul_div with ceiling rounding.
public fun mul_div_ceil(value: u64, numerator: u64, denominator: u64): u64 {
    assert!(denominator != 0, E_DIVISION_BY_ZERO);
    let product = (value as u128) * (numerator as u128);
    let result = if (product == 0) {
        0u128
    } else {
        (product - 1) / (denominator as u128) + 1
    };
    assert!(result <= (MAX_U64 as u128), E_OVERFLOW);
    (result as u64)
}
