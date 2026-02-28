/// Module 05 — Capability Pattern, Events, and Module Init
///
/// Demonstrates production access-control patterns using capability objects,
/// event emission, and the one-time-witness (OTW) concept.
module patterns::capability;

use sui::event;
use std::string::String;

// === Error Codes ===

const E_PAUSED: u64 = 0;
const E_ALREADY_PAUSED: u64 = 2;
const E_NOT_PAUSED: u64 = 3;

// === One-Time Witness ===

/// OTW — struct name matches module name in UPPERCASE.
/// Passed to `init` exactly once at package publication.
public struct CAPABILITY has drop {}

// === Capability Objects ===

/// Admin capability. Possession of this object proves admin privileges.
/// There is exactly one AdminCap — created in `init` and transferred
/// to the publisher.
public struct AdminCap has key, store {
    id: UID,
}

/// Operator capability. AdminCap holders can mint multiple OperatorCaps
/// for delegated permissions. Similar to AccessControl roles in OpenZeppelin.
public struct OperatorCap has key, store {
    id: UID,
    permissions: u64, // bitmask of permissions
}

// === Shared State ===

/// The shared registry that capabilities control access to.
public struct Registry has key {
    id: UID,
    admin: ID,
    is_paused: bool,
    entry_count: u64,
}

// === Events ===

public struct RegistryCreated has copy, drop {
    registry_id: ID,
    admin: address,
}

public struct EntryAdded has copy, drop {
    registry_id: ID,
    key: String,
    operator: address,
}

public struct RegistryPaused has copy, drop {
    registry_id: ID,
}

public struct RegistryUnpaused has copy, drop {
    registry_id: ID,
}

public struct OperatorGranted has copy, drop {
    operator_cap_id: ID,
    grantee: address,
    permissions: u64,
}

// === Module Initializer ===

/// Runs once at package publication. Creates the AdminCap (transferred
/// to the publisher) and the shared Registry.
fun init(_witness: CAPABILITY, ctx: &mut TxContext) {
    let admin_cap = AdminCap { id: object::new(ctx) };
    let admin_cap_id = object::id(&admin_cap);

    let registry = Registry {
        id: object::new(ctx),
        admin: admin_cap_id,
        is_paused: false,
        entry_count: 0,
    };

    event::emit(RegistryCreated {
        registry_id: object::id(&registry),
        admin: tx_context::sender(ctx),
    });

    transfer::share_object(registry);
    transfer::transfer(admin_cap, tx_context::sender(ctx));
}

// === Admin Functions ===

/// Grants an OperatorCap to a recipient. Only the AdminCap holder
/// can call this function.
public fun grant_operator(
    _admin: &AdminCap,
    permissions: u64,
    recipient: address,
    ctx: &mut TxContext,
) {
    let cap = OperatorCap {
        id: object::new(ctx),
        permissions,
    };

    event::emit(OperatorGranted {
        operator_cap_id: object::id(&cap),
        grantee: recipient,
        permissions,
    });

    transfer::transfer(cap, recipient);
}

/// Pauses the registry. No entries can be added while paused.
public fun pause(_admin: &AdminCap, registry: &mut Registry) {
    assert!(!registry.is_paused, E_ALREADY_PAUSED);
    registry.is_paused = true;
    event::emit(RegistryPaused { registry_id: object::id(registry) });
}

/// Unpauses the registry.
public fun unpause(_admin: &AdminCap, registry: &mut Registry) {
    assert!(registry.is_paused, E_NOT_PAUSED);
    registry.is_paused = false;
    event::emit(RegistryUnpaused { registry_id: object::id(registry) });
}

// === Operator Functions ===

/// Adds an entry. Requires an OperatorCap (or AdminCap via a wrapper).
/// Reverts if the registry is paused.
public fun add_entry(
    _operator: &OperatorCap,
    registry: &mut Registry,
    key: String,
    ctx: &TxContext,
) {
    assert!(!registry.is_paused, E_PAUSED);
    registry.entry_count = registry.entry_count + 1;

    event::emit(EntryAdded {
        registry_id: object::id(registry),
        key,
        operator: tx_context::sender(ctx),
    });
}

// === Accessors ===

public fun is_paused(registry: &Registry): bool {
    registry.is_paused
}

public fun entry_count(registry: &Registry): u64 {
    registry.entry_count
}

public fun operator_permissions(cap: &OperatorCap): u64 {
    cap.permissions
}

// === Destroy Functions ===

/// Destroys an OperatorCap, permanently revoking the operator's permissions.
public fun revoke_operator(_admin: &AdminCap, cap: OperatorCap) {
    let OperatorCap { id, permissions: _ } = cap;
    object::delete(id);
}

// === Test Helpers ===

#[test_only]
public fun init_for_testing(ctx: &mut TxContext) {
    init(CAPABILITY {}, ctx);
}

#[test_only]
public fun destroy_operator_for_testing(cap: OperatorCap) {
    let OperatorCap { id, permissions: _ } = cap;
    object::delete(id);
}
