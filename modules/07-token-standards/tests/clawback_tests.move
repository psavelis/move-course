#[test_only]
module tokens::clawback_tests;

use sui::test_scenario;
use sui::coin;
use sui::sui::SUI;
use tokens::clawback;

// =========================================================================
// Strategy 1: Custodial Vault Tests
// =========================================================================

#[test]
fun test_vault_deposit_and_withdraw() {
    let issuer = @0xA;
    let user = @0xB;
    let mut scenario = test_scenario::begin(issuer);

    // Issuer creates vault
    let cap = clawback::create_vault_for_testing<SUI>(test_scenario::ctx(&mut scenario));

    // User deposits 100 SUI into vault
    test_scenario::next_tx(&mut scenario, user);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        clawback::vault_deposit(&mut vault, coin, test_scenario::ctx(&mut scenario));
        assert!(clawback::vault_balance<SUI>(&vault, user) == 100);
        test_scenario::return_shared(vault);
    };

    // User withdraws 40 SUI
    test_scenario::next_tx(&mut scenario, user);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let withdrawn = clawback::vault_withdraw(&mut vault, 40, test_scenario::ctx(&mut scenario));
        assert!(coin::value(&withdrawn) == 40);
        assert!(clawback::vault_balance<SUI>(&vault, user) == 60);
        coin::burn_for_testing(withdrawn);
        test_scenario::return_shared(vault);
    };

    clawback::destroy_cap_for_testing(cap);
    test_scenario::end(scenario);
}

#[test]
fun test_clawback_from_vault() {
    let issuer = @0xA;
    let user = @0xB;
    let mut scenario = test_scenario::begin(issuer);

    let cap = clawback::create_vault_for_testing<SUI>(test_scenario::ctx(&mut scenario));

    // User deposits 500 SUI
    test_scenario::next_tx(&mut scenario, user);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let coin = coin::mint_for_testing<SUI>(500, test_scenario::ctx(&mut scenario));
        clawback::vault_deposit(&mut vault, coin, test_scenario::ctx(&mut scenario));
        test_scenario::return_shared(vault);
    };

    // Issuer claws back 200 SUI (e.g., OFAC sanctions)
    test_scenario::next_tx(&mut scenario, issuer);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let recovered = clawback::clawback(
            &cap,
            &mut vault,
            user,
            200,
            b"OFAC SDN List - sanctions compliance",
            test_scenario::ctx(&mut scenario),
        );

        assert!(coin::value(&recovered) == 200);
        assert!(clawback::vault_balance<SUI>(&vault, user) == 300);
        assert!(clawback::total_clawed_back<SUI>(&vault) == 200);

        coin::burn_for_testing(recovered);
        test_scenario::return_shared(vault);
    };

    clawback::destroy_cap_for_testing(cap);
    test_scenario::end(scenario);
}

#[test]
fun test_freeze_prevents_withdraw() {
    let issuer = @0xA;
    let user = @0xB;
    let mut scenario = test_scenario::begin(issuer);

    let cap = clawback::create_vault_for_testing<SUI>(test_scenario::ctx(&mut scenario));

    // User deposits
    test_scenario::next_tx(&mut scenario, user);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        clawback::vault_deposit(&mut vault, coin, test_scenario::ctx(&mut scenario));
        test_scenario::return_shared(vault);
    };

    // Issuer freezes the account
    test_scenario::next_tx(&mut scenario, issuer);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        clawback::freeze_account<SUI>(&cap, &mut vault, user);
        assert!(clawback::is_frozen<SUI>(&vault, user) == true);
        test_scenario::return_shared(vault);
    };

    // Issuer can still clawback from frozen account
    test_scenario::next_tx(&mut scenario, issuer);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let recovered = clawback::clawback(
            &cap,
            &mut vault,
            user,
            100,
            b"Frozen account recovery",
            test_scenario::ctx(&mut scenario),
        );
        assert!(coin::value(&recovered) == 100);
        coin::burn_for_testing(recovered);
        test_scenario::return_shared(vault);
    };

    clawback::destroy_cap_for_testing(cap);
    test_scenario::end(scenario);
}

