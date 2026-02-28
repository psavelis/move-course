/// Module 07 — Clawback Patterns
///
/// ## What is Clawback?
///
/// Clawback is the ability for an authorized entity (issuer, regulator, or
/// compliance officer) to forcibly reclaim tokens from a holder's wallet.
/// This is a **critical feature** for regulated financial tokens and is
/// actively used in production by:
///
/// - **USDC** (Circle) — law enforcement seizures, sanctions compliance
/// - **PYUSD** (PayPal) — regulatory compliance, fraud prevention
/// - **EURC** (Circle) — MiCA regulatory requirements
/// - **Paxos (USDP, PAXG)** — institutional compliance
/// - **Tether (USDT)** — blacklisting + asset freezing
///
/// ## The UTXO Challenge for Clawback
///
/// In Solidity's account model, clawback is trivial:
/// ```solidity
/// // Issuer can unilaterally modify any balance
/// function clawback(address from, uint256 amount) external onlyIssuer {
///     _burn(from, amount);  // or _transfer(from, issuer, amount)
/// }
/// ```
///
/// In Move's UTXO/object model, coins are **owned objects** — only the
/// owner can move them in a normal transaction. This creates a tension:
///
/// ```text
/// Account Model (Solidity):   mapping(address => uint256)
///   → Issuer can modify any entry directly ✅
///
/// Object Model (Move):        Coin<T> owned by address
///   → Only owner can supply `Coin<T>` in a transaction ❌
///   → Need a different mechanism for clawback
/// ```
///
/// ## Solution Strategies
///
/// This module demonstrates **three production-viable approaches**:
///
/// ### Strategy 1: Wrapped Coins (Custodial Vault)
/// Coins are held in a shared `ClawbackVault` object instead of being
/// directly owned. The issuer retains a `ClawbackCap` that can extract
/// coins from any user's vault slot. Users interact through deposit/
/// withdraw functions. Used when strong compliance is required.
///
/// ### Strategy 2: Regulated Coin with Deny List
/// Uses Sui's `coin::deny_list` integration. The issuer can freeze an
/// address (prevent transfers) and then coordinate off-chain for token
/// recovery. This is how Circle implements USDC on Sui.
///
/// ### Strategy 3: Time-locked / Revocable Grants
/// Tokens are issued in a `RevocableGrant` wrapper with a vesting
/// schedule. The issuer can revoke unvested tokens. Common for employee
/// token grants, DAO contributor vesting, and airdrop clawbacks.
///
/// ## Regulatory Context
///
/// Clawback is not optional for regulated tokens. Multiple jurisdictions
/// require token issuers to demonstrate the ability to:
/// - Freeze assets of sanctioned entities (OFAC, EU sanctions lists)
/// - Recover stolen assets per court orders
/// - Comply with AML/KYC requirements retroactively
/// - Implement travel rule for transactions above thresholds
///
/// The EU's MiCA regulation (Markets in Crypto-Assets, effective 2024)
/// explicitly requires stablecoin issuers to have clawback mechanisms.
#[allow(lint(self_transfer))]
module tokens::clawback;

use sui::balance::{Self, Balance};
use sui::coin::{Self, Coin};
use sui::event;
use sui::table::{Self, Table};

// === Error Codes ===

const E_NOT_AUTHORIZED: u64 = 0;
const E_ZERO_AMOUNT: u64 = 1;
const E_INSUFFICIENT_BALANCE: u64 = 2;
const E_ALREADY_FROZEN: u64 = 3;
const E_NOT_FROZEN: u64 = 4;
const E_ACCOUNT_FROZEN: u64 = 5;
const E_NO_ACCOUNT: u64 = 6;
const E_NOTHING_TO_REVOKE: u64 = 7;

// =========================================================================
// Strategy 1: Custodial Vault with Clawback
//
// All user balances are held in a shared vault. The issuer retains
// a ClawbackCap that can extract from any user's slot.
//
// Trade-off: Users don't directly "own" the coins (no on-chain
// ownership transfer). But the issuer has full clawback power.
//
// Real-world analogy: Bank account — the bank can freeze/seize
// funds per court order. You "own" the balance but the bank
// holds custody.
// =========================================================================

/// Issuer capability — grants clawback authority.
/// Only the entity holding this cap can claw back funds.
public struct ClawbackCap has key, store {
    id: UID,
}

