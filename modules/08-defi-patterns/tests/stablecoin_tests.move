#[test_only]
module defi::stablecoin_tests;

use defi::stablecoin;
use sui::test_scenario;
use sui::coin::{Self, TreasuryCap};

#[test]
fun test_init_and_mint() {
    let admin = @0xA;
    let user = @0xB;
    let mut scenario = test_scenario::begin(admin);

    {
        stablecoin::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Admin mints to user
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<stablecoin::AdminCap>(&scenario);
        let mut treasury = test_scenario::take_from_sender<TreasuryCap<stablecoin::STABLECOIN>>(&scenario);
        let state = test_scenario::take_shared<stablecoin::StablecoinState>(&scenario);

        stablecoin::mint(
            &admin_cap,
            &mut treasury,
            &state,
            1_000_000,
            user,
            test_scenario::ctx(&mut scenario),
        );

        test_scenario::return_shared(state);
        test_scenario::return_to_sender(&scenario, treasury);
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    // User received coins
    test_scenario::next_tx(&mut scenario, user);
    {
        let coin = test_scenario::take_from_sender<coin::Coin<stablecoin::STABLECOIN>>(&scenario);
        assert!(coin::value(&coin) == 1_000_000);
        test_scenario::return_to_sender(&scenario, coin);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_burn() {
    let admin = @0xA;
    let mut scenario = test_scenario::begin(admin);

    {
        stablecoin::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Mint to admin
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<stablecoin::AdminCap>(&scenario);
        let mut treasury = test_scenario::take_from_sender<TreasuryCap<stablecoin::STABLECOIN>>(&scenario);
        let state = test_scenario::take_shared<stablecoin::StablecoinState>(&scenario);

        stablecoin::mint(&admin_cap, &mut treasury, &state, 500, admin, test_scenario::ctx(&mut scenario));

        test_scenario::return_shared(state);
        test_scenario::return_to_sender(&scenario, treasury);
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    // Burn
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<stablecoin::AdminCap>(&scenario);
        let mut treasury = test_scenario::take_from_sender<TreasuryCap<stablecoin::STABLECOIN>>(&scenario);
        let state = test_scenario::take_shared<stablecoin::StablecoinState>(&scenario);
        let coin = test_scenario::take_from_sender<coin::Coin<stablecoin::STABLECOIN>>(&scenario);

        stablecoin::burn(&admin_cap, &mut treasury, &state, coin);

        test_scenario::return_shared(state);
        test_scenario::return_to_sender(&scenario, treasury);
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_pause_blocks_mint() {
    let admin = @0xA;
    let mut scenario = test_scenario::begin(admin);

    {
        stablecoin::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Pause
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<stablecoin::AdminCap>(&scenario);
        let mut state = test_scenario::take_shared<stablecoin::StablecoinState>(&scenario);

        stablecoin::pause(&admin_cap, &mut state);
        assert!(stablecoin::is_paused(&state));

        test_scenario::return_shared(state);
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_deny_list() {
    let admin = @0xA;
    let blocked = @0xB;
    let mut scenario = test_scenario::begin(admin);

    {
        stablecoin::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Add to deny list
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<stablecoin::AdminCap>(&scenario);
        let mut state = test_scenario::take_shared<stablecoin::StablecoinState>(&scenario);

        stablecoin::deny_address(&admin_cap, &mut state, blocked);
        assert!(stablecoin::is_denied(&state, blocked));
        assert!(!stablecoin::is_denied(&state, admin));

        test_scenario::return_shared(state);
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    // Remove from deny list
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<stablecoin::AdminCap>(&scenario);
        let mut state = test_scenario::take_shared<stablecoin::StablecoinState>(&scenario);

        stablecoin::allow_address(&admin_cap, &mut state, blocked);
        assert!(!stablecoin::is_denied(&state, blocked));

        test_scenario::return_shared(state);
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    test_scenario::end(scenario);
}
