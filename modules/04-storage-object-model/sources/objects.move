/// Module 04 — Storage & Object Model
///
/// Demonstrates object creation, ownership types (owned, shared, immutable),
/// dynamic fields, and object lifecycle management.
#[allow(lint(self_transfer, custom_state_change))]
module storage::objects;

use sui::dynamic_field as df;
use std::string::String;

// === Error Codes ===

const E_NOT_OWNER: u64 = 0;

// === Structs ===

/// A user profile object. Demonstrates a typical on-chain entity with
/// typed fields and dynamic extensibility.
public struct Profile has key, store {
    id: UID,
    owner: address,
    name: String,
    bio: String,
    score: u64,
}

/// An immutable configuration object. Once frozen, it can never be
/// modified — useful for protocol parameters.
public struct Config has key, store {
    id: UID,
    max_score: u64,
    fee_bps: u64,
    admin: address,
}

/// A registry as a shared object. Anyone can read; writes are gated
/// by ownership checks in the function logic.
public struct Registry has key {
    id: UID,
    admin: address,
    entry_count: u64,
}

// === Profile — Address-Owned Object ===

/// Creates a new Profile owned by the transaction sender.
/// The object is transferred to the sender's address (address-owned).
/// Only the owner can use this object in future transactions.
public fun create_profile(
    name: String,
    bio: String,
    ctx: &mut TxContext,
) {
    let sender = tx_context::sender(ctx);
    let profile = Profile {
        id: object::new(ctx),
        owner: sender,
        name,
        bio,
        score: 0,
    };
    transfer::transfer(profile, sender);
}

/// Updates the score on an owned Profile.
/// Only the owner can pass an owned object to a transaction.
public fun update_score(profile: &mut Profile, new_score: u64) {
    profile.score = new_score;
}

/// Transfers an owned Profile to a new address.
public fun transfer_profile(profile: Profile, recipient: address) {
    transfer::transfer(profile, recipient);
}

// === Accessors ===

public fun profile_name(profile: &Profile): &String { &profile.name }
public fun profile_bio(profile: &Profile): &String { &profile.bio }
public fun profile_score(profile: &Profile): u64 { profile.score }
public fun profile_owner(profile: &Profile): address { profile.owner }

// === Config — Immutable Object ===

/// Creates a Config and immediately freezes it. After freezing, the
/// object is readable by anyone but can never be modified or deleted.
public fun create_immutable_config(
    max_score: u64,
    fee_bps: u64,
    ctx: &mut TxContext,
) {
    let config = Config {
        id: object::new(ctx),
        max_score,
        fee_bps,
        admin: tx_context::sender(ctx),
    };
    transfer::freeze_object(config);
}

public fun config_max_score(config: &Config): u64 { config.max_score }
public fun config_fee_bps(config: &Config): u64 { config.fee_bps }

// === Registry — Shared Object ===

/// Creates a shared Registry. Shared objects require consensus for
/// every transaction — use them only when multiple parties need
/// concurrent write access (similar to a public mapping in Solidity).
public fun create_registry(ctx: &mut TxContext) {
    let registry = Registry {
        id: object::new(ctx),
        admin: tx_context::sender(ctx),
        entry_count: 0,
    };
    transfer::share_object(registry);
}

/// Adds a dynamic field entry to the registry.
/// Dynamic fields work like a `mapping(K => V)` attached to an object.
public fun add_entry(
    registry: &mut Registry,
    key: String,
    value: String,
    ctx: &TxContext,
) {
    assert!(tx_context::sender(ctx) == registry.admin, E_NOT_OWNER);
    df::add(&mut registry.id, key, value);
    registry.entry_count = registry.entry_count + 1;
}

/// Reads a dynamic field entry from the registry.
public fun get_entry(registry: &Registry, key: String): &String {
    df::borrow(&registry.id, key)
}

/// Updates an existing dynamic field entry.
public fun update_entry(
    registry: &mut Registry,
    key: String,
    new_value: String,
    ctx: &TxContext,
) {
    assert!(tx_context::sender(ctx) == registry.admin, E_NOT_OWNER);
    let entry = df::borrow_mut<String, String>(&mut registry.id, key);
    *entry = new_value;
}

/// Removes a dynamic field entry from the registry.
public fun remove_entry(
    registry: &mut Registry,
    key: String,
    ctx: &TxContext,
): String {
    assert!(tx_context::sender(ctx) == registry.admin, E_NOT_OWNER);
    registry.entry_count = registry.entry_count - 1;
    df::remove(&mut registry.id, key)
}

public fun registry_entry_count(registry: &Registry): u64 {
    registry.entry_count
}

// === Test Helpers ===

#[test_only]
public fun destroy_profile_for_testing(profile: Profile) {
    let Profile { id, owner: _, name: _, bio: _, score: _ } = profile;
    object::delete(id);
}

#[test_only]
public fun destroy_registry_for_testing(registry: Registry) {
    let Registry { id, admin: _, entry_count: _ } = registry;
    object::delete(id);
}
