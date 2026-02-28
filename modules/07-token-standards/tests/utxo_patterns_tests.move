#[test_only]
module tokens::utxo_patterns_tests;

use sui::test_scenario;
use sui::coin;
use sui::sui::SUI;
use tokens::utxo_patterns;

// =========================================================================
// Pattern 1 — Simple Pay
// =========================================================================

#[test]
fun test_simple_pay() {
    let sender = @0xA;
    let recipient = @0xB;
    let mut scenario = test_scenario::begin(sender);

    // Create a coin with 100 SUI
    {
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        transfer::public_transfer(coin, sender);
    };

    // Pay 30 to recipient, keep 70 as change
    test_scenario::next_tx(&mut scenario, sender);
    {
        let mut coin = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        utxo_patterns::simple_pay(&mut coin, 30, recipient, test_scenario::ctx(&mut scenario));
        // Change remains: 70
        assert!(coin::value(&coin) == 70);
        test_scenario::return_to_sender(&scenario, coin);
    };

    // Recipient received exactly 30
    test_scenario::next_tx(&mut scenario, recipient);
    {
        let received = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        assert!(coin::value(&received) == 30);
        test_scenario::return_to_sender(&scenario, received);
    };

    test_scenario::end(scenario);
}

#[test]
#[expected_failure(abort_code = 0)] // E_ZERO_AMOUNT
fun test_simple_pay_zero_aborts() {
    let sender = @0xA;
    let mut scenario = test_scenario::begin(sender);
    {
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        transfer::public_transfer(coin, sender);
    };
    test_scenario::next_tx(&mut scenario, sender);
    {
        let mut coin = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        utxo_patterns::simple_pay(&mut coin, 0, @0xB, test_scenario::ctx(&mut scenario));
        test_scenario::return_to_sender(&scenario, coin);
    };
    test_scenario::end(scenario);
}

#[test]
#[expected_failure(abort_code = 1)] // E_INSUFFICIENT
fun test_simple_pay_insufficient_aborts() {
    let sender = @0xA;
    let mut scenario = test_scenario::begin(sender);
    {
        let coin = coin::mint_for_testing<SUI>(10, test_scenario::ctx(&mut scenario));
        transfer::public_transfer(coin, sender);
    };
    test_scenario::next_tx(&mut scenario, sender);
    {
        let mut coin = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        utxo_patterns::simple_pay(&mut coin, 100, @0xB, test_scenario::ctx(&mut scenario));
        test_scenario::return_to_sender(&scenario, coin);
    };
    test_scenario::end(scenario);
}

// =========================================================================
// Pattern 2 — Consolidate
// =========================================================================

