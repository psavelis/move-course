#[test_only]
module testing::vault_tests;

use testing::vault;
use sui::test_scenario;
use sui::coin;
use sui::sui::SUI;

// ===================================================================
// Unit Tests — test individual functions in isolation
// ===================================================================

#[test]
fun test_create_vault() {
    let ctx = &mut tx_context::dummy();
    let v = vault::create_for_testing(ctx);
    assert!(vault::vault_balance(&v) == 0);
    assert!(vault::total_deposited(&v) == 0);
    assert!(vault::total_withdrawn(&v) == 0);
    assert!(vault::deposit_count(&v) == 0);
    vault::destroy_for_testing(v);
}

#[test]
fun test_deposit_increases_balance() {
    let ctx = &mut tx_context::dummy();
    let mut v = vault::create_for_testing(ctx);
    let coin = coin::mint_for_testing<SUI>(500, ctx);
    vault::deposit(&mut v, coin, ctx);
    assert!(vault::vault_balance(&v) == 500);
    assert!(vault::total_deposited(&v) == 500);
    assert!(vault::deposit_count(&v) == 1);
    vault::destroy_for_testing(v);
}

#[test]
fun test_multiple_deposits_accumulate() {
    let ctx = &mut tx_context::dummy();
    let mut v = vault::create_for_testing(ctx);

    vault::deposit(&mut v, coin::mint_for_testing<SUI>(100, ctx), ctx);
    vault::deposit(&mut v, coin::mint_for_testing<SUI>(200, ctx), ctx);
    vault::deposit(&mut v, coin::mint_for_testing<SUI>(300, ctx), ctx);

    assert!(vault::vault_balance(&v) == 600);
    assert!(vault::deposit_count(&v) == 3);
    vault::destroy_for_testing(v);
}

#[test]
fun test_withdraw() {
    let ctx = &mut tx_context::dummy();
    let mut v = vault::create_for_testing(ctx);
    vault::deposit(&mut v, coin::mint_for_testing<SUI>(1000, ctx), ctx);

    let withdrawn = vault::withdraw(&mut v, 400, ctx);
    assert!(coin::value(&withdrawn) == 400);
    assert!(vault::vault_balance(&v) == 600);
    assert!(vault::total_withdrawn(&v) == 400);

    coin::burn_for_testing(withdrawn);
    vault::destroy_for_testing(v);
}

#[test]
fun test_withdraw_all() {
    let ctx = &mut tx_context::dummy();
    let mut v = vault::create_for_testing(ctx);
    vault::deposit(&mut v, coin::mint_for_testing<SUI>(750, ctx), ctx);

    let withdrawn = vault::withdraw_all(&mut v, ctx);
    assert!(coin::value(&withdrawn) == 750);
    assert!(vault::vault_balance(&v) == 0);

    coin::burn_for_testing(withdrawn);
    vault::destroy_for_testing(v);
}

#[test]
#[expected_failure]
fun test_withdraw_more_than_balance_aborts() {
    let ctx = &mut tx_context::dummy();
    let mut v = vault::create_for_testing(ctx);
    vault::deposit(&mut v, coin::mint_for_testing<SUI>(100, ctx), ctx);

    let withdrawn = vault::withdraw(&mut v, 200, ctx);
    coin::burn_for_testing(withdrawn);
    vault::destroy_for_testing(v);
}

#[test]
#[expected_failure]
fun test_deposit_zero_aborts() {
    let ctx = &mut tx_context::dummy();
    let mut v = vault::create_for_testing(ctx);
    vault::deposit(&mut v, coin::mint_for_testing<SUI>(0, ctx), ctx);
    vault::destroy_for_testing(v);
}

#[test]
#[expected_failure]
fun test_withdraw_zero_aborts() {
    let ctx = &mut tx_context::dummy();
    let mut v = vault::create_for_testing(ctx);
    vault::deposit(&mut v, coin::mint_for_testing<SUI>(100, ctx), ctx);

    let withdrawn = vault::withdraw(&mut v, 0, ctx);
    coin::burn_for_testing(withdrawn);
    vault::destroy_for_testing(v);
}

