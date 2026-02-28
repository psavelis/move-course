/// Module 08 — Constant-Product AMM
///
/// A minimal x * y = k automated market maker. Demonstrates phantom
/// generics for typed pools and LP tokens.
#[allow(deprecated_usage, lint(self_transfer))]
module defi::amm;

use sui::balance::{Self, Balance, Supply};
use sui::coin::{Self, Coin};
use sui::event;
use sui::math;

// === Error Codes ===

const E_ZERO_AMOUNT: u64 = 0;
const E_INSUFFICIENT_LIQUIDITY: u64 = 1;
const E_SLIPPAGE: u64 = 2;
const E_POOL_EMPTY: u64 = 3;

// === Structs ===

/// LP token type — phantom generics ensure LP<X,Y> tokens can only be
/// redeemed against Pool<X,Y>. You cannot mix pools.
public struct LP<phantom X, phantom Y> has drop {}

/// A constant-product liquidity pool for token pair (X, Y).
/// Each pool is a shared object — anyone can swap or provide liquidity.
public struct Pool<phantom X, phantom Y> has key {
    id: UID,
    reserve_x: Balance<X>,
    reserve_y: Balance<Y>,
    lp_supply: Supply<LP<X, Y>>,
    fee_bps: u64,
}

// === Events ===

public struct PoolCreated has copy, drop {
    pool_id: address,
    initial_x: u64,
    initial_y: u64,
    lp_minted: u64,
}

public struct LiquidityAdded has copy, drop {
    pool_id: address,
    x_added: u64,
    y_added: u64,
    lp_minted: u64,
}

public struct LiquidityRemoved has copy, drop {
    pool_id: address,
    x_removed: u64,
    y_removed: u64,
    lp_burned: u64,
}

public struct Swapped has copy, drop {
    pool_id: address,
    x_in: u64,
    y_out: u64,
}

// === Pool Creation ===

/// Creates a new pool with initial liquidity. Returns LP tokens to the creator.
/// Initial LP tokens = sqrt(x * y).
public fun create_pool<X, Y>(
    coin_x: Coin<X>,
    coin_y: Coin<Y>,
    fee_bps: u64,
    ctx: &mut TxContext,
) {
    let x_amount = coin::value(&coin_x);
    let y_amount = coin::value(&coin_y);
    assert!(x_amount > 0 && y_amount > 0, E_ZERO_AMOUNT);

    let lp_amount = math::sqrt(x_amount * y_amount);
    let mut lp_supply = balance::create_supply(LP<X, Y> {});
    let lp_balance = balance::increase_supply(&mut lp_supply, lp_amount);

    let pool = Pool<X, Y> {
        id: object::new(ctx),
        reserve_x: coin::into_balance(coin_x),
        reserve_y: coin::into_balance(coin_y),
        lp_supply,
        fee_bps,
    };

    event::emit(PoolCreated {
        pool_id: object::uid_to_address(&pool.id),
        initial_x: x_amount,
        initial_y: y_amount,
        lp_minted: lp_amount,
    });

    transfer::share_object(pool);
    transfer::public_transfer(coin::from_balance(lp_balance, ctx), tx_context::sender(ctx));
}

// === Liquidity ===

/// Adds liquidity proportional to current reserves. Returns LP tokens.
public fun add_liquidity<X, Y>(
    pool: &mut Pool<X, Y>,
    coin_x: Coin<X>,
    coin_y: Coin<Y>,
    ctx: &mut TxContext,
): Coin<LP<X, Y>> {
    let x_amount = coin::value(&coin_x);
    let y_amount = coin::value(&coin_y);
    assert!(x_amount > 0 && y_amount > 0, E_ZERO_AMOUNT);

    let x_reserve = balance::value(&pool.reserve_x);
    let y_reserve = balance::value(&pool.reserve_y);
    let lp_total = balance::supply_value(&pool.lp_supply);

    // LP tokens proportional to the smaller ratio
    let lp_x = (x_amount * lp_total) / x_reserve;
    let lp_y = (y_amount * lp_total) / y_reserve;
    let lp_amount = if (lp_x < lp_y) { lp_x } else { lp_y };
    assert!(lp_amount > 0, E_ZERO_AMOUNT);

    balance::join(&mut pool.reserve_x, coin::into_balance(coin_x));
    balance::join(&mut pool.reserve_y, coin::into_balance(coin_y));
    let lp_balance = balance::increase_supply(&mut pool.lp_supply, lp_amount);

    event::emit(LiquidityAdded {
        pool_id: object::uid_to_address(&pool.id),
        x_added: x_amount,
        y_added: y_amount,
        lp_minted: lp_amount,
    });

    coin::from_balance(lp_balance, ctx)
}

