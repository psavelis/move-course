/// Module 09 — Secure Access Control
///
/// Demonstrates production-grade access control with multi-level
/// capabilities, role separation, and proper guard patterns.
module security::access_control;

use sui::event;
use sui::vec_set::{Self, VecSet};

// === Error Codes ===

const E_NOT_AUTHORIZED: u64 = 1;
const E_PAUSED: u64 = 2;
const E_ALREADY_PAUSED: u64 = 3;
const E_NOT_PAUSED: u64 = 4;

// === Role Constants (bitmask) ===

const ROLE_MINTER: u64 = 1;
const ROLE_PAUSER: u64 = 2;

// === Structs ===

/// Root admin capability. Created once at init. Can grant/revoke roles.
public struct AdminCap has key, store {
    id: UID,
}

/// Role-based capability with specific permissions.
/// Each RoleCap has a bitmask of permitted operations.
public struct RoleCap has key, store {
    id: UID,
    roles: u64,
    granted_by: ID,
}

/// Shared state with pause control and role registry.
public struct ProtocolState has key {
    id: UID,
    is_paused: bool,
    admin_id: ID,
    operators: VecSet<address>,
    total_operations: u64,
}

// === Events ===

public struct RoleGranted has copy, drop {
    grantee: address,
    roles: u64,
}

public struct RoleRevoked has copy, drop {
    role_cap_id: ID,
}

public struct OperationExecuted has copy, drop {
    operator: address,
    operation_count: u64,
}

// === Init ===

/// Module initializer — creates the root AdminCap and shared state.
fun init(ctx: &mut TxContext) {
    let admin_cap = AdminCap { id: object::new(ctx) };
    let admin_id = object::id(&admin_cap);

    let state = ProtocolState {
        id: object::new(ctx),
        is_paused: false,
        admin_id,
        operators: vec_set::empty(),
        total_operations: 0,
    };

    transfer::share_object(state);
    transfer::transfer(admin_cap, tx_context::sender(ctx));
}

// === Admin Functions ===

/// Grants a RoleCap with specific roles to a recipient.
/// Only the AdminCap holder can grant roles.
public fun grant_role(
    admin: &AdminCap,
    roles: u64,
    recipient: address,
    ctx: &mut TxContext,
) {
    let cap = RoleCap {
        id: object::new(ctx),
        roles,
        granted_by: object::id(admin),
    };

    event::emit(RoleGranted { grantee: recipient, roles });
    transfer::transfer(cap, recipient);
}

/// Revokes a RoleCap by destroying it. The admin must receive the
/// cap (e.g., via a transfer from the role holder).
public fun revoke_role(_admin: &AdminCap, cap: RoleCap) {
    let cap_id = object::id(&cap);
    let RoleCap { id, roles: _, granted_by: _ } = cap;
    object::delete(id);
    event::emit(RoleRevoked { role_cap_id: cap_id });
}

// === Guarded Operations ===

/// A function guarded by the MINTER role.
/// Demonstrates the pattern: check role bitmask before execution.
public fun minter_action(
    role: &RoleCap,
    state: &mut ProtocolState,
    ctx: &TxContext,
) {
    assert!(!state.is_paused, E_PAUSED);
    assert!(role.roles & ROLE_MINTER > 0, E_NOT_AUTHORIZED);

    state.total_operations = state.total_operations + 1;
    event::emit(OperationExecuted {
        operator: tx_context::sender(ctx),
        operation_count: state.total_operations,
    });
}

/// A function guarded by the PAUSER role.
public fun pause(role: &RoleCap, state: &mut ProtocolState) {
    assert!(role.roles & ROLE_PAUSER > 0, E_NOT_AUTHORIZED);
    assert!(!state.is_paused, E_ALREADY_PAUSED);
    state.is_paused = true;
}

public fun unpause(role: &RoleCap, state: &mut ProtocolState) {
    assert!(role.roles & ROLE_PAUSER > 0, E_NOT_AUTHORIZED);
    assert!(state.is_paused, E_NOT_PAUSED);
    state.is_paused = false;
}

// === Accessors ===

public fun is_paused(state: &ProtocolState): bool { state.is_paused }
public fun total_operations(state: &ProtocolState): u64 { state.total_operations }
public fun role_permissions(cap: &RoleCap): u64 { cap.roles }
public fun has_role(cap: &RoleCap, role: u64): bool { cap.roles & role > 0 }

// === Test Helpers ===

#[test_only]
public fun init_for_testing(ctx: &mut TxContext) {
    init(ctx);
}

#[test_only]
public fun role_minter(): u64 { ROLE_MINTER }
#[test_only]
public fun role_pauser(): u64 { ROLE_PAUSER }