// ===================================================================
// Integration Tests — test multi-party scenarios with test_scenario
// ===================================================================

#[test]
fun scenario_owner_deposits_and_withdraws() {
    let owner = @0xA;
    let mut scenario = test_scenario::begin(owner);

    // Create vault
    {
        vault::create(test_scenario::ctx(&mut scenario));
    };

    // Owner deposits
    test_scenario::next_tx(&mut scenario, owner);
    {
        let mut v = test_scenario::take_shared<vault::Vault>(&scenario);
        let coin = coin::mint_for_testing<SUI>(1000, test_scenario::ctx(&mut scenario));
        vault::deposit(&mut v, coin, test_scenario::ctx(&mut scenario));
        assert!(vault::vault_balance(&v) == 1000);
        test_scenario::return_shared(v);
    };

    // Owner withdraws partial
    test_scenario::next_tx(&mut scenario, owner);
    {
        let mut v = test_scenario::take_shared<vault::Vault>(&scenario);
        let withdrawn = vault::withdraw(&mut v, 300, test_scenario::ctx(&mut scenario));
        assert!(coin::value(&withdrawn) == 300);
        assert!(vault::vault_balance(&v) == 700);
        coin::burn_for_testing(withdrawn);
        test_scenario::return_shared(v);
    };

    test_scenario::end(scenario);
}

#[test]
fun scenario_multiple_depositors() {
    let owner = @0xA;
    let user_b = @0xB;
    let user_c = @0xC;
    let mut scenario = test_scenario::begin(owner);

    // Owner creates vault
    {
        vault::create(test_scenario::ctx(&mut scenario));
    };

    // User B deposits
    test_scenario::next_tx(&mut scenario, user_b);
    {
        let mut v = test_scenario::take_shared<vault::Vault>(&scenario);
        let coin = coin::mint_for_testing<SUI>(500, test_scenario::ctx(&mut scenario));
        vault::deposit(&mut v, coin, test_scenario::ctx(&mut scenario));
        test_scenario::return_shared(v);
    };

    // User C deposits
    test_scenario::next_tx(&mut scenario, user_c);
    {
        let mut v = test_scenario::take_shared<vault::Vault>(&scenario);
        let coin = coin::mint_for_testing<SUI>(300, test_scenario::ctx(&mut scenario));
        vault::deposit(&mut v, coin, test_scenario::ctx(&mut scenario));
        test_scenario::return_shared(v);
    };

    // Verify total
    test_scenario::next_tx(&mut scenario, owner);
    {
        let v = test_scenario::take_shared<vault::Vault>(&scenario);
        assert!(vault::vault_balance(&v) == 800);
        assert!(vault::deposit_count(&v) == 2);
        test_scenario::return_shared(v);
    };

    test_scenario::end(scenario);
}

#[test]
#[expected_failure]
fun scenario_non_owner_cannot_withdraw() {
    let owner = @0xA;
    let attacker = @0xB;
    let mut scenario = test_scenario::begin(owner);

    {
        vault::create(test_scenario::ctx(&mut scenario));
    };

    // Owner deposits
    test_scenario::next_tx(&mut scenario, owner);
    {
        let mut v = test_scenario::take_shared<vault::Vault>(&scenario);
        let coin = coin::mint_for_testing<SUI>(1000, test_scenario::ctx(&mut scenario));
        vault::deposit(&mut v, coin, test_scenario::ctx(&mut scenario));
        test_scenario::return_shared(v);
    };

    // Attacker tries to withdraw — should abort with E_NOT_OWNER
    test_scenario::next_tx(&mut scenario, attacker);
    {
        let mut v = test_scenario::take_shared<vault::Vault>(&scenario);
        let stolen = vault::withdraw(&mut v, 100, test_scenario::ctx(&mut scenario));
        coin::burn_for_testing(stolen);
        test_scenario::return_shared(v);
    };

    test_scenario::end(scenario);
}