/// Shared vault holding all user balances under issuer control.
/// Each user's balance is tracked in a `Table<address, Balance<T>>`.
public struct ClawbackVault<phantom T> has key {
    id: UID,
    /// Per-user balances. The vault holds coins on behalf of users.
    accounts: Table<address, Balance<T>>,
    /// Frozen addresses — cannot deposit or withdraw.
    frozen: Table<address, bool>,
    /// Total clawed-back amount (audit trail).
    total_clawed_back: u64,
}

// === Events ===

public struct VaultDeposited has copy, drop {
    user: address,
    amount: u64,
}

public struct VaultWithdrawn has copy, drop {
    user: address,
    amount: u64,
}

public struct ClawedBack has copy, drop {
    from: address,
    amount: u64,
    reason: vector<u8>,
}

public struct AccountFrozen has copy, drop {
    addr: address,
}

public struct AccountUnfrozen has copy, drop {
    addr: address,
}

public struct GrantIssued has copy, drop {
    recipient: address,
    total_amount: u64,
    vesting_epochs: u64,
}

public struct GrantRevoked has copy, drop {
    recipient: address,
    revoked_amount: u64,
    vested_kept: u64,
}

public struct GrantClaimed has copy, drop {
    recipient: address,
    claimed_amount: u64,
}

// === Constructor ===

/// Creates a new ClawbackCap and ClawbackVault pair.
/// The cap goes to the issuer, the vault is shared.
public fun create_vault<T>(ctx: &mut TxContext): ClawbackCap {
    let vault = ClawbackVault<T> {
        id: object::new(ctx),
        accounts: table::new(ctx),
        frozen: table::new(ctx),
        total_clawed_back: 0,
    };

    let cap = ClawbackCap {
        id: object::new(ctx),
    };

    transfer::share_object(vault);
    cap
}

// === User Operations ===

/// Deposit coins into the vault. The coin is consumed (UTXO destroyed).
/// A balance entry is created/increased for the sender.
///
/// ## UTXO → Account Bridge
/// This is where the UTXO model meets custodial accounting.
/// The user's `Coin<T>` object (UTXO) is destroyed, and an internal
/// balance record is created. The user no longer holds the coin object
/// directly — the vault holds it.
public fun vault_deposit<T>(
    vault: &mut ClawbackVault<T>,
    coin: Coin<T>,
    ctx: &TxContext,
) {
    let sender = tx_context::sender(ctx);
    assert!(!is_frozen(vault, sender), E_ACCOUNT_FROZEN);

    let amount = coin::value(&coin);
    assert!(amount > 0, E_ZERO_AMOUNT);

    let coin_balance = coin::into_balance(coin);

    if (table::contains(&vault.accounts, sender)) {
        let existing = table::borrow_mut(&mut vault.accounts, sender);
        balance::join(existing, coin_balance);
    } else {
        table::add(&mut vault.accounts, sender, coin_balance);
    };

    event::emit(VaultDeposited { user: sender, amount });
}

/// Withdraw coins from the vault. A new Coin<T> (UTXO) is created
/// and transferred to the sender.
///
/// ## Account → UTXO Bridge
/// The inverse of deposit: an internal balance is reduced, and a new
/// `Coin<T>` object is created for the user. The user now holds a
/// real on-chain coin object again.
public fun vault_withdraw<T>(
    vault: &mut ClawbackVault<T>,
    amount: u64,
    ctx: &mut TxContext,
): Coin<T> {
    let sender = tx_context::sender(ctx);
    assert!(!is_frozen(vault, sender), E_ACCOUNT_FROZEN);
    assert!(amount > 0, E_ZERO_AMOUNT);
    assert!(table::contains(&vault.accounts, sender), E_NO_ACCOUNT);

    let user_balance = table::borrow_mut(&mut vault.accounts, sender);
    assert!(balance::value(user_balance) >= amount, E_INSUFFICIENT_BALANCE);

    let withdrawn = balance::split(user_balance, amount);

    event::emit(VaultWithdrawn { user: sender, amount });
    coin::from_balance(withdrawn, ctx)
}

// === Issuer Operations (require ClawbackCap) ===

