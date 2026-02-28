#[test_only]
module security::security_tests;

use security::access_control;
use security::secure_math;
use sui::test_scenario;

// ===================================================================
// Access Control Tests
// ===================================================================

#[test]
fun test_admin_grants_minter_role() {
    let admin = @0xA;
    let minter = @0xB;
    let mut scenario = test_scenario::begin(admin);

    {
        access_control::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Admin grants MINTER role
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<access_control::AdminCap>(&scenario);
        access_control::grant_role(
            &admin_cap,
            access_control::role_minter(),
            minter,
            test_scenario::ctx(&mut scenario),
        );
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    // Minter uses their role
    test_scenario::next_tx(&mut scenario, minter);
    {
        let role = test_scenario::take_from_sender<access_control::RoleCap>(&scenario);
        let mut state = test_scenario::take_shared<access_control::ProtocolState>(&scenario);

        assert!(access_control::has_role(&role, access_control::role_minter()));
        access_control::minter_action(&role, &mut state, test_scenario::ctx(&mut scenario));
        assert!(access_control::total_operations(&state) == 1);

        test_scenario::return_shared(state);
        test_scenario::return_to_sender(&scenario, role);
    };

    test_scenario::end(scenario);
}

#[test]
#[expected_failure]
fun test_wrong_role_cannot_mint() {
    let admin = @0xA;
    let pauser = @0xB;
    let mut scenario = test_scenario::begin(admin);

    {
        access_control::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Admin grants PAUSER role (not MINTER)
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<access_control::AdminCap>(&scenario);
        access_control::grant_role(
            &admin_cap,
            access_control::role_pauser(),
            pauser,
            test_scenario::ctx(&mut scenario),
        );
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    // Pauser tries to use minter action — should abort
    test_scenario::next_tx(&mut scenario, pauser);
    {
        let role = test_scenario::take_from_sender<access_control::RoleCap>(&scenario);
        let mut state = test_scenario::take_shared<access_control::ProtocolState>(&scenario);

        access_control::minter_action(&role, &mut state, test_scenario::ctx(&mut scenario));

        test_scenario::return_shared(state);
        test_scenario::return_to_sender(&scenario, role);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_pause_and_unpause() {
    let admin = @0xA;
    let pauser = @0xB;
    let mut scenario = test_scenario::begin(admin);

    {
        access_control::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<access_control::AdminCap>(&scenario);
        access_control::grant_role(
            &admin_cap,
            access_control::role_pauser(),
            pauser,
            test_scenario::ctx(&mut scenario),
        );
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    // Pauser pauses
    test_scenario::next_tx(&mut scenario, pauser);
    {
        let role = test_scenario::take_from_sender<access_control::RoleCap>(&scenario);
        let mut state = test_scenario::take_shared<access_control::ProtocolState>(&scenario);

        access_control::pause(&role, &mut state);
        assert!(access_control::is_paused(&state));

        access_control::unpause(&role, &mut state);
        assert!(!access_control::is_paused(&state));

        test_scenario::return_shared(state);
        test_scenario::return_to_sender(&scenario, role);
    };

    test_scenario::end(scenario);
}

#[test]
#[expected_failure]
fun test_paused_state_blocks_operations() {
    let admin = @0xA;
    let mut scenario = test_scenario::begin(admin);

    {
        access_control::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<access_control::AdminCap>(&scenario);
        // Grant both MINTER and PAUSER roles
        let combined = access_control::role_minter() | access_control::role_pauser();
        access_control::grant_role(&admin_cap, combined, admin, test_scenario::ctx(&mut scenario));
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    test_scenario::next_tx(&mut scenario, admin);
    {
        let role = test_scenario::take_from_sender<access_control::RoleCap>(&scenario);
        let mut state = test_scenario::take_shared<access_control::ProtocolState>(&scenario);

        access_control::pause(&role, &mut state);
        // Try minter action while paused — should abort
        access_control::minter_action(&role, &mut state, test_scenario::ctx(&mut scenario));

        test_scenario::return_shared(state);
        test_scenario::return_to_sender(&scenario, role);
    };

    test_scenario::end(scenario);
}

// ===================================================================
// Secure Math Tests
// ===================================================================

#[test]
fun test_div_ceil() {
    assert!(secure_math::div_ceil(0, 10) == 0);
    assert!(secure_math::div_ceil(1, 10) == 1);   // rounds up
    assert!(secure_math::div_ceil(9, 10) == 1);   // rounds up
    assert!(secure_math::div_ceil(10, 10) == 1);  // exact
    assert!(secure_math::div_ceil(11, 10) == 2);  // rounds up
    assert!(secure_math::div_ceil(100, 3) == 34); // 33.33 → 34
}

#[test]
fun test_div_floor() {
    assert!(secure_math::div_floor(0, 10) == 0);
    assert!(secure_math::div_floor(9, 10) == 0);  // truncates
    assert!(secure_math::div_floor(10, 10) == 1);
    assert!(secure_math::div_floor(11, 10) == 1);
    assert!(secure_math::div_floor(100, 3) == 33);
}

#[test]
#[expected_failure]
fun test_div_by_zero_aborts() {
    secure_math::div_ceil(10, 0);
}

#[test]
fun test_fee_ceil_prevents_zero_fee() {
    // This is the critical security property:
    // Even for small amounts, fee should be >= 1 (not rounded to 0)
    assert!(secure_math::fee_ceil(1, 30) == 1);     // 1 * 30 / 10000 → ceil(0.003) = 1
    assert!(secure_math::fee_ceil(100, 30) == 1);   // 100 * 30 / 10000 → ceil(0.3) = 1
    assert!(secure_math::fee_ceil(1000, 30) == 3);  // 1000 * 30 / 10000 = 3.0
    assert!(secure_math::fee_ceil(10000, 30) == 30); // exact
}

#[test]
fun test_fee_floor() {
    assert!(secure_math::fee_floor(1, 30) == 0);     // rounds down to 0
    assert!(secure_math::fee_floor(100, 30) == 0);
    assert!(secure_math::fee_floor(1000, 30) == 3);
    assert!(secure_math::fee_floor(10000, 30) == 30);
}

#[test]
fun test_fee_zero_inputs() {
    assert!(secure_math::fee_ceil(0, 30) == 0);
    assert!(secure_math::fee_ceil(1000, 0) == 0);
    assert!(secure_math::fee_floor(0, 30) == 0);
    assert!(secure_math::fee_floor(1000, 0) == 0);
}

#[test]
fun test_min_max() {
    assert!(secure_math::min(5, 10) == 5);
    assert!(secure_math::min(10, 5) == 5);
    assert!(secure_math::max(5, 10) == 10);
    assert!(secure_math::max(10, 5) == 10);
}

#[test]
fun test_clamp() {
    assert!(secure_math::clamp(5, 0, 10) == 5);   // within range
    assert!(secure_math::clamp(0, 5, 10) == 5);   // below lower
    assert!(secure_math::clamp(15, 5, 10) == 10); // above upper
}

#[test]
fun test_mul_div() {
    // 1000 * 3 / 10 = 300
    assert!(secure_math::mul_div(1000, 3, 10) == 300);
    // Large values that would overflow u64 in intermediate
    assert!(secure_math::mul_div(1_000_000_000, 1_000_000_000, 1_000_000_000) == 1_000_000_000);
}

#[test]
fun test_mul_div_ceil() {
    assert!(secure_math::mul_div_ceil(10, 1, 3) == 4);  // 3.33 → 4
    assert!(secure_math::mul_div_ceil(9, 1, 3) == 3);   // 3.0
    assert!(secure_math::mul_div_ceil(0, 5, 10) == 0);
}
