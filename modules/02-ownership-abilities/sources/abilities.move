/// Module 02 — Ownership & Abilities
///
/// Demonstrates how Move abilities control what operations are permitted
/// on values. Covers copy, drop, store, key, and the hot potato pattern.
module ownership::abilities;

use std::string::String;

// === Error Codes ===

const E_INSUFFICIENT_VALUE: u64 = 0;

// === Structs with Different Ability Combinations ===

/// copy + drop + store — freely copyable, discardable, and storable.
/// Behaves like a Solidity value type in memory.
public struct Ticket has copy, drop, store {
    event_id: u64,
    seat: u64,
}

/// key + store — a persistent on-chain object. Cannot be copied or
/// silently dropped. Must be explicitly transferred, shared, or destroyed.
public struct UniqueAsset has key, store {
    id: UID,
    name: String,
    value: u64,
}

/// drop only — can be discarded but not copied or stored.
/// Good for ephemeral proofs or intermediate computation results.
public struct Receipt has drop {
    operation: String,
    amount: u64,
}

/// No abilities — the "hot potato". Must be created AND consumed
/// in the same transaction. Cannot be stored, copied, or dropped.
public struct Obligation {
    required_amount: u64,
}

// === Ticket (copy + drop + store) ===

public fun new_ticket(event_id: u64, seat: u64): Ticket {
    Ticket { event_id, seat }
}

public fun ticket_event(ticket: &Ticket): u64 {
    ticket.event_id
}

public fun ticket_seat(ticket: &Ticket): u64 {
    ticket.seat
}

/// Demonstrates copy semantics — caller gets an independent duplicate.
public fun duplicate_ticket(ticket: &Ticket): Ticket {
    *ticket // dereference-copy works because Ticket has `copy`
}

// === UniqueAsset (key + store) ===

public fun new_asset(name: String, value: u64, ctx: &mut TxContext): UniqueAsset {
    UniqueAsset {
        id: object::new(ctx),
        name,
        value,
    }
}

public fun asset_name(asset: &UniqueAsset): &String {
    &asset.name
}

public fun asset_value(asset: &UniqueAsset): u64 {
    asset.value
}

/// Destroys the asset, returning its inner value.
/// This is the ONLY way to "get rid of" a UniqueAsset without
/// transferring it — you must explicitly unpack it.
public fun destroy_asset(asset: UniqueAsset): u64 {
    let UniqueAsset { id, name: _, value } = asset;
    object::delete(id);
    value
}

// === Receipt (drop only) ===

public fun new_receipt(operation: String, amount: u64): Receipt {
    Receipt { operation, amount }
}

public fun receipt_amount(receipt: &Receipt): u64 {
    receipt.amount
}

// Receipt has `drop`, so it can be silently ignored after creation.
// No explicit destructor needed (but you can read it first).

// === Obligation (no abilities — hot potato) ===

/// Creates an obligation that MUST be fulfilled before the transaction ends.
/// The caller must pass this value to `fulfill_obligation()`.
public fun create_obligation(required_amount: u64): Obligation {
    Obligation { required_amount }
}

/// Fulfills (consumes) the obligation by providing at least the required amount.
/// This unpacks the struct, which is the only way to consume a type with
/// no abilities.
public fun fulfill_obligation(obligation: Obligation, provided: u64) {
    let Obligation { required_amount } = obligation;
    assert!(provided >= required_amount, E_INSUFFICIENT_VALUE);
    // obligation is now consumed — struct has been unpacked
}

/// Returns the required amount without consuming the obligation.
public fun obligation_required(obligation: &Obligation): u64 {
    obligation.required_amount
}
