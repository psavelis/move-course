/// Module 07 — Managed Fungible Coin
///
/// A complete fungible token with mint, burn, and controlled supply.
/// Mirrors real-world stablecoin and governance token patterns.
#[allow(deprecated_usage)]
module tokens::managed_coin;

use sui::coin::{Self, Coin, TreasuryCap};
use sui::url;

// === OTW ===

/// One-Time Witness — the struct name MUST match the module name
/// in UPPERCASE. The framework uses this to guarantee a coin type
/// can only be created once per package.
public struct MANAGED_COIN has drop {}

// === Module Init ===

/// Called once at package publication. Creates the coin type,
/// freezes the metadata, and transfers the TreasuryCap to the publisher.
fun init(witness: MANAGED_COIN, ctx: &mut TxContext) {
    let (treasury_cap, metadata) = coin::create_currency(
        witness,
        8,                              // decimals (like BTC)
        b"MGDC",                        // symbol
        b"Managed Coin",                // name
        b"A managed fungible token for the Move course", // description
        option::some(url::new_unsafe_from_bytes(
            b"https://example.com/icon.png"
        )),
        ctx,
    );

    // Freeze metadata — no one can change name/symbol/decimals after this
    transfer::public_freeze_object(metadata);

    // Transfer mint authority to the publisher
    transfer::public_transfer(treasury_cap, tx_context::sender(ctx));
}

// === Public API ===

/// Mints new tokens. Requires the TreasuryCap.
/// In Solidity terms: onlyMinter { _mint(recipient, amount) }
public fun mint(
    treasury_cap: &mut TreasuryCap<MANAGED_COIN>,
    amount: u64,
    recipient: address,
    ctx: &mut TxContext,
) {
    let coin = coin::mint(treasury_cap, amount, ctx);
    transfer::public_transfer(coin, recipient);
}

/// Burns tokens. Requires the TreasuryCap and the coins to burn.
/// The coins are destroyed — removed from total supply.
public fun burn(
    treasury_cap: &mut TreasuryCap<MANAGED_COIN>,
    coin: Coin<MANAGED_COIN>,
) {
    coin::burn(treasury_cap, coin);
}

/// Returns the total supply of minted tokens.
public fun total_supply(treasury_cap: &TreasuryCap<MANAGED_COIN>): u64 {
    coin::total_supply(treasury_cap)
}

// === Test Helpers ===

#[test_only]
public fun init_for_testing(ctx: &mut TxContext) {
    init(MANAGED_COIN {}, ctx);
}