#[test]
#[expected_failure(abort_code = 5)] // E_ACCOUNT_FROZEN
fun test_frozen_account_cannot_withdraw() {
    let issuer = @0xA;
    let user = @0xB;
    let mut scenario = test_scenario::begin(issuer);

    let cap = clawback::create_vault_for_testing<SUI>(test_scenario::ctx(&mut scenario));

    // User deposits
    test_scenario::next_tx(&mut scenario, user);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        clawback::vault_deposit(&mut vault, coin, test_scenario::ctx(&mut scenario));
        test_scenario::return_shared(vault);
    };

    // Freeze
    test_scenario::next_tx(&mut scenario, issuer);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        clawback::freeze_account<SUI>(&cap, &mut vault, user);
        test_scenario::return_shared(vault);
    };

    // User tries to withdraw — should abort
    test_scenario::next_tx(&mut scenario, user);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let coin = clawback::vault_withdraw(&mut vault, 50, test_scenario::ctx(&mut scenario));
        coin::burn_for_testing(coin);
        test_scenario::return_shared(vault);
    };

    clawback::destroy_cap_for_testing(cap);
    test_scenario::end(scenario);
}

#[test]
fun test_unfreeze_restores_access() {
    let issuer = @0xA;
    let user = @0xB;
    let mut scenario = test_scenario::begin(issuer);

    let cap = clawback::create_vault_for_testing<SUI>(test_scenario::ctx(&mut scenario));

    // User deposits
    test_scenario::next_tx(&mut scenario, user);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        clawback::vault_deposit(&mut vault, coin, test_scenario::ctx(&mut scenario));
        test_scenario::return_shared(vault);
    };

    // Freeze then unfreeze
    test_scenario::next_tx(&mut scenario, issuer);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        clawback::freeze_account<SUI>(&cap, &mut vault, user);
        clawback::unfreeze_account<SUI>(&cap, &mut vault, user);
        assert!(clawback::is_frozen<SUI>(&vault, user) == false);
        test_scenario::return_shared(vault);
    };

    // User can withdraw after unfreeze
    test_scenario::next_tx(&mut scenario, user);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let coin = clawback::vault_withdraw(&mut vault, 50, test_scenario::ctx(&mut scenario));
        assert!(coin::value(&coin) == 50);
        coin::burn_for_testing(coin);
        test_scenario::return_shared(vault);
    };

    clawback::destroy_cap_for_testing(cap);
    test_scenario::end(scenario);
}

#[test]
fun test_multiple_users_independent_balances() {
    let issuer = @0xA;
    let alice = @0xB;
    let bob = @0xC;
    let mut scenario = test_scenario::begin(issuer);

    let cap = clawback::create_vault_for_testing<SUI>(test_scenario::ctx(&mut scenario));

    // Alice deposits 200
    test_scenario::next_tx(&mut scenario, alice);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let coin = coin::mint_for_testing<SUI>(200, test_scenario::ctx(&mut scenario));
        clawback::vault_deposit(&mut vault, coin, test_scenario::ctx(&mut scenario));
        test_scenario::return_shared(vault);
    };

    // Bob deposits 300
    test_scenario::next_tx(&mut scenario, bob);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let coin = coin::mint_for_testing<SUI>(300, test_scenario::ctx(&mut scenario));
        clawback::vault_deposit(&mut vault, coin, test_scenario::ctx(&mut scenario));
        test_scenario::return_shared(vault);
    };

    // Clawback from Alice doesn't affect Bob
    test_scenario::next_tx(&mut scenario, issuer);
    {
        let mut vault = test_scenario::take_shared<clawback::ClawbackVault<SUI>>(&scenario);
        let recovered = clawback::clawback(
            &cap, &mut vault, alice, 100, b"compliance", test_scenario::ctx(&mut scenario),
        );
        assert!(clawback::vault_balance<SUI>(&vault, alice) == 100);
        assert!(clawback::vault_balance<SUI>(&vault, bob) == 300);
        coin::burn_for_testing(recovered);
        test_scenario::return_shared(vault);
    };

    clawback::destroy_cap_for_testing(cap);
    test_scenario::end(scenario);
}

