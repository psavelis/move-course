/// Versioned shared object pattern for safe upgrades.
///
/// Every shared object should track a `version` field. Functions assert the
/// version matches the current package constant, preventing stale-version
/// calls after an upgrade. A `migrate` entry function bumps the version
/// under `UpgradeCap` authority.
///
/// Flow:
/// 1. Publish v1 — `init` creates the shared object with `version = 1`.
/// 2. Upgrade package to v2 — bump the `VERSION` constant to 2.
/// 3. Call `migrate` (requires `UpgradeCap`) to update the shared object.
/// 4. Old v1 functions now abort because `version != VERSION`.

module deployment::versioned;

use sui::package::{Self, UpgradeCap};
use sui::event;

// === Constants ===

/// Current package version. Bump this on every upgrade.
const VERSION: u64 = 1;

// === Error Codes ===

const E_WRONG_VERSION: u64 = 0;
const E_ALREADY_MIGRATED: u64 = 2;

// === Types ===

/// A shared counter with version gating.
/// In a production contract, this would be your protocol's main shared state.
public struct AppState has key {
    id: UID,
    version: u64,
    value: u64,
}

// === Events ===

public struct VersionMigrated has copy, drop {
    from_version: u64,
    to_version: u64,
}

public struct ValueUpdated has copy, drop {
    old_value: u64,
    new_value: u64,
}

// === Init ===

/// Creates the shared AppState at version 1.
fun init(ctx: &mut TxContext) {
    transfer::share_object(AppState {
        id: object::new(ctx),
        version: VERSION,
        value: 0,
    });
}

// === Version-Gated Functions ===

/// Increment the counter. Aborts if the shared object version does not
/// match this package's VERSION constant.
public fun increment(state: &mut AppState, amount: u64) {
    assert!(state.version == VERSION, E_WRONG_VERSION);
    let old = state.value;
    state.value = state.value + amount;
    event::emit(ValueUpdated { old_value: old, new_value: state.value });
}

/// Read the current value.
public fun value(state: &AppState): u64 {
    assert!(state.version == VERSION, E_WRONG_VERSION);
    state.value
}

/// Read the current version.
public fun version(state: &AppState): u64 {
    state.version
}

// === Migration ===

/// Migrate the shared object to the current package version.
/// Only the `UpgradeCap` holder can call this.
///
/// Call this once immediately after publishing an upgraded package.
/// If you add new fields, use `dynamic_field::add` here to extend
/// existing objects without breaking their layout.
entry fun migrate(
    state: &mut AppState,
    _cap: &UpgradeCap,
) {
    assert!(state.version < VERSION, E_ALREADY_MIGRATED);
    let old = state.version;
    state.version = VERSION;

    // --- Example: add a new field via dynamic_field ---
    // On v1 → v2 upgrade you might do:
    //   if (old < 2) {
    //       dynamic_field::add(&mut state.id, b"new_field", 0u64);
    //   };
    // This extends state without changing the struct layout.

    event::emit(VersionMigrated {
        from_version: old,
        to_version: VERSION,
    });
}

// === Admin ===

/// Freeze the UpgradeCap, making the package permanently immutable.
/// Once called, no further upgrades are possible.
entry fun make_immutable(cap: UpgradeCap) {
    package::make_immutable(cap);
}

// === Test Helpers ===

#[test_only]
public fun create_for_testing(ctx: &mut TxContext): AppState {
    AppState {
        id: object::new(ctx),
        version: VERSION,
        value: 0,
    }
}

#[test_only]
public fun destroy_for_testing(state: AppState) {
    let AppState { id, version: _, value: _ } = state;
    object::delete(id);
}
