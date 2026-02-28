#[test_only]
module deployment::upgrade_tests;

use deployment::versioned;
use sui::test_scenario;

// ---------------------------------------------------------------------------
// Version gating
// ---------------------------------------------------------------------------

#[test]
fun test_increment_at_correct_version() {
    let admin = @0xAD;
    let mut scenario = test_scenario::begin(admin);

    let mut state = versioned::create_for_testing(test_scenario::ctx(&mut scenario));
    assert!(versioned::version(&state) == 1);

    versioned::increment(&mut state, 5);
    assert!(versioned::value(&state) == 5);

    versioned::increment(&mut state, 3);
    assert!(versioned::value(&state) == 8);

    versioned::destroy_for_testing(state);
    test_scenario::end(scenario);
}

#[test]
fun test_value_read() {
    let admin = @0xAD;
    let mut scenario = test_scenario::begin(admin);

    let mut state = versioned::create_for_testing(test_scenario::ctx(&mut scenario));
    versioned::increment(&mut state, 42);
    assert!(versioned::value(&state) == 42);

    versioned::destroy_for_testing(state);
    test_scenario::end(scenario);
}

// ---------------------------------------------------------------------------
// Lifecycle: create → use → destroy
// ---------------------------------------------------------------------------

#[test]
fun test_create_and_destroy() {
    let admin = @0xAD;
    let mut scenario = test_scenario::begin(admin);

    let state = versioned::create_for_testing(test_scenario::ctx(&mut scenario));
    assert!(versioned::version(&state) == 1);

    versioned::destroy_for_testing(state);
    test_scenario::end(scenario);
}

// ---------------------------------------------------------------------------
// Multiple increments accumulate correctly
// ---------------------------------------------------------------------------

#[test]
fun test_multiple_increments() {
    let admin = @0xAD;
    let mut scenario = test_scenario::begin(admin);

    let mut state = versioned::create_for_testing(test_scenario::ctx(&mut scenario));

    let mut i = 0u64;
    while (i < 10) {
        versioned::increment(&mut state, 1);
        i = i + 1;
    };

    assert!(versioned::value(&state) == 10);

    versioned::destroy_for_testing(state);
    test_scenario::end(scenario);
}
