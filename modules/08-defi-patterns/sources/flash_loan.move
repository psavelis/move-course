/// Module 08 — Flash Loans (Hot Potato Pattern)
///
/// Demonstrates the hot potato pattern for flash loans. The FlashReceipt
/// struct has NO abilities — it must be consumed within the same transaction.
module defi::flash_loan;

use sui::balance::{Self, Balance};
use sui::coin::{Self, Coin};
use sui::event;

// === Error Codes ===

const E_WRONG_POOL: u64 = 0;
const E_INSUFFICIENT_REPAYMENT: u64 = 1;
const E_POOL_EMPTY: u64 = 2;

// === Structs ===

/// Lending pool for a specific coin type.
public struct Pool<phantom T> has key {
    id: UID,
    balance: Balance<T>,
    fee_bps: u64,        // fee in basis points (e.g., 30 = 0.3%)
    total_fees: u64,     // accumulated fees
}

/// Flash loan receipt — the HOT POTATO.
///
/// This struct has NO abilities:
/// - No `copy`  → cannot be duplicated
/// - No `drop`  → cannot be silently discarded
/// - No `store` → cannot be persisted
/// - No `key`   → cannot exist as a standalone object
///
/// The ONLY way to get rid of it is to unpack it in `repay()`.
/// If the borrower does not call `repay()`, the transaction aborts
/// because the VM cannot drop the receipt.
public struct FlashReceipt<phantom T> {
    pool_id: ID,
    borrow_amount: u64,
    fee_amount: u64,
}

// === Events ===

public struct FlashBorrowed has copy, drop {
    pool_id: address,
    amount: u64,
    fee: u64,
}

public struct FlashRepaid has copy, drop {
    pool_id: address,
    amount: u64,
    fee: u64,
}

// === Pool Management ===

/// Creates a new flash loan pool. Deposits initial liquidity.
public fun create_pool<T>(
    coin: Coin<T>,
    fee_bps: u64,
    ctx: &mut TxContext,
) {
    let pool = Pool<T> {
        id: object::new(ctx),
        balance: coin::into_balance(coin),
        fee_bps,
        total_fees: 0,
    };
    transfer::share_object(pool);
}

/// Deposits additional liquidity into the pool.
public fun deposit<T>(pool: &mut Pool<T>, coin: Coin<T>) {
    balance::join(&mut pool.balance, coin::into_balance(coin));
}

// === Flash Loan Core ===

/// Borrows from the pool. Returns the borrowed coins AND a FlashReceipt.
///
/// The receipt is the hot potato — the caller MUST pass it to `repay()`
/// before the transaction ends. There is no other way to consume it.
///
/// In Solidity, flash loan safety depends on:
///   require(token.balanceOf(address(this)) >= balanceBefore + fee)
/// This is a runtime check that can be bypassed by reentrancy bugs.
///
/// In Move, the FlashReceipt cannot be dropped — the safety is
/// structural, not a runtime balance comparison.
public fun borrow<T>(
    pool: &mut Pool<T>,
    amount: u64,
    ctx: &mut TxContext,
): (Coin<T>, FlashReceipt<T>) {
    assert!(balance::value(&pool.balance) >= amount, E_POOL_EMPTY);

    let fee = (amount * pool.fee_bps + 9999) / 10000; // round up

    event::emit(FlashBorrowed {
        pool_id: object::uid_to_address(&pool.id),
        amount,
        fee,
    });

    let coin = coin::from_balance(balance::split(&mut pool.balance, amount), ctx);
    let receipt = FlashReceipt<T> {
        pool_id: object::id(pool),
        borrow_amount: amount,
        fee_amount: fee,
    };

    (coin, receipt)
}

/// Repays the flash loan. Consumes (unpacks) the FlashReceipt.
///
/// The payment must cover the borrowed amount plus the fee.
/// Any excess is returned to the pool as additional liquidity.
public fun repay<T>(
    pool: &mut Pool<T>,
    payment: Coin<T>,
    receipt: FlashReceipt<T>,
) {
    let FlashReceipt { pool_id, borrow_amount, fee_amount } = receipt;

    assert!(pool_id == object::id(pool), E_WRONG_POOL);
    assert!(
        coin::value(&payment) >= borrow_amount + fee_amount,
        E_INSUFFICIENT_REPAYMENT,
    );

    pool.total_fees = pool.total_fees + fee_amount;

    event::emit(FlashRepaid {
        pool_id: object::uid_to_address(&pool.id),
        amount: borrow_amount,
        fee: fee_amount,
    });

    balance::join(&mut pool.balance, coin::into_balance(payment));
}

// === Accessors ===

public fun pool_balance<T>(pool: &Pool<T>): u64 {
    balance::value(&pool.balance)
}

public fun pool_fee_bps<T>(pool: &Pool<T>): u64 {
    pool.fee_bps
}

public fun pool_total_fees<T>(pool: &Pool<T>): u64 {
    pool.total_fees
}

public fun receipt_borrow_amount<T>(receipt: &FlashReceipt<T>): u64 {
    receipt.borrow_amount
}

public fun receipt_fee_amount<T>(receipt: &FlashReceipt<T>): u64 {
    receipt.fee_amount
}