// =========================================================================
// Strategy 3: Revocable Grant Tests
// =========================================================================

#[test]
fun test_grant_vesting_linear() {
    let issuer = @0xA;
    let employee = @0xB;
    let mut scenario = test_scenario::begin(issuer);

    let cap = clawback::create_vault_for_testing<SUI>(test_scenario::ctx(&mut scenario));

    // Issue a grant of 1000 SUI vesting over 10 epochs
    test_scenario::next_tx(&mut scenario, issuer);
    {
        let coin = coin::mint_for_testing<SUI>(1000, test_scenario::ctx(&mut scenario));
        clawback::issue_grant(
            &cap,
            coin,
            employee,
            10, // 10 epochs for full vesting
            test_scenario::ctx(&mut scenario),
        );
    };

    // Check vesting at different epochs
    test_scenario::next_tx(&mut scenario, employee);
    {
        let grant = test_scenario::take_shared<clawback::RevocableGrant<SUI>>(&scenario);
        let start = clawback::grant_start_epoch(&grant);

        // At start epoch — nothing vested
        assert!(clawback::vested_amount(&grant, start) == 0);
        // After 5 epochs — 50% vested
        assert!(clawback::vested_amount(&grant, start + 5) == 500);
        // After 10 epochs — fully vested
        assert!(clawback::vested_amount(&grant, start + 10) == 1000);
        // After 20 epochs — still 1000 (capped at original)
        assert!(clawback::vested_amount(&grant, start + 20) == 1000);

        test_scenario::return_shared(grant);
    };

    clawback::destroy_cap_for_testing(cap);
    test_scenario::end(scenario);
}

#[test]
fun test_grant_revoke_unvested() {
    let issuer = @0xA;
    let employee = @0xB;
    let mut scenario = test_scenario::begin(issuer);

    let cap = clawback::create_vault_for_testing<SUI>(test_scenario::ctx(&mut scenario));

    // Issue grant: 1000 SUI, 10 epochs
    test_scenario::next_tx(&mut scenario, issuer);
    {
        let coin = coin::mint_for_testing<SUI>(1000, test_scenario::ctx(&mut scenario));
        clawback::issue_grant(
            &cap, coin, employee, 10, test_scenario::ctx(&mut scenario),
        );
    };

    // After ~5 epochs, issuer revokes unvested portion
    // In test, epoch starts at 0. The grant was created at epoch 0.
    // We simulate "5 epochs later" by passing epoch = 5 to revoke_unvested.
    test_scenario::next_tx(&mut scenario, issuer);
    {
        let mut grant = test_scenario::take_shared<clawback::RevocableGrant<SUI>>(&scenario);

        // At epoch start+5: vested = 500, unvested = 500
        let start = clawback::grant_start_epoch(&grant);
        let revoked = clawback::revoke_unvested(
            &cap, &mut grant, start + 5, test_scenario::ctx(&mut scenario),
        );

        // 500 unvested tokens revoked
        assert!(coin::value(&revoked) == 500);
        // Grant balance now only has the vested portion
        assert!(clawback::grant_balance(&grant) == 500);

        coin::burn_for_testing(revoked);
        test_scenario::return_shared(grant);
    };

    clawback::destroy_cap_for_testing(cap);
    test_scenario::end(scenario);
}