#[test]
fun test_consolidate_multiple_coins() {
    let sender = @0xA;
    let mut scenario = test_scenario::begin(sender);

    // Create primary coin + 3 additional coins (simulating received UTXOs)
    {
        let c1 = coin::mint_for_testing<SUI>(10, test_scenario::ctx(&mut scenario));
        let c2 = coin::mint_for_testing<SUI>(20, test_scenario::ctx(&mut scenario));
        let c3 = coin::mint_for_testing<SUI>(30, test_scenario::ctx(&mut scenario));
        let primary = coin::mint_for_testing<SUI>(40, test_scenario::ctx(&mut scenario));
        transfer::public_transfer(c1, sender);
        transfer::public_transfer(c2, sender);
        transfer::public_transfer(c3, sender);
        transfer::public_transfer(primary, sender);
    };

    test_scenario::next_tx(&mut scenario, sender);
    {
        // Take coins individually and consolidate
        let mut primary = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        let c1 = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        let c2 = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        let c3 = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);

        let initial_total = coin::value(&primary) + coin::value(&c1) + coin::value(&c2) + coin::value(&c3);
        let others = vector[c1, c2, c3];

        utxo_patterns::consolidate(&mut primary, others);

        // All coins merged into primary
        assert!(coin::value(&primary) == initial_total);
        test_scenario::return_to_sender(&scenario, primary);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_consolidate_empty_vector() {
    let sender = @0xA;
    let mut scenario = test_scenario::begin(sender);
    {
        let primary = coin::mint_for_testing<SUI>(50, test_scenario::ctx(&mut scenario));
        transfer::public_transfer(primary, sender);
    };
    test_scenario::next_tx(&mut scenario, sender);
    {
        let mut primary = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        utxo_patterns::consolidate(&mut primary, vector[]);
        assert!(coin::value(&primary) == 50);
        test_scenario::return_to_sender(&scenario, primary);
    };
    test_scenario::end(scenario);
}

// =========================================================================
// Pattern 3 — Batch Pay
// =========================================================================

#[test]
fun test_batch_pay_multiple_recipients() {
    let sender = @0xA;
    let alice = @0xB;
    let bob = @0xC;
    let carol = @0xD;
    let mut scenario = test_scenario::begin(sender);

    {
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        transfer::public_transfer(coin, sender);
    };

    test_scenario::next_tx(&mut scenario, sender);
    {
        let mut coin = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        utxo_patterns::batch_pay(
            &mut coin,
            vector[30, 25, 10],
            vector[alice, bob, carol],
            test_scenario::ctx(&mut scenario),
        );
        // Change: 100 - 30 - 25 - 10 = 35
        assert!(coin::value(&coin) == 35);
        test_scenario::return_to_sender(&scenario, coin);
    };

    // Verify each recipient received the correct amount
    test_scenario::next_tx(&mut scenario, alice);
    {
        let c = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        assert!(coin::value(&c) == 30);
        test_scenario::return_to_sender(&scenario, c);
    };
    test_scenario::next_tx(&mut scenario, bob);
    {
        let c = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        assert!(coin::value(&c) == 25);
        test_scenario::return_to_sender(&scenario, c);
    };
    test_scenario::next_tx(&mut scenario, carol);
    {
        let c = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        assert!(coin::value(&c) == 10);
        test_scenario::return_to_sender(&scenario, c);
    };

    test_scenario::end(scenario);
}

#[test]
#[expected_failure(abort_code = 3)] // E_MISMATCH
fun test_batch_pay_mismatch_aborts() {
    let sender = @0xA;
    let mut scenario = test_scenario::begin(sender);
    {
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        transfer::public_transfer(coin, sender);
    };
    test_scenario::next_tx(&mut scenario, sender);
    {
        let mut coin = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        // 3 amounts but only 2 recipients
        utxo_patterns::batch_pay(
            &mut coin,
            vector[10, 20, 30],
            vector[@0xB, @0xC],
            test_scenario::ctx(&mut scenario),
        );
        test_scenario::return_to_sender(&scenario, coin);
    };
    test_scenario::end(scenario);
}

#[test]
#[expected_failure(abort_code = 1)] // E_INSUFFICIENT
fun test_batch_pay_insufficient_aborts() {
    let sender = @0xA;
    let mut scenario = test_scenario::begin(sender);
    {
        let coin = coin::mint_for_testing<SUI>(10, test_scenario::ctx(&mut scenario));
        transfer::public_transfer(coin, sender);
    };
    test_scenario::next_tx(&mut scenario, sender);
    {
        let mut coin = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        utxo_patterns::batch_pay(
            &mut coin,
            vector[50, 50],
            vector[@0xB, @0xC],
            test_scenario::ctx(&mut scenario),
        );
        test_scenario::return_to_sender(&scenario, coin);
    };
    test_scenario::end(scenario);
}

// =========================================================================
// Pattern 4 — Pay Exact
// =========================================================================

#[test]
fun test_pay_exact() {
    let sender = @0xA;
    let recipient = @0xB;
    let mut scenario = test_scenario::begin(sender);

    {
        let coin = coin::mint_for_testing<SUI>(50, test_scenario::ctx(&mut scenario));
        transfer::public_transfer(coin, sender);
    };

    test_scenario::next_tx(&mut scenario, sender);
    {
        let coin = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        // Entire coin is consumed — no change
        utxo_patterns::pay_exact(coin, recipient);
    };

    // Recipient received 50
    test_scenario::next_tx(&mut scenario, recipient);
    {
        let c = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        assert!(coin::value(&c) == 50);
        test_scenario::return_to_sender(&scenario, c);
    };

    test_scenario::end(scenario);
}

// =========================================================================
// Pattern 5 — Coin Selection
// =========================================================================

#[test]
fun test_coin_select_and_pay() {
    let sender = @0xA;
    let recipient = @0xB;
    let mut scenario = test_scenario::begin(sender);

    // Create 3 coins of different sizes (like wallet UTXOs)
    {
        let c1 = coin::mint_for_testing<SUI>(15, test_scenario::ctx(&mut scenario));
        let c2 = coin::mint_for_testing<SUI>(25, test_scenario::ctx(&mut scenario));
        let c3 = coin::mint_for_testing<SUI>(60, test_scenario::ctx(&mut scenario));
        transfer::public_transfer(c1, sender);
        transfer::public_transfer(c2, sender);
        transfer::public_transfer(c3, sender);
    };

    test_scenario::next_tx(&mut scenario, sender);
    {
        let c1 = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        let c2 = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        let c3 = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);

        let coins = vector[c1, c2, c3];
        // Total: 100, paying 40, expect 60 change
        let change = utxo_patterns::coin_select_and_pay(
            coins, 40, recipient, test_scenario::ctx(&mut scenario),
        );
        assert!(coin::value(&change) == 60);
        // Destroy change coin in test
        coin::burn_for_testing(change);
    };

    // Recipient received exactly 40
    test_scenario::next_tx(&mut scenario, recipient);
    {
        let c = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        assert!(coin::value(&c) == 40);
        test_scenario::return_to_sender(&scenario, c);
    };

    test_scenario::end(scenario);
}

