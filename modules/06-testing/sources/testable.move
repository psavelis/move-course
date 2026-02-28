/// Module 06 — Testable Contract
///
/// A token vault designed for testability. Demonstrates patterns for
/// writing testable Move code: test_only helpers, clean separation
/// of concerns, and accessor functions for assertions.
module testing::vault;

use sui::balance::{Self, Balance};
use sui::coin::{Self, Coin};
use sui::sui::SUI;
use sui::event;

// === Error Codes ===

const E_INSUFFICIENT_BALANCE: u64 = 0;
const E_ZERO_AMOUNT: u64 = 1;
const E_NOT_OWNER: u64 = 2;
const E_VAULT_EMPTY: u64 = 3;

// === Structs ===

public struct Vault has key {
    id: UID,
    owner: address,
    balance: Balance<SUI>,
    total_deposited: u64,
    total_withdrawn: u64,
    deposit_count: u64,
}

// === Events ===

public struct Deposited has copy, drop {
    vault_id: address,
    amount: u64,
    depositor: address,
}

public struct Withdrawn has copy, drop {
    vault_id: address,
    amount: u64,
    recipient: address,
}

// === Public API ===

/// Creates a new vault owned by the sender.
public fun create(ctx: &mut TxContext) {
    let vault = Vault {
        id: object::new(ctx),
        owner: tx_context::sender(ctx),
        balance: balance::zero(),
        total_deposited: 0,
        total_withdrawn: 0,
        deposit_count: 0,
    };
    transfer::share_object(vault);
}

/// Deposits SUI into the vault.
public fun deposit(
    vault: &mut Vault,
    coin: Coin<SUI>,
    ctx: &TxContext,
) {
    let amount = coin::value(&coin);
    assert!(amount > 0, E_ZERO_AMOUNT);

    vault.total_deposited = vault.total_deposited + amount;
    vault.deposit_count = vault.deposit_count + 1;
    balance::join(&mut vault.balance, coin::into_balance(coin));

    event::emit(Deposited {
        vault_id: object::uid_to_address(&vault.id),
        amount,
        depositor: tx_context::sender(ctx),
    });
}

/// Withdraws SUI from the vault. Only the owner can withdraw.
public fun withdraw(
    vault: &mut Vault,
    amount: u64,
    ctx: &mut TxContext,
): Coin<SUI> {
    assert!(tx_context::sender(ctx) == vault.owner, E_NOT_OWNER);
    assert!(amount > 0, E_ZERO_AMOUNT);
    assert!(balance::value(&vault.balance) >= amount, E_INSUFFICIENT_BALANCE);

    vault.total_withdrawn = vault.total_withdrawn + amount;
    let withdrawn_balance = balance::split(&mut vault.balance, amount);

    event::emit(Withdrawn {
        vault_id: object::uid_to_address(&vault.id),
        amount,
        recipient: tx_context::sender(ctx),
    });

    coin::from_balance(withdrawn_balance, ctx)
}

/// Withdraws the entire balance.
public fun withdraw_all(
    vault: &mut Vault,
    ctx: &mut TxContext,
): Coin<SUI> {
    let amount = balance::value(&vault.balance);
    assert!(amount > 0, E_VAULT_EMPTY);
    withdraw(vault, amount, ctx)
}

// === Accessors (essential for testability) ===

public fun vault_balance(vault: &Vault): u64 {
    balance::value(&vault.balance)
}

public fun vault_owner(vault: &Vault): address {
    vault.owner
}

public fun total_deposited(vault: &Vault): u64 {
    vault.total_deposited
}

public fun total_withdrawn(vault: &Vault): u64 {
    vault.total_withdrawn
}

public fun deposit_count(vault: &Vault): u64 {
    vault.deposit_count
}

// === Test Helpers ===
// These are stripped from production builds but provide convenient
// ways to set up test state without going through the full flow.

#[test_only]
public fun create_for_testing(ctx: &mut TxContext): Vault {
    Vault {
        id: object::new(ctx),
        owner: tx_context::sender(ctx),
        balance: balance::zero(),
        total_deposited: 0,
        total_withdrawn: 0,
        deposit_count: 0,
    }
}

#[test_only]
public fun destroy_for_testing(vault: Vault) {
    let Vault {
        id,
        owner: _,
        balance,
        total_deposited: _,
        total_withdrawn: _,
        deposit_count: _,
    } = vault;
    balance::destroy_for_testing(balance);
    object::delete(id);
}
