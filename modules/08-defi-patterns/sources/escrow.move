/// Module 08 — Time-Locked Escrow
///
/// A shared escrow that holds coins until a deadline.
/// Sender can cancel before the deadline; recipient can claim after.
module defi::escrow;

use sui::balance::{Self, Balance};
use sui::coin::{Self, Coin};
use sui::clock::{Self, Clock};
use sui::event;

// === Error Codes ===

const E_NOT_RECIPIENT: u64 = 0;
const E_NOT_SENDER: u64 = 1;
const E_NOT_UNLOCKED: u64 = 2;
const E_ALREADY_UNLOCKED: u64 = 3;
const E_ALREADY_COMPLETED: u64 = 4;
const E_ZERO_AMOUNT: u64 = 5;

// === Structs ===

/// A shared escrow holding coins of type T.
/// Both sender and recipient interact with this object.
public struct Escrow<phantom T> has key {
    id: UID,
    sender: address,
    recipient: address,
    balance: Balance<T>,
    unlock_timestamp_ms: u64,
    is_completed: bool,
}

// === Events ===

public struct EscrowCreated has copy, drop {
    escrow_id: address,
    sender: address,
    recipient: address,
    amount: u64,
    unlock_timestamp_ms: u64,
}

public struct EscrowClaimed has copy, drop {
    escrow_id: address,
    amount: u64,
    recipient: address,
}

public struct EscrowCancelled has copy, drop {
    escrow_id: address,
    amount: u64,
    sender: address,
}

// === Public API ===

/// Creates a new escrow. Coins are locked until `unlock_timestamp_ms`.
/// The escrow is shared so both sender and recipient can interact.
public fun create<T>(
    coin: Coin<T>,
    recipient: address,
    unlock_timestamp_ms: u64,
    ctx: &mut TxContext,
) {
    let amount = coin::value(&coin);
    assert!(amount > 0, E_ZERO_AMOUNT);
    let sender = tx_context::sender(ctx);

    let escrow = Escrow<T> {
        id: object::new(ctx),
        sender,
        recipient,
        balance: coin::into_balance(coin),
        unlock_timestamp_ms,
        is_completed: false,
    };

    event::emit(EscrowCreated {
        escrow_id: object::uid_to_address(&escrow.id),
        sender,
        recipient,
        amount,
        unlock_timestamp_ms,
    });

    transfer::share_object(escrow);
}

/// Recipient claims the escrowed funds after the unlock deadline.
public fun claim<T>(
    escrow: &mut Escrow<T>,
    clock: &Clock,
    ctx: &mut TxContext,
): Coin<T> {
    assert!(!escrow.is_completed, E_ALREADY_COMPLETED);
    assert!(tx_context::sender(ctx) == escrow.recipient, E_NOT_RECIPIENT);
    assert!(clock::timestamp_ms(clock) >= escrow.unlock_timestamp_ms, E_NOT_UNLOCKED);

    escrow.is_completed = true;
    let amount = balance::value(&escrow.balance);

    event::emit(EscrowClaimed {
        escrow_id: object::uid_to_address(&escrow.id),
        amount,
        recipient: escrow.recipient,
    });

    coin::from_balance(balance::split(&mut escrow.balance, amount), ctx)
}

/// Sender cancels the escrow and reclaims funds. Only before the deadline.
public fun cancel<T>(
    escrow: &mut Escrow<T>,
    clock: &Clock,
    ctx: &mut TxContext,
): Coin<T> {
    assert!(!escrow.is_completed, E_ALREADY_COMPLETED);
    assert!(tx_context::sender(ctx) == escrow.sender, E_NOT_SENDER);
    assert!(clock::timestamp_ms(clock) < escrow.unlock_timestamp_ms, E_ALREADY_UNLOCKED);

    escrow.is_completed = true;
    let amount = balance::value(&escrow.balance);

    event::emit(EscrowCancelled {
        escrow_id: object::uid_to_address(&escrow.id),
        amount,
        sender: escrow.sender,
    });

    coin::from_balance(balance::split(&mut escrow.balance, amount), ctx)
}

// === Accessors ===

public fun escrow_sender<T>(escrow: &Escrow<T>): address { escrow.sender }
public fun escrow_recipient<T>(escrow: &Escrow<T>): address { escrow.recipient }
public fun escrow_balance<T>(escrow: &Escrow<T>): u64 { balance::value(&escrow.balance) }
public fun escrow_unlock_time<T>(escrow: &Escrow<T>): u64 { escrow.unlock_timestamp_ms }
public fun is_completed<T>(escrow: &Escrow<T>): bool { escrow.is_completed }
