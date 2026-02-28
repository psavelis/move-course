/// Module 07 — UTXO Patterns in Move
///
/// ## Why Move's Object Model IS a UTXO Model
///
/// Bitcoin's UTXO (Unspent Transaction Output) model represents value as
/// discrete, indivisible "coins" that are created and consumed whole.
/// Move (especially Sui Move) adopted this exact philosophy at the
/// language level — `Coin<T>` objects **are** UTXOs:
///
/// ```text
/// ┌─────────────────────────────────────────────────────────────────────┐
/// │  Concept          │ Bitcoin UTXO         │ Sui Move Coin<T>        │
/// ├───────────────────┼──────────────────────┼─────────────────────────┤
/// │ Identity          │ txid:vout            │ ObjectID (UID)          │
/// │ Value             │ satoshis             │ Balance<T>              │
/// │ Ownership         │ scriptPubKey         │ owner field (address)   │
/// │ Spend             │ Consume + new UTXOs  │ By-value move + split   │
/// │ Double-spend      │ Consensus prevents   │ Compiler prevents       │
/// │ No-copy           │ Protocol rule        │ No `copy` ability       │
/// │ No-discard        │ Must spend fully     │ No `drop` ability       │
/// │ Change output     │ New UTXO to self     │ coin::split remainder   │
/// │ Consolidation     │ Multiple inputs      │ coin::join              │
/// │ Batch pay         │ Multiple outputs     │ Multiple transfers      │
/// └─────────────────────────────────────────────────────────────────────┘
/// ```
///
/// ### Why this is the DEFAULT model (not an afterthought)
///
/// Solidity uses an **account-balance model**: all ERC-20 balances live in
/// a single `mapping(address => uint256)`. This is simple but has issues:
/// - Approval/allowance mechanism needed for third-party transfers
/// - Reentrancy vulnerabilities from callback-based transfers
/// - No native parallelism (all transfers touch the same mapping)
///
/// Move chose the UTXO-inspired object model because:
/// 1. **Type safety** — `Coin<SUI>` ≠ `Coin<USDC>` at compile time
/// 2. **Linear types** — no copy, no drop → double-spend is impossible
/// 3. **No reentrancy** — coins are passed by value, no callbacks
/// 4. **Parallel execution** — independent coin objects can be processed
///    in parallel by validators (Sui's key scaling advantage)
/// 5. **Composability** — coins are first-class objects that can be
///    stored in other objects, used as keys, or wrapped in containers
///
/// ### The Mental Model
///
/// Think of your wallet as holding physical bills (UTXOs), not a ledger
/// balance (account model). When you pay 30 for an item with a 50 bill:
///
/// ```text
/// Bitcoin:  [50 UTXO] → tx → [30 UTXO to merchant] + [20 UTXO change]
/// Move:     [50 Coin] → split → [30 Coin to merchant] + [20 Coin kept]
/// Solidity: balances[you] -= 30; balances[merchant] += 30;  (no objects)
/// ```
///
/// This module demonstrates all the core UTXO operations mapped to Move.
#[allow(lint(self_transfer))]
module tokens::utxo_patterns;

use sui::coin::{Self, Coin};
use sui::sui::SUI;
use sui::event;

// === Error Codes ===

const E_ZERO_AMOUNT: u64 = 0;
const E_INSUFFICIENT: u64 = 1;
const E_EMPTY_RECIPIENTS: u64 = 2;
const E_MISMATCH: u64 = 3;

// === Events ===

/// Emitted on every UTXO-style operation for traceability.
public struct UTXOSpent has copy, drop {
    input_value: u64,
    outputs: u64,
}

public struct UTXOConsolidated has copy, drop {
    input_count: u64,
    output_value: u64,
}

public struct UTXOBatchPaid has copy, drop {
    input_value: u64,
    recipient_count: u64,
    change: u64,
}

// =========================================================================
// Pattern 1 — Simple Pay (1 input → 1 output + change)
//
// The most basic UTXO transaction: spend one coin, create two outputs —
// the payment and the change back to the sender.
//
// Bitcoin equivalent:
//   Input:  [50 BTC UTXO]
//   Output: [30 BTC to merchant, 20 BTC change to self]
// =========================================================================

