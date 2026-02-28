#[test_only]
module fundamentals::basics_tests;

use fundamentals::basics;
use std::string;

#[test]
fun test_new_counter_starts_at_zero() {
    let counter = basics::new(string::utf8(b"test"));
    assert!(basics::value(&counter) == 0);
}

#[test]
fun test_increment() {
    let mut counter = basics::new(string::utf8(b"hits"));
    basics::increment(&mut counter, 10);
    assert!(basics::value(&counter) == 10);

    basics::increment(&mut counter, 5);
    assert!(basics::value(&counter) == 15);
}

#[test]
fun test_reset() {
    let mut counter = basics::new(string::utf8(b"resets"));
    basics::increment(&mut counter, 42);
    basics::reset(&mut counter);
    assert!(basics::value(&counter) == 0);
}

#[test]
fun test_label() {
    let counter = basics::new(string::utf8(b"my_label"));
    assert!(*basics::label(&counter) == string::utf8(b"my_label"));
}

#[test]
#[expected_failure]
fun test_increment_overflow_aborts() {
    let mut counter = basics::new(string::utf8(b"overflow"));
    // MAX_SUPPLY is 1_000_000 — exceeding it should abort
    basics::increment(&mut counter, 1_000_001);
}

#[test]
fun test_classify_low() {
    assert!(basics::classify(0) == string::utf8(b"low"));
    assert!(basics::classify(99) == string::utf8(b"low"));
}

#[test]
fun test_classify_medium() {
    assert!(basics::classify(100) == string::utf8(b"medium"));
    assert!(basics::classify(999) == string::utf8(b"medium"));
}

#[test]
fun test_classify_high() {
    assert!(basics::classify(1000) == string::utf8(b"high"));
    assert!(basics::classify(999_999) == string::utf8(b"high"));
}

#[test]
fun test_sum_nonempty() {
    let values = vector[1, 2, 3, 4, 5];
    assert!(basics::sum(&values) == 15);
}

#[test]
fun test_sum_empty() {
    let values = vector[];
    assert!(basics::sum(&values) == 0);
}

#[test]
fun test_safe_divide() {
    assert!(basics::safe_divide(10, 2) == 5);
    assert!(basics::safe_divide(7, 3) == 2); // truncation, not rounding
    assert!(basics::safe_divide(0, 5) == 0);
}

#[test]
#[expected_failure]
fun test_safe_divide_by_zero_aborts() {
    basics::safe_divide(10, 0);
}

#[test]
fun test_first_above() {
    let values = vector[1, 5, 10, 20, 3];
    assert!(basics::first_above(&values, 8) == 10);
}

#[test]
#[expected_failure]
fun test_first_above_none_found() {
    let values = vector[1, 2, 3];
    basics::first_above(&values, 100);
}

#[test]
fun test_widen() {
    assert!(basics::widen(255) == 255u64);
    assert!(basics::widen(0) == 0u64);
}

#[test]
fun test_narrow() {
    assert!(basics::narrow(255) == 255u8);
    assert!(basics::narrow(0) == 0u8);
}

#[test]
#[expected_failure]
fun test_narrow_overflow() {
    basics::narrow(256);
}