#[test]
#[expected_failure(abort_code = 7)] // E_NOTHING_TO_REVOKE
fun test_revoke_fully_vested_aborts() {
    let issuer = @0xA;
    let mut scenario = test_scenario::begin(issuer);

    let cap = clawback::create_vault_for_testing<SUI>(test_scenario::ctx(&mut scenario));

    test_scenario::next_tx(&mut scenario, issuer);
    {
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        clawback::issue_grant(
            &cap, coin, @0xB, 10, test_scenario::ctx(&mut scenario),
        );
    };

    // Try to revoke after full vesting — nothing to revoke
    test_scenario::next_tx(&mut scenario, issuer);
    {
        let mut grant = test_scenario::take_shared<clawback::RevocableGrant<SUI>>(&scenario);
        let start = clawback::grant_start_epoch(&grant);
        let revoked = clawback::revoke_unvested(
            &cap, &mut grant, start + 100, test_scenario::ctx(&mut scenario),
        );
        coin::burn_for_testing(revoked);
        test_scenario::return_shared(grant);
    };

    clawback::destroy_cap_for_testing(cap);
    test_scenario::end(scenario);
}

#[test]
fun test_grant_claim_and_revoke_lifecycle() {
    let issuer = @0xA;
    let employee = @0xB;
    let mut scenario = test_scenario::begin(issuer);

    let cap = clawback::create_vault_for_testing<SUI>(test_scenario::ctx(&mut scenario));

    // Issue grant: 1000 SUI, 10 epochs
    test_scenario::next_tx(&mut scenario, issuer);
    {
        let coin = coin::mint_for_testing<SUI>(1000, test_scenario::ctx(&mut scenario));
        clawback::issue_grant(
            &cap, coin, employee, 10, test_scenario::ctx(&mut scenario),
        );
    };

    // Employee claims at epoch start (0 vested) — should get 0 claimable
    // We can't test epoch progression in unit tests easily,
    // so we verify the math directly
    test_scenario::next_tx(&mut scenario, employee);
    {
        let grant = test_scenario::take_shared<clawback::RevocableGrant<SUI>>(&scenario);
        let start = clawback::grant_start_epoch(&grant);
        assert!(clawback::claimable_amount(&grant, start) == 0);
        assert!(clawback::claimable_amount(&grant, start + 3) == 300);
        assert!(clawback::claimable_amount(&grant, start + 10) == 1000);
        test_scenario::return_shared(grant);
    };

    // Issuer revokes after 3 epochs: vested=300, unvested=700 revoked
    test_scenario::next_tx(&mut scenario, issuer);
    {
        let mut grant = test_scenario::take_shared<clawback::RevocableGrant<SUI>>(&scenario);
        let start = clawback::grant_start_epoch(&grant);
        let revoked = clawback::revoke_unvested(
            &cap, &mut grant, start + 3, test_scenario::ctx(&mut scenario),
        );
        assert!(coin::value(&revoked) == 700);
        // 300 vested tokens remain for employee to claim
        assert!(clawback::grant_balance(&grant) == 300);
        coin::burn_for_testing(revoked);
        test_scenario::return_shared(grant);
    };

    clawback::destroy_cap_for_testing(cap);
    test_scenario::end(scenario);
}

#[test]
#[expected_failure(abort_code = 0)] // E_NOT_AUTHORIZED
fun test_wrong_recipient_cannot_claim() {
    let issuer = @0xA;
    let employee = @0xB;
    let imposter = @0xC;
    let mut scenario = test_scenario::begin(issuer);

    let cap = clawback::create_vault_for_testing<SUI>(test_scenario::ctx(&mut scenario));

    test_scenario::next_tx(&mut scenario, issuer);
    {
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        clawback::issue_grant(
            &cap, coin, employee, 1, test_scenario::ctx(&mut scenario),
        );
    };

    // Imposter tries to claim — should fail
    test_scenario::next_tx(&mut scenario, imposter);
    {
        let mut grant = test_scenario::take_shared<clawback::RevocableGrant<SUI>>(&scenario);
        let coin = clawback::claim_vested(&mut grant, test_scenario::ctx(&mut scenario));
        coin::burn_for_testing(coin);
        test_scenario::return_shared(grant);
    };

    clawback::destroy_cap_for_testing(cap);
    test_scenario::end(scenario);
}