/// Pay `amount` from a single coin to a recipient. Returns change.
///
/// ## UTXO semantics
/// - The input `coin` is mutably borrowed — its balance decreases
/// - A new `Coin<SUI>` is created (the "output UTXO") and transferred
/// - The caller keeps the remainder (the "change UTXO")
///
/// ## Why `&mut Coin<SUI>`?
/// We use a mutable reference so the caller keeps the change.
/// If we took by value, we'd need to explicitly return the change coin.
/// `coin::split` handles the math: subtract `amount` from the original,
/// return a new coin with `amount`.
public fun simple_pay(
    coin: &mut Coin<SUI>,
    amount: u64,
    recipient: address,
    ctx: &mut TxContext,
) {
    assert!(amount > 0, E_ZERO_AMOUNT);
    assert!(coin::value(coin) >= amount, E_INSUFFICIENT);

    let payment = coin::split(coin, amount, ctx);

    event::emit(UTXOSpent {
        input_value: amount + coin::value(coin),
        outputs: 2, // payment + change (implicit)
    });

    transfer::public_transfer(payment, recipient);
    // The original `coin` stays with the caller — that's the "change UTXO"
}

// =========================================================================
// Pattern 2 — Consolidate (N inputs → 1 output)
//
// When you receive many small payments, your wallet accumulates many
// coin objects — exactly like Bitcoin UTXOs. Consolidation merges them
// into one coin for cleaner wallet state and lower gas.
//
// Bitcoin equivalent:
//   Input:  [5 BTC] + [3 BTC] + [2 BTC]   (3 UTXOs)
//   Output: [10 BTC]                        (1 UTXO)
// =========================================================================

/// Merge a vector of coins into a single primary coin.
///
/// ## UTXO semantics
/// - Each coin in `others` is consumed (by value → destroyed)
/// - The primary `coin` absorbs all balances
/// - After this call, only `coin` exists — others are gone
///
/// ## Why `vector<Coin<SUI>>` by value?
/// Each coin in the vector is moved out and destroyed by `coin::join`.
/// The compiler ensures none of the consumed coins can be reused.
/// This is the Move equivalent of spending multiple UTXOs in one tx.
public fun consolidate(
    coin: &mut Coin<SUI>,
    others: vector<Coin<SUI>>,
) {
    let input_count = vector::length(&others) + 1; // +1 for primary
    let mut i = 0;
    let len = vector::length(&others);
    let mut others_mut = others;
    while (i < len) {
        let c = vector::pop_back(&mut others_mut);
        coin::join(coin, c);
        i = i + 1;
    };
    vector::destroy_empty(others_mut);

    event::emit(UTXOConsolidated {
        input_count,
        output_value: coin::value(coin),
    });
}

// =========================================================================
// Pattern 3 — Batch Pay (1 input → N outputs + change)
//
// Pay multiple recipients from a single coin. Creates one "output UTXO"
// per recipient, plus a change output back to the sender.
//
// Bitcoin equivalent:
//   Input:  [100 BTC UTXO]
//   Output: [30 to Alice, 25 to Bob, 10 to Carol, 35 change to self]
// =========================================================================

/// Pay multiple recipients from a single coin.
///
/// ## UTXO semantics
/// - One input coin (mutably borrowed)
/// - N output coins (one per recipient, each transferred)
/// - Implicit change: whatever remains in `coin` after splits
///
/// This is more gas-efficient than N separate `simple_pay` calls
/// because it's a single transaction with one shared input.
public fun batch_pay(
    coin: &mut Coin<SUI>,
    amounts: vector<u64>,
    recipients: vector<address>,
    ctx: &mut TxContext,
) {
    let recipient_count = vector::length(&recipients);
    assert!(recipient_count > 0, E_EMPTY_RECIPIENTS);
    assert!(recipient_count == vector::length(&amounts), E_MISMATCH);

    // Verify total doesn't exceed balance
    let mut total = 0u64;
    let mut j = 0;
    while (j < recipient_count) {
        total = total + *vector::borrow(&amounts, j);
        j = j + 1;
    };
    assert!(coin::value(coin) >= total, E_INSUFFICIENT);

    // Create output UTXOs
    let mut i = 0;
    while (i < recipient_count) {
        let amt = *vector::borrow(&amounts, i);
        let recip = *vector::borrow(&recipients, i);
        if (amt > 0) {
            let payment = coin::split(coin, amt, ctx);
            transfer::public_transfer(payment, recip);
        };
        i = i + 1;
    };

    event::emit(UTXOBatchPaid {
        input_value: coin::value(coin) + total,
        recipient_count,
        change: coin::value(coin),
    });
}