#[test]
#[expected_failure(abort_code = 1)] // E_INSUFFICIENT
fun test_coin_select_insufficient_aborts() {
    let sender = @0xA;
    let mut scenario = test_scenario::begin(sender);
    {
        let c1 = coin::mint_for_testing<SUI>(5, test_scenario::ctx(&mut scenario));
        let c2 = coin::mint_for_testing<SUI>(10, test_scenario::ctx(&mut scenario));
        transfer::public_transfer(c1, sender);
        transfer::public_transfer(c2, sender);
    };
    test_scenario::next_tx(&mut scenario, sender);
    {
        let c1 = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        let c2 = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        let change = utxo_patterns::coin_select_and_pay(
            vector[c1, c2], 100, @0xB, test_scenario::ctx(&mut scenario),
        );
        coin::burn_for_testing(change);
    };
    test_scenario::end(scenario);
}

// =========================================================================
// Full Lifecycle — UTXO chain
//
// Demonstrates a realistic sequence of UTXO operations:
// 1. Start with a single large coin
// 2. Split into multiple payments (batch pay)
// 3. Recipient consolidates received coins
// 4. Recipient pays exact to another party
// =========================================================================

#[test]
fun test_full_utxo_lifecycle() {
    let alice = @0xA;
    let bob = @0xB;
    let carol = @0xC;
    let mut scenario = test_scenario::begin(alice);

    // Alice starts with 1000 SUI (one big UTXO)
    {
        let coin = coin::mint_for_testing<SUI>(1000, test_scenario::ctx(&mut scenario));
        transfer::public_transfer(coin, alice);
    };

    // Step 1: Alice batch-pays Bob 200 and Carol 300
    test_scenario::next_tx(&mut scenario, alice);
    {
        let mut coin = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        utxo_patterns::batch_pay(
            &mut coin,
            vector[200, 300],
            vector[bob, carol],
            test_scenario::ctx(&mut scenario),
        );
        // Alice has 500 change
        assert!(coin::value(&coin) == 500);
        test_scenario::return_to_sender(&scenario, coin);
    };

    // Step 2: Alice pays Bob another 100 (separate tx)
    test_scenario::next_tx(&mut scenario, alice);
    {
        let mut coin = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        utxo_patterns::simple_pay(&mut coin, 100, bob, test_scenario::ctx(&mut scenario));
        assert!(coin::value(&coin) == 400);
        test_scenario::return_to_sender(&scenario, coin);
    };

    // Step 3: Bob consolidates his two received coins (200 + 100)
    test_scenario::next_tx(&mut scenario, bob);
    {
        let mut primary = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        let second = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        utxo_patterns::consolidate(&mut primary, vector[second]);
        assert!(coin::value(&primary) == 300);
        test_scenario::return_to_sender(&scenario, primary);
    };

    // Step 4: Bob pays Carol exactly 300 (full coin, no change)
    test_scenario::next_tx(&mut scenario, bob);
    {
        let coin = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        utxo_patterns::pay_exact(coin, carol);
    };

    // Carol should now have 300 + 300 = 600 total (2 coin objects)
    test_scenario::next_tx(&mut scenario, carol);
    {
        let c1 = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        let c2 = test_scenario::take_from_sender<coin::Coin<SUI>>(&scenario);
        let total = coin::value(&c1) + coin::value(&c2);
        assert!(total == 600);
        test_scenario::return_to_sender(&scenario, c1);
        test_scenario::return_to_sender(&scenario, c2);
    };

    test_scenario::end(scenario);
}
