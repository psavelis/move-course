/// Module 08 — Stablecoin
///
/// A managed stablecoin with TreasuryCap-based mint/burn, pause
/// mechanism, and address deny list. Production-grade pattern
/// used by USDC, USDT equivalents on Move chains.
#[allow(deprecated_usage)]
module defi::stablecoin;

use sui::coin::{Self, Coin, TreasuryCap};
use sui::event;
use sui::table::{Self, Table};

// === Error Codes ===

const E_PAUSED: u64 = 0;
const E_DENIED: u64 = 2;
const E_ALREADY_DENIED: u64 = 3;
const E_NOT_DENIED: u64 = 4;
const E_ZERO_AMOUNT: u64 = 5;

// === OTW ===

public struct STABLECOIN has drop {}

// === Structs ===

/// Admin capability for stablecoin management.
public struct AdminCap has key, store {
    id: UID,
}

/// Shared state for pause and deny list.
/// In Solidity, these would be contract-level state variables.
/// In Move, they live in a shared object.
public struct StablecoinState has key {
    id: UID,
    is_paused: bool,
    deny_list: Table<address, bool>,
}

// === Events ===

public struct Minted has copy, drop {
    amount: u64,
    recipient: address,
}

public struct Burned has copy, drop {
    amount: u64,
}

public struct Paused has copy, drop {}
public struct Unpaused has copy, drop {}

public struct AddressDenied has copy, drop {
    addr: address,
}

public struct AddressAllowed has copy, drop {
    addr: address,
}

// === Init ===

fun init(witness: STABLECOIN, ctx: &mut TxContext) {
    let (treasury_cap, metadata) = coin::create_currency(
        witness,
        6,                  // 6 decimals (USDC-style)
        b"USDM",
        b"USD Move",
        b"Move course stablecoin",
        option::none(),
        ctx,
    );

    let admin_cap = AdminCap { id: object::new(ctx) };

    let state = StablecoinState {
        id: object::new(ctx),
        is_paused: false,
        deny_list: table::new(ctx),
    };

    transfer::public_freeze_object(metadata);
    transfer::share_object(state);
    transfer::public_transfer(treasury_cap, tx_context::sender(ctx));
    transfer::transfer(admin_cap, tx_context::sender(ctx));
}

// === Mint / Burn ===

/// Mints stablecoins to a recipient. Requires TreasuryCap and AdminCap.
/// Checks pause state and deny list.
public fun mint(
    _admin: &AdminCap,
    treasury: &mut TreasuryCap<STABLECOIN>,
    state: &StablecoinState,
    amount: u64,
    recipient: address,
    ctx: &mut TxContext,
) {
    assert!(!state.is_paused, E_PAUSED);
    assert!(!is_denied(state, recipient), E_DENIED);
    assert!(amount > 0, E_ZERO_AMOUNT);

    let coin = coin::mint(treasury, amount, ctx);
    transfer::public_transfer(coin, recipient);

    event::emit(Minted { amount, recipient });
}

/// Burns stablecoins. Requires TreasuryCap.
public fun burn(
    _admin: &AdminCap,
    treasury: &mut TreasuryCap<STABLECOIN>,
    state: &StablecoinState,
    coin: Coin<STABLECOIN>,
) {
    assert!(!state.is_paused, E_PAUSED);
    let amount = coin::value(&coin);
    coin::burn(treasury, coin);
    event::emit(Burned { amount });
}

// === Pause ===

public fun pause(_admin: &AdminCap, state: &mut StablecoinState) {
    state.is_paused = true;
    event::emit(Paused {});
}

public fun unpause(_admin: &AdminCap, state: &mut StablecoinState) {
    state.is_paused = false;
    event::emit(Unpaused {});
}

// === Deny List ===

public fun deny_address(_admin: &AdminCap, state: &mut StablecoinState, addr: address) {
    assert!(!table::contains(&state.deny_list, addr), E_ALREADY_DENIED);
    table::add(&mut state.deny_list, addr, true);
    event::emit(AddressDenied { addr });
}

public fun allow_address(_admin: &AdminCap, state: &mut StablecoinState, addr: address) {
    assert!(table::contains(&state.deny_list, addr), E_NOT_DENIED);
    table::remove(&mut state.deny_list, addr);
    event::emit(AddressAllowed { addr });
}

// === Accessors ===

public fun is_paused(state: &StablecoinState): bool {
    state.is_paused
}

public fun is_denied(state: &StablecoinState, addr: address): bool {
    table::contains(&state.deny_list, addr)
}

// === Test Helpers ===

#[test_only]
public fun init_for_testing(ctx: &mut TxContext) {
    init(STABLECOIN {}, ctx);
}