// =========================================================================
// Pattern 4 — Pay Exact (1 input consumed entirely, no change)
//
// When the coin's value matches the payment exactly, the entire coin
// is consumed — no change output needed. This is the cleanest UTXO
// pattern: one input in, one output out.
//
// Bitcoin equivalent:
//   Input:  [50 BTC UTXO]
//   Output: [50 BTC to merchant]  (no change)
// =========================================================================

/// Transfer an entire coin to a recipient. The coin is consumed.
///
/// ## UTXO semantics
/// - The coin is passed by value → consumed (destroyed from sender's perspective)
/// - A single output UTXO is created (at the recipient's address)
/// - No change output — the full value moves
///
/// ## Why `Coin<SUI>` by value (not `&mut`)?
/// The sender gives up the entire coin. There's nothing left to borrow.
/// The coin object's on-chain owner field changes to `recipient`.
/// This is identical to spending a Bitcoin UTXO without generating change.
public fun pay_exact(
    coin: Coin<SUI>,
    recipient: address,
) {
    let value = coin::value(&coin);
    assert!(value > 0, E_ZERO_AMOUNT);

    event::emit(UTXOSpent {
        input_value: value,
        outputs: 1,
    });

    transfer::public_transfer(coin, recipient);
}

// =========================================================================
// Pattern 5 — Coin Selection (choose which UTXOs to spend)
//
// In Bitcoin, wallet software implements "coin selection" algorithms to
// choose which UTXOs to spend (largest-first, smallest-first, etc.).
// In Move, you do the same by choosing which Coin<T> objects to pass.
//
// This function selects coins from a set to meet a target amount,
// consolidates them, splits the exact payment, and returns change.
// =========================================================================

/// Select coins from a pool to reach at least `target_amount`.
/// Returns (payment coin, change coin or zero-value coin).
///
/// ## UTXO semantics
/// - Multiple input UTXOs are consumed (joined into one)
/// - Two output UTXOs: exact payment + change
///
/// This demonstrates the full UTXO lifecycle:
/// 1. Select inputs (coin selection)
/// 2. Consolidate into working coin
/// 3. Split exact payment
/// 4. Return change
public fun coin_select_and_pay(
    coins: vector<Coin<SUI>>,
    target_amount: u64,
    recipient: address,
    ctx: &mut TxContext,
): Coin<SUI> {
    assert!(target_amount > 0, E_ZERO_AMOUNT);
    let len = vector::length(&coins);
    assert!(len > 0, E_EMPTY_RECIPIENTS);

    // Step 1: Consolidate all selected coins into one
    let mut coins_mut = coins;
    let mut primary = vector::pop_back(&mut coins_mut);
    while (vector::length(&coins_mut) > 0) {
        let c = vector::pop_back(&mut coins_mut);
        coin::join(&mut primary, c);
    };
    vector::destroy_empty(coins_mut);

    assert!(coin::value(&primary) >= target_amount, E_INSUFFICIENT);

    // Step 2: Split exact payment
    let payment = coin::split(&mut primary, target_amount, ctx);

    event::emit(UTXOSpent {
        input_value: coin::value(&primary) + target_amount,
        outputs: 2,
    });

    // Step 3: Transfer payment, return change
    transfer::public_transfer(payment, recipient);
    primary // change UTXO returned to caller
}

// === Test Helpers ===

#[test_only]
public fun e_zero_amount(): u64 { E_ZERO_AMOUNT }
#[test_only]
public fun e_insufficient(): u64 { E_INSUFFICIENT }
#[test_only]
public fun e_empty_recipients(): u64 { E_EMPTY_RECIPIENTS }
#[test_only]
public fun e_mismatch(): u64 { E_MISMATCH }