/// Removes liquidity by burning LP tokens. Returns proportional reserves.
public fun remove_liquidity<X, Y>(
    pool: &mut Pool<X, Y>,
    lp_coin: Coin<LP<X, Y>>,
    ctx: &mut TxContext,
): (Coin<X>, Coin<Y>) {
    let lp_amount = coin::value(&lp_coin);
    assert!(lp_amount > 0, E_ZERO_AMOUNT);

    let x_reserve = balance::value(&pool.reserve_x);
    let y_reserve = balance::value(&pool.reserve_y);
    let lp_total = balance::supply_value(&pool.lp_supply);

    let x_out = (x_reserve * lp_amount) / lp_total;
    let y_out = (y_reserve * lp_amount) / lp_total;
    assert!(x_out > 0 && y_out > 0, E_INSUFFICIENT_LIQUIDITY);

    balance::decrease_supply(&mut pool.lp_supply, coin::into_balance(lp_coin));

    event::emit(LiquidityRemoved {
        pool_id: object::uid_to_address(&pool.id),
        x_removed: x_out,
        y_removed: y_out,
        lp_burned: lp_amount,
    });

    (
        coin::from_balance(balance::split(&mut pool.reserve_x, x_out), ctx),
        coin::from_balance(balance::split(&mut pool.reserve_y, y_out), ctx),
    )
}

// === Swap ===

/// Swaps coin X for coin Y. Uses constant-product formula with fee.
/// `min_y_out` provides slippage protection.
public fun swap_x_for_y<X, Y>(
    pool: &mut Pool<X, Y>,
    coin_x: Coin<X>,
    min_y_out: u64,
    ctx: &mut TxContext,
): Coin<Y> {
    let x_in = coin::value(&coin_x);
    assert!(x_in > 0, E_ZERO_AMOUNT);

    let x_reserve = balance::value(&pool.reserve_x);
    let y_reserve = balance::value(&pool.reserve_y);
    assert!(y_reserve > 0, E_POOL_EMPTY);

    // Apply fee: effective_x_in = x_in * (10000 - fee_bps) / 10000
    let x_in_with_fee = x_in * (10000 - pool.fee_bps);
    let y_out = (y_reserve * x_in_with_fee) / (x_reserve * 10000 + x_in_with_fee);

    assert!(y_out >= min_y_out, E_SLIPPAGE);
    assert!(y_out > 0, E_INSUFFICIENT_LIQUIDITY);

    balance::join(&mut pool.reserve_x, coin::into_balance(coin_x));

    event::emit(Swapped {
        pool_id: object::uid_to_address(&pool.id),
        x_in,
        y_out,
    });

    coin::from_balance(balance::split(&mut pool.reserve_y, y_out), ctx)
}

/// Swaps coin Y for coin X.
public fun swap_y_for_x<X, Y>(
    pool: &mut Pool<X, Y>,
    coin_y: Coin<Y>,
    min_x_out: u64,
    ctx: &mut TxContext,
): Coin<X> {
    let y_in = coin::value(&coin_y);
    assert!(y_in > 0, E_ZERO_AMOUNT);

    let x_reserve = balance::value(&pool.reserve_x);
    let y_reserve = balance::value(&pool.reserve_y);
    assert!(x_reserve > 0, E_POOL_EMPTY);

    let y_in_with_fee = y_in * (10000 - pool.fee_bps);
    let x_out = (x_reserve * y_in_with_fee) / (y_reserve * 10000 + y_in_with_fee);

    assert!(x_out >= min_x_out, E_SLIPPAGE);
    assert!(x_out > 0, E_INSUFFICIENT_LIQUIDITY);

    balance::join(&mut pool.reserve_y, coin::into_balance(coin_y));

    event::emit(Swapped {
        pool_id: object::uid_to_address(&pool.id),
        x_in: y_in,
        y_out: x_out,
    });

    coin::from_balance(balance::split(&mut pool.reserve_x, x_out), ctx)
}

// === Accessors ===

public fun reserve_x<X, Y>(pool: &Pool<X, Y>): u64 { balance::value(&pool.reserve_x) }
public fun reserve_y<X, Y>(pool: &Pool<X, Y>): u64 { balance::value(&pool.reserve_y) }
public fun lp_supply<X, Y>(pool: &Pool<X, Y>): u64 { balance::supply_value(&pool.lp_supply) }