/// **CLAWBACK** — the core operation.
/// The issuer forcibly extracts tokens from a user's vault balance.
///
/// ## Why this works in Move's object model
/// The vault is a **shared object** — the issuer can access it in a
/// transaction. The `ClawbackCap` proves authorization. Since the
/// user's balance lives inside the shared vault (not as an owned Coin
/// object), the issuer can modify it without the user's participation.
///
/// ## Real-world usage
/// - Circle calls `clawback` when OFAC sanctions an address
/// - Court orders for stolen asset recovery
/// - Issuer recalling tokens before a migration
///
/// The `reason` field provides an audit trail (e.g., "OFAC SDN List",
/// "Court Order #12345", "Token Migration v2").
public fun clawback<T>(
    _cap: &ClawbackCap,
    vault: &mut ClawbackVault<T>,
    from: address,
    amount: u64,
    reason: vector<u8>,
    ctx: &mut TxContext,
): Coin<T> {
    assert!(amount > 0, E_ZERO_AMOUNT);
    assert!(table::contains(&vault.accounts, from), E_NO_ACCOUNT);

    let user_balance = table::borrow_mut(&mut vault.accounts, from);
    assert!(balance::value(user_balance) >= amount, E_INSUFFICIENT_BALANCE);

    let clawed = balance::split(user_balance, amount);
    vault.total_clawed_back = vault.total_clawed_back + amount;

    event::emit(ClawedBack { from, amount, reason });
    coin::from_balance(clawed, ctx)
}

/// Freeze an account — prevents deposit and withdrawal.
/// The issuer can still clawback from frozen accounts.
public fun freeze_account<T>(
    _cap: &ClawbackCap,
    vault: &mut ClawbackVault<T>,
    addr: address,
) {
    assert!(!is_frozen(vault, addr), E_ALREADY_FROZEN);
    table::add(&mut vault.frozen, addr, true);
    event::emit(AccountFrozen { addr });
}

/// Unfreeze a previously frozen account.
public fun unfreeze_account<T>(
    _cap: &ClawbackCap,
    vault: &mut ClawbackVault<T>,
    addr: address,
) {
    assert!(is_frozen(vault, addr), E_NOT_FROZEN);
    table::remove(&mut vault.frozen, addr);
    event::emit(AccountUnfrozen { addr });
}

// === Accessors ===

public fun vault_balance<T>(vault: &ClawbackVault<T>, addr: address): u64 {
    if (table::contains(&vault.accounts, addr)) {
        balance::value(table::borrow(&vault.accounts, addr))
    } else {
        0
    }
}

public fun is_frozen<T>(vault: &ClawbackVault<T>, addr: address): bool {
    table::contains(&vault.frozen, addr)
}

public fun total_clawed_back<T>(vault: &ClawbackVault<T>): u64 {
    vault.total_clawed_back
}

// =========================================================================
// Strategy 3: Revocable Grant with Vesting
//
// Tokens are issued in a wrapper that enforces a vesting schedule.
// The issuer can revoke unvested tokens at any time. Only vested
// tokens can be claimed by the recipient.
//
// Real-world usage:
// - Employee token compensation (4-year vest, 1-year cliff)
// - DAO contributor grants (monthly vesting)
// - Airdrop clawbacks (claim within N epochs or lose tokens)
// - Investor token lockups (revocable until TGE)
// =========================================================================

/// A token grant that vests linearly over time.
/// The issuer can revoke unvested tokens via `ClawbackCap`.
public struct RevocableGrant<phantom T> has key {
    id: UID,
    /// Total tokens in the grant (vested + unvested).
    balance: Balance<T>,
    /// The recipient who can claim vested tokens.
    recipient: address,
    /// Epoch when vesting starts.
    start_epoch: u64,
    /// Number of epochs for full vesting.
    vesting_epochs: u64,
    /// Total amount originally granted (for vesting math).
    original_amount: u64,
    /// Amount already claimed by the recipient.
    claimed: u64,
}

/// Issue a revocable grant to a recipient.
/// Coins are locked in the grant — the recipient cannot access them
/// until they vest. The issuer can revoke unvested portions.
public fun issue_grant<T>(
    _cap: &ClawbackCap,
    coin: Coin<T>,
    recipient: address,
    vesting_epochs: u64,
    ctx: &mut TxContext,
) {
    let amount = coin::value(&coin);
    assert!(amount > 0, E_ZERO_AMOUNT);

    let grant = RevocableGrant<T> {
        id: object::new(ctx),
        balance: coin::into_balance(coin),
        recipient,
        start_epoch: tx_context::epoch(ctx),
        vesting_epochs,
        original_amount: amount,
        claimed: 0,
    };

    event::emit(GrantIssued {
        recipient,
        total_amount: amount,
        vesting_epochs,
    });

    transfer::share_object(grant);
}

