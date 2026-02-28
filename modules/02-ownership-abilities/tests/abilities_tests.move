#[test_only]
module ownership::abilities_tests;

use ownership::abilities;
use std::string;

#[test]
fun test_ticket_copy_semantics() {
    let ticket = abilities::new_ticket(1, 42);
    let ticket_copy = abilities::duplicate_ticket(&ticket);
    // Both exist independently — this is only possible because Ticket has `copy`
    assert!(abilities::ticket_event(&ticket) == abilities::ticket_event(&ticket_copy));
    assert!(abilities::ticket_seat(&ticket) == abilities::ticket_seat(&ticket_copy));
}

#[test]
fun test_ticket_drop() {
    let ticket = abilities::new_ticket(1, 42);
    // Ticket has `drop` — it can be silently discarded.
    // This function ends without using `ticket`, which is fine.
    let _ = ticket;
}

#[test]
fun test_unique_asset_lifecycle() {
    let ctx = &mut tx_context::dummy();
    let asset = abilities::new_asset(string::utf8(b"Gold Bar"), 1000, ctx);

    assert!(abilities::asset_value(&asset) == 1000);
    assert!(*abilities::asset_name(&asset) == string::utf8(b"Gold Bar"));

    // Must explicitly destroy — cannot just ignore it
    let recovered_value = abilities::destroy_asset(asset);
    assert!(recovered_value == 1000);
}

#[test]
fun test_receipt_is_ephemeral() {
    let receipt = abilities::new_receipt(string::utf8(b"deposit"), 500);
    assert!(abilities::receipt_amount(&receipt) == 500);
    // Receipt has `drop` — it vanishes here without explicit destruction.
    // No compiler error.
}

#[test]
fun test_hot_potato_fulfilled() {
    // Create an obligation — this value MUST be consumed
    let obligation = abilities::create_obligation(100);
    assert!(abilities::obligation_required(&obligation) == 100);

    // Fulfill it by providing enough
    abilities::fulfill_obligation(obligation, 150);
    // obligation is now consumed (unpacked) — transaction can complete
}

#[test]
#[expected_failure]
fun test_hot_potato_insufficient_fulfillment() {
    let obligation = abilities::create_obligation(100);
    // Providing less than required — should abort
    abilities::fulfill_obligation(obligation, 50);
}

// Note: you cannot write a test for "forgetting" a hot potato because
// the code would not compile. The compiler rejects any code path where
// an Obligation value is not consumed. This is the point — enforcement
// happens at compile time, not runtime.

#[test]
fun test_unique_asset_cannot_be_copied() {
    // UniqueAsset does NOT have `copy`. You cannot do:
    //   let asset2 = asset1;  // this MOVES asset1
    //   use(asset1);           // compile error: asset1 already moved
    //
    // This test verifies the move-then-destroy lifecycle.
    let ctx = &mut tx_context::dummy();
    let asset = abilities::new_asset(string::utf8(b"Unique"), 1, ctx);
    // Move asset into the destroy function — cannot use `asset` after this
    let value = abilities::destroy_asset(asset);
    assert!(value == 1);
}
