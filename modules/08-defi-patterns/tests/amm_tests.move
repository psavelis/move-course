#[test_only]
module defi::amm_tests;

use defi::amm;
use sui::test_scenario;
use sui::coin;
use sui::sui::SUI;

// Test coin types
public struct USDC has drop {}
public struct ETH has drop {}

#[test]
fun test_create_pool_and_check_reserves() {
    let creator = @0xA;
    let mut scenario = test_scenario::begin(creator);

    {
        let sui_coin = coin::mint_for_testing<SUI>(10_000, test_scenario::ctx(&mut scenario));
        let usdc_coin = coin::mint_for_testing<USDC>(50_000, test_scenario::ctx(&mut scenario));
        amm::create_pool(sui_coin, usdc_coin, 30, test_scenario::ctx(&mut scenario));
    };

    test_scenario::next_tx(&mut scenario, creator);
    {
        let pool = test_scenario::take_shared<amm::Pool<SUI, USDC>>(&scenario);
        assert!(amm::reserve_x(&pool) == 10_000);
        assert!(amm::reserve_y(&pool) == 50_000);
        assert!(amm::lp_supply(&pool) > 0);
        test_scenario::return_shared(pool);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_swap_x_for_y() {
    let creator = @0xA;
    let trader = @0xB;
    let mut scenario = test_scenario::begin(creator);

    // Create pool: 10,000 SUI / 50,000 USDC, 0.3% fee
    {
        let sui_coin = coin::mint_for_testing<SUI>(10_000, test_scenario::ctx(&mut scenario));
        let usdc_coin = coin::mint_for_testing<USDC>(50_000, test_scenario::ctx(&mut scenario));
        amm::create_pool(sui_coin, usdc_coin, 30, test_scenario::ctx(&mut scenario));
    };

    // Trader swaps 1,000 SUI for USDC
    test_scenario::next_tx(&mut scenario, trader);
    {
        let mut pool = test_scenario::take_shared<amm::Pool<SUI, USDC>>(&scenario);
        let swap_in = coin::mint_for_testing<SUI>(1_000, test_scenario::ctx(&mut scenario));

        let usdc_out = amm::swap_x_for_y(&mut pool, swap_in, 1, test_scenario::ctx(&mut scenario));

        // With constant product: y_out should be roughly 4,500 USDC
        // (10000 * 50000 = k, new_x ≈ 11000, new_y ≈ 45454, out ≈ 4545)
        assert!(coin::value(&usdc_out) > 4000);
        assert!(coin::value(&usdc_out) < 5000);

        // Reserves updated
        assert!(amm::reserve_x(&pool) == 11_000);

        coin::burn_for_testing(usdc_out);
        test_scenario::return_shared(pool);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_swap_y_for_x() {
    let creator = @0xA;
    let trader = @0xB;
    let mut scenario = test_scenario::begin(creator);

    {
        let sui_coin = coin::mint_for_testing<SUI>(10_000, test_scenario::ctx(&mut scenario));
        let usdc_coin = coin::mint_for_testing<USDC>(50_000, test_scenario::ctx(&mut scenario));
        amm::create_pool(sui_coin, usdc_coin, 30, test_scenario::ctx(&mut scenario));
    };

    // Trader swaps 5,000 USDC for SUI
    test_scenario::next_tx(&mut scenario, trader);
    {
        let mut pool = test_scenario::take_shared<amm::Pool<SUI, USDC>>(&scenario);
        let swap_in = coin::mint_for_testing<USDC>(5_000, test_scenario::ctx(&mut scenario));

        let sui_out = amm::swap_y_for_x(&mut pool, swap_in, 1, test_scenario::ctx(&mut scenario));

        // Should get roughly 909 SUI
        assert!(coin::value(&sui_out) > 800);
        assert!(coin::value(&sui_out) < 1000);

        coin::burn_for_testing(sui_out);
        test_scenario::return_shared(pool);
    };

    test_scenario::end(scenario);
}

#[test]
#[expected_failure]
fun test_slippage_protection() {
    let creator = @0xA;
    let trader = @0xB;
    let mut scenario = test_scenario::begin(creator);

    {
        let sui_coin = coin::mint_for_testing<SUI>(10_000, test_scenario::ctx(&mut scenario));
        let usdc_coin = coin::mint_for_testing<USDC>(50_000, test_scenario::ctx(&mut scenario));
        amm::create_pool(sui_coin, usdc_coin, 30, test_scenario::ctx(&mut scenario));
    };

    test_scenario::next_tx(&mut scenario, trader);
    {
        let mut pool = test_scenario::take_shared<amm::Pool<SUI, USDC>>(&scenario);
        let swap_in = coin::mint_for_testing<SUI>(1_000, test_scenario::ctx(&mut scenario));

        // min_y_out set unrealistically high — should abort with E_SLIPPAGE
        let usdc_out = amm::swap_x_for_y(
            &mut pool,
            swap_in,
            999_999, // unrealistic minimum
            test_scenario::ctx(&mut scenario),
        );

        coin::burn_for_testing(usdc_out);
        test_scenario::return_shared(pool);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_add_and_remove_liquidity() {
    let creator = @0xA;
    let mut scenario = test_scenario::begin(creator);

    {
        let sui_coin = coin::mint_for_testing<SUI>(10_000, test_scenario::ctx(&mut scenario));
        let usdc_coin = coin::mint_for_testing<USDC>(50_000, test_scenario::ctx(&mut scenario));
        amm::create_pool(sui_coin, usdc_coin, 30, test_scenario::ctx(&mut scenario));
    };

    // Add more liquidity
    test_scenario::next_tx(&mut scenario, creator);
    {
        let mut pool = test_scenario::take_shared<amm::Pool<SUI, USDC>>(&scenario);
        let sui_add = coin::mint_for_testing<SUI>(1_000, test_scenario::ctx(&mut scenario));
        let usdc_add = coin::mint_for_testing<USDC>(5_000, test_scenario::ctx(&mut scenario));

        let lp = amm::add_liquidity(&mut pool, sui_add, usdc_add, test_scenario::ctx(&mut scenario));
        assert!(coin::value(&lp) > 0);

        assert!(amm::reserve_x(&pool) == 11_000);
        assert!(amm::reserve_y(&pool) == 55_000);

        // Remove the LP tokens
        let (x_back, y_back) = amm::remove_liquidity(&mut pool, lp, test_scenario::ctx(&mut scenario));
        assert!(coin::value(&x_back) > 0);
        assert!(coin::value(&y_back) > 0);

        coin::burn_for_testing(x_back);
        coin::burn_for_testing(y_back);
        test_scenario::return_shared(pool);
    };

    test_scenario::end(scenario);
}