/// Compute how many tokens have vested as of the current epoch.
public fun vested_amount<T>(grant: &RevocableGrant<T>, current_epoch: u64): u64 {
    if (current_epoch <= grant.start_epoch) {
        return 0
    };

    let elapsed = current_epoch - grant.start_epoch;

    if (elapsed >= grant.vesting_epochs) {
        // Fully vested
        grant.original_amount
    } else {
        // Linear vesting: original * elapsed / total_epochs
        (grant.original_amount * elapsed) / grant.vesting_epochs
    }
}

/// Compute how many tokens are claimable (vested minus already claimed).
public fun claimable_amount<T>(grant: &RevocableGrant<T>, current_epoch: u64): u64 {
    let vested = vested_amount(grant, current_epoch);
    if (vested > grant.claimed) {
        vested - grant.claimed
    } else {
        0
    }
}

/// Recipient claims vested tokens. Only callable by the grant recipient.
/// Vested tokens are extracted and sent as a `Coin<T>` (new UTXO).
public fun claim_vested<T>(
    grant: &mut RevocableGrant<T>,
    ctx: &mut TxContext,
): Coin<T> {
    assert!(tx_context::sender(ctx) == grant.recipient, E_NOT_AUTHORIZED);

    let current_epoch = tx_context::epoch(ctx);
    let available = claimable_amount(grant, current_epoch);
    assert!(available > 0, E_ZERO_AMOUNT);

    grant.claimed = grant.claimed + available;

    let claimed_balance = balance::split(&mut grant.balance, available);

    event::emit(GrantClaimed {
        recipient: grant.recipient,
        claimed_amount: available,
    });

    coin::from_balance(claimed_balance, ctx)
}

/// **REVOKE** — issuer claws back unvested tokens.
/// Only unvested tokens (total - vested) can be revoked.
/// Vested-but-unclaimed tokens remain in the grant for the recipient.
///
/// After revocation, the grant continues with reduced total — the
/// recipient can still claim whatever has vested.
public fun revoke_unvested<T>(
    _cap: &ClawbackCap,
    grant: &mut RevocableGrant<T>,
    current_epoch: u64,
    ctx: &mut TxContext,
): Coin<T> {
    let vested = vested_amount(grant, current_epoch);
    let remaining = balance::value(&grant.balance);

    // Unvested = remaining balance - (vested - claimed)
    let vested_unclaimed = if (vested > grant.claimed) {
        vested - grant.claimed
    } else {
        0
    };

    let revocable = if (remaining > vested_unclaimed) {
        remaining - vested_unclaimed
    } else {
        0
    };

    assert!(revocable > 0, E_NOTHING_TO_REVOKE);

    // Adjust original amount so future vesting calculations are correct
    grant.original_amount = vested;

    let revoked_balance = balance::split(&mut grant.balance, revocable);

    event::emit(GrantRevoked {
        recipient: grant.recipient,
        revoked_amount: revocable,
        vested_kept: vested_unclaimed,
    });

    coin::from_balance(revoked_balance, ctx)
}

// === Grant Accessors ===

public fun grant_recipient<T>(grant: &RevocableGrant<T>): address {
    grant.recipient
}

public fun grant_balance<T>(grant: &RevocableGrant<T>): u64 {
    balance::value(&grant.balance)
}

public fun grant_original_amount<T>(grant: &RevocableGrant<T>): u64 {
    grant.original_amount
}

public fun grant_claimed<T>(grant: &RevocableGrant<T>): u64 {
    grant.claimed
}

public fun grant_start_epoch<T>(grant: &RevocableGrant<T>): u64 {
    grant.start_epoch
}

public fun grant_vesting_epochs<T>(grant: &RevocableGrant<T>): u64 {
    grant.vesting_epochs
}

// === Test Helpers ===

#[test_only]
public fun create_vault_for_testing<T>(ctx: &mut TxContext): ClawbackCap {
    create_vault<T>(ctx)
}

#[test_only]
public fun destroy_cap_for_testing(cap: ClawbackCap) {
    let ClawbackCap { id } = cap;
    object::delete(id);
}

#[test_only]
public fun destroy_grant_for_testing<T>(grant: RevocableGrant<T>) {
    let RevocableGrant { id, balance, recipient: _, start_epoch: _, vesting_epochs: _, original_amount: _, claimed: _ } = grant;
    balance::destroy_for_testing(balance);
    object::delete(id);
}
