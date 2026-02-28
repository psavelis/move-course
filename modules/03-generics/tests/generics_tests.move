#[test_only]
module generics::generics_tests;

use generics::generics::{Self, USD, EUR, BRL};

// === TypedAmount Tests ===

#[test]
fun test_typed_amount_creation() {
    let amount = generics::new_amount<USD>(100);
    assert!(generics::amount_value(&amount) == 100);
}

#[test]
fun test_add_same_currency() {
    let a = generics::new_amount<USD>(100);
    let b = generics::new_amount<USD>(50);
    let sum = generics::add(a, b);
    assert!(generics::amount_value(&sum) == 150);
}

#[test]
fun test_subtract_same_currency() {
    let a = generics::new_amount<EUR>(100);
    let b = generics::new_amount<EUR>(30);
    let diff = generics::subtract(a, b);
    assert!(generics::amount_value(&diff) == 70);
}

#[test]
#[expected_failure]
fun test_subtract_underflow_aborts() {
    let a = generics::new_amount<USD>(10);
    let b = generics::new_amount<USD>(20);
    // This aborts because Move arithmetic aborts on underflow
    generics::subtract(a, b);
}

#[test]
fun test_scale() {
    let amount = generics::new_amount<BRL>(50);
    let scaled = generics::scale(amount, 3);
    assert!(generics::amount_value(&scaled) == 150);
}

// Note: the following would NOT compile (type mismatch):
//   let usd = generics::new_amount<USD>(100);
//   let eur = generics::new_amount<EUR>(100);
//   generics::add(usd, eur);  // ERROR: USD != EUR

// === Box Tests ===

#[test]
fun test_box_wrap_unwrap() {
    let ctx = &mut tx_context::dummy();
    let item: u64 = 42;
    let box = generics::wrap(item, ctx);

    // Peek without consuming
    assert!(*generics::peek(&box) == 42);

    // Unwrap (consumes the box)
    let recovered = generics::unwrap(box);
    assert!(recovered == 42);
}

#[test]
fun test_box_with_string() {
    let ctx = &mut tx_context::dummy();
    let text = std::string::utf8(b"hello");
    let box = generics::wrap(text, ctx);
    assert!(*generics::peek(&box) == std::string::utf8(b"hello"));
    let _ = generics::unwrap(box);
}

// === Pair Tests ===

#[test]
fun test_pair_creation() {
    let pair = generics::new_pair(1u64, 2u64);
    assert!(generics::first(&pair) == 1);
    assert!(generics::second(&pair) == 2);
}

#[test]
fun test_pair_different_types() {
    let pair = generics::new_pair(42u64, true);
    assert!(generics::first(&pair) == 42);
    assert!(generics::second(&pair) == true);
}

#[test]
fun test_pair_swap() {
    let pair = generics::new_pair(1u64, 2u64);
    let swapped = generics::swap(pair);
    assert!(generics::first(&swapped) == 2);
    assert!(generics::second(&swapped) == 1);
}

// === Utility Function Tests ===

#[test]
fun test_identity() {
    assert!(generics::identity(42u64) == 42);
    assert!(generics::identity(true) == true);
}

#[test]
fun test_discard() {
    // discard consumes a value with `drop`. No return value.
    generics::discard(42u64);
    generics::discard(true);
    generics::discard(std::string::utf8(b"gone"));
}

#[test]
fun test_duplicate() {
    let x: u64 = 99;
    let (a, b) = generics::duplicate(&x);
    assert!(a == 99 && b == 99);
}
