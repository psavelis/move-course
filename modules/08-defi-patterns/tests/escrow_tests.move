#[test_only]
module defi::escrow_tests;

use defi::escrow;
use sui::test_scenario;
use sui::coin;
use sui::sui::SUI;
use sui::clock;

#[test]
fun test_create_and_claim_after_unlock() {
    let sender = @0xA;
    let recipient = @0xB;
    let mut scenario = test_scenario::begin(sender);

    let mut test_clock = clock::create_for_testing(test_scenario::ctx(&mut scenario));

    // Sender creates escrow unlocking at t=1000
    {
        let coin = coin::mint_for_testing<SUI>(1000, test_scenario::ctx(&mut scenario));
        escrow::create(coin, recipient, 1000, test_scenario::ctx(&mut scenario));
    };

    // Advance clock past unlock time
    clock::set_for_testing(&mut test_clock, 1001);

    // Recipient claims
    test_scenario::next_tx(&mut scenario, recipient);
    {
        let mut esc = test_scenario::take_shared<escrow::Escrow<SUI>>(&scenario);
        let claimed = escrow::claim(&mut esc, &test_clock, test_scenario::ctx(&mut scenario));
        assert!(coin::value(&claimed) == 1000);
        assert!(escrow::is_completed(&esc));
        coin::burn_for_testing(claimed);
        test_scenario::return_shared(esc);
    };

    clock::destroy_for_testing(test_clock);
    test_scenario::end(scenario);
}

#[test]
fun test_sender_cancels_before_unlock() {
    let sender = @0xA;
    let recipient = @0xB;
    let mut scenario = test_scenario::begin(sender);

    let mut test_clock = clock::create_for_testing(test_scenario::ctx(&mut scenario));
    clock::set_for_testing(&mut test_clock, 500);

    // Create escrow unlocking at t=1000
    {
        let coin = coin::mint_for_testing<SUI>(2000, test_scenario::ctx(&mut scenario));
        escrow::create(coin, recipient, 1000, test_scenario::ctx(&mut scenario));
    };

    // Sender cancels before unlock (clock is at 500 < 1000)
    test_scenario::next_tx(&mut scenario, sender);
    {
        let mut esc = test_scenario::take_shared<escrow::Escrow<SUI>>(&scenario);
        let refund = escrow::cancel(&mut esc, &test_clock, test_scenario::ctx(&mut scenario));
        assert!(coin::value(&refund) == 2000);
        assert!(escrow::is_completed(&esc));
        coin::burn_for_testing(refund);
        test_scenario::return_shared(esc);
    };

    clock::destroy_for_testing(test_clock);
    test_scenario::end(scenario);
}

#[test]
#[expected_failure]
fun test_recipient_cannot_claim_before_unlock() {
    let sender = @0xA;
    let recipient = @0xB;
    let mut scenario = test_scenario::begin(sender);

    let mut test_clock = clock::create_for_testing(test_scenario::ctx(&mut scenario));
    clock::set_for_testing(&mut test_clock, 500);

    {
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        escrow::create(coin, recipient, 1000, test_scenario::ctx(&mut scenario));
    };

    // Recipient tries to claim before unlock — should abort
    test_scenario::next_tx(&mut scenario, recipient);
    {
        let mut esc = test_scenario::take_shared<escrow::Escrow<SUI>>(&scenario);
        let claimed = escrow::claim(&mut esc, &test_clock, test_scenario::ctx(&mut scenario));
        coin::burn_for_testing(claimed);
        test_scenario::return_shared(esc);
    };

    clock::destroy_for_testing(test_clock);
    test_scenario::end(scenario);
}

#[test]
#[expected_failure]
fun test_sender_cannot_cancel_after_unlock() {
    let sender = @0xA;
    let recipient = @0xB;
    let mut scenario = test_scenario::begin(sender);

    let mut test_clock = clock::create_for_testing(test_scenario::ctx(&mut scenario));

    {
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        escrow::create(coin, recipient, 1000, test_scenario::ctx(&mut scenario));
    };

    // Clock past unlock
    clock::set_for_testing(&mut test_clock, 2000);

    // Sender tries to cancel after unlock — should abort
    test_scenario::next_tx(&mut scenario, sender);
    {
        let mut esc = test_scenario::take_shared<escrow::Escrow<SUI>>(&scenario);
        let refund = escrow::cancel(&mut esc, &test_clock, test_scenario::ctx(&mut scenario));
        coin::burn_for_testing(refund);
        test_scenario::return_shared(esc);
    };

    clock::destroy_for_testing(test_clock);
    test_scenario::end(scenario);
}

#[test]
#[expected_failure]
fun test_wrong_party_cannot_claim() {
    let sender = @0xA;
    let recipient = @0xB;
    let attacker = @0xC;
    let mut scenario = test_scenario::begin(sender);

    let mut test_clock = clock::create_for_testing(test_scenario::ctx(&mut scenario));
    clock::set_for_testing(&mut test_clock, 2000);

    {
        let coin = coin::mint_for_testing<SUI>(100, test_scenario::ctx(&mut scenario));
        escrow::create(coin, recipient, 1000, test_scenario::ctx(&mut scenario));
    };

    // Attacker (neither sender nor recipient) tries to claim
    test_scenario::next_tx(&mut scenario, attacker);
    {
        let mut esc = test_scenario::take_shared<escrow::Escrow<SUI>>(&scenario);
        let claimed = escrow::claim(&mut esc, &test_clock, test_scenario::ctx(&mut scenario));
        coin::burn_for_testing(claimed);
        test_scenario::return_shared(esc);
    };

    clock::destroy_for_testing(test_clock);
    test_scenario::end(scenario);
}
