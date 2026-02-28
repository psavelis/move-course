#[test_only]
module defi::flash_loan_tests;

use defi::flash_loan;
use sui::test_scenario;
use sui::coin;
use sui::sui::SUI;

#[test]
fun test_flash_borrow_and_repay() {
    let lp = @0xA;
    let borrower = @0xB;
    let mut scenario = test_scenario::begin(lp);

    // Create pool with 10,000 SUI and 30 bps fee
    {
        let liquidity = coin::mint_for_testing<SUI>(10_000, test_scenario::ctx(&mut scenario));
        flash_loan::create_pool(liquidity, 30, test_scenario::ctx(&mut scenario));
    };

    // Borrower takes a flash loan
    test_scenario::next_tx(&mut scenario, borrower);
    {
        let mut pool = test_scenario::take_shared<flash_loan::Pool<SUI>>(&scenario);

        let (borrowed, receipt) = flash_loan::borrow(
            &mut pool,
            1_000,
            test_scenario::ctx(&mut scenario),
        );

        assert!(coin::value(&borrowed) == 1_000);
        assert!(flash_loan::receipt_borrow_amount(&receipt) == 1_000);

        // Simulate profit: borrower has the borrowed amount + extra to cover fee
        let fee = flash_loan::receipt_fee_amount(&receipt);
        let extra = coin::mint_for_testing<SUI>(fee, test_scenario::ctx(&mut scenario));
        let mut payment = borrowed;
        coin::join(&mut payment, extra);

        // Repay — this consumes the receipt (hot potato consumed)
        flash_loan::repay(&mut pool, payment, receipt);

        // Pool should have original balance + fee
        assert!(flash_loan::pool_balance(&pool) >= 10_000 + fee);

        test_scenario::return_shared(pool);
    };

    test_scenario::end(scenario);
}

#[test]
#[expected_failure]
fun test_insufficient_repayment_aborts() {
    let lp = @0xA;
    let borrower = @0xB;
    let mut scenario = test_scenario::begin(lp);

    {
        let liquidity = coin::mint_for_testing<SUI>(10_000, test_scenario::ctx(&mut scenario));
        flash_loan::create_pool(liquidity, 30, test_scenario::ctx(&mut scenario));
    };

    test_scenario::next_tx(&mut scenario, borrower);
    {
        let mut pool = test_scenario::take_shared<flash_loan::Pool<SUI>>(&scenario);

        let (borrowed, receipt) = flash_loan::borrow(
            &mut pool,
            1_000,
            test_scenario::ctx(&mut scenario),
        );

        // Try to repay with LESS than borrowed + fee — should abort
        flash_loan::repay(&mut pool, borrowed, receipt);

        test_scenario::return_shared(pool);
    };

    test_scenario::end(scenario);
}

// Note: You CANNOT write a test where the receipt is simply dropped/ignored.
// The following would not compile:
//
// fun test_drop_receipt() {
//     let (borrowed, receipt) = flash_loan::borrow(&mut pool, 100, ctx);
//     coin::burn_for_testing(borrowed);
//     // receipt goes out of scope — COMPILE ERROR: FlashReceipt has no `drop`
// }
//
// This is the hot potato guarantee: the compiler enforces repayment.

#[test]
fun test_pool_deposit() {
    let lp = @0xA;
    let mut scenario = test_scenario::begin(lp);

    {
        let liquidity = coin::mint_for_testing<SUI>(5_000, test_scenario::ctx(&mut scenario));
        flash_loan::create_pool(liquidity, 30, test_scenario::ctx(&mut scenario));
    };

    // Add more liquidity
    test_scenario::next_tx(&mut scenario, lp);
    {
        let mut pool = test_scenario::take_shared<flash_loan::Pool<SUI>>(&scenario);
        let more = coin::mint_for_testing<SUI>(3_000, test_scenario::ctx(&mut scenario));
        flash_loan::deposit(&mut pool, more);
        assert!(flash_loan::pool_balance(&pool) == 8_000);
        test_scenario::return_shared(pool);
    };

    test_scenario::end(scenario);
}
