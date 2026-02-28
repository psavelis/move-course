# Module 07 — Token Standards

Move's token system is fundamentally different from EVM's. In Solidity, ERC-20 is a standard interface — any contract can claim to implement it, and compliance is enforced only by convention. In Move, the `Coin<T>` type is a framework-level primitive with safety guarantees enforced by the compiler and VM.

## Fungible Tokens — `Coin<T>`

The Sui framework defines `Coin<phantom T>`:

```move
// From sui::coin (framework source)
public struct Coin<phantom T> has key, store {
    id: UID,
    balance: Balance<T>,
}
```

- `phantom T` makes each coin type incompatible with every other — `Coin<SUI>` ≠ `Coin<USDC>`.
- No `copy` ability — coins cannot be duplicated.
- No `drop` ability — coins cannot be silently discarded.
- `store` — coins can be stored in other objects.
- `key` — coins are first-class objects with a unique ID.

### Creating a New Coin Type

```move
public struct MY_TOKEN has drop {}

fun init(witness: MY_TOKEN, ctx: &mut TxContext) {
    let (treasury_cap, metadata) = coin::create_currency(
        witness,           // OTW proving first-time creation
        6,                 // decimals
        b"MYT",            // symbol
        b"My Token",       // name
        b"A sample token", // description
        option::none(),    // icon URL
        ctx,
    );
    transfer::public_freeze_object(metadata);
    transfer::public_transfer(treasury_cap, tx_context::sender(ctx));
}
```

- **`TreasuryCap<T>`** — the mint/burn authority. Whoever holds this object controls supply. There is exactly one per coin type.
- **`CoinMetadata<T>`** — name, symbol, decimals, icon. Typically frozen (immutable) after creation.

### EVM Comparison

| | ERC-20 (Solidity) | Coin<T> (Move) |
|-|-------------------|----------------|
| Type safety | Runtime (contract address) | Compile-time (phantom type) |
| Double-spend prevention | `balances[from] -= amount` logic | No `copy` ability on `Coin` |
| Approval mechanism | `approve()` + `transferFrom()` | Not needed — coins are objects passed directly |
| Burn protection | Contract logic (`_burn` function) | No `drop` ability — must use `coin::burn()` with `TreasuryCap` |
| Mint authority | `onlyMinter` modifier (runtime) | `TreasuryCap<T>` capability (type-level) |

> **🔶 Aptos**: Uses `coin::initialize<CoinType>()` with a similar witness pattern. Aptos also has a newer `FungibleAsset` standard that supports more flexible fungible token operations. See [Aptos Coin Standard](https://aptos.dev/en/build/smart-contracts/coins).

## Non-Fungible Tokens

In Move, any struct with `key` (and typically `store`) is already a unique object. There is no separate "NFT standard" — the object model itself provides uniqueness:

```move
public struct Artwork has key, store {
    id: UID,
    name: String,
    artist: address,
    image_url: String,
    edition: u64,
}
```

Each `Artwork` instance has a unique `UID`. It cannot be duplicated (no `copy`). It has `store` so it can be transferred and traded.

### Display Standard

Sui provides `sui::display::Display<T>` for off-chain rendering metadata:

```move
use sui::display;
use sui::package;

fun init(otw: MY_NFT, ctx: &mut TxContext) {
    let publisher = package::claim(otw, ctx);
    let mut d = display::new_with_fields<Artwork>(
        &publisher,
        vector[
            string::utf8(b"name"),
            string::utf8(b"image_url"),
            string::utf8(b"description"),
        ],
        vector[
            string::utf8(b"{name}"),
            string::utf8(b"{image_url}"),
            string::utf8(b"Artwork by {artist}"),
        ],
        ctx,
    );
    display::update_version(&mut d);
    transfer::public_transfer(d, tx_context::sender(ctx));
    transfer::public_transfer(publisher, tx_context::sender(ctx));
}
```

> **🔶 Aptos**: Has a dedicated `Token` module under `aptos_token_objects`. NFTs use `token::create_named_token()` with `ConstructorRef`. See [Aptos Token Standard](https://aptos.dev/en/build/smart-contracts/digital-asset).

## Source Code

See [`sources/managed_coin.move`](sources/managed_coin.move) for a full fungible token implementation, [`sources/nft.move`](sources/nft.move) for an NFT with collection management, [`sources/ref_patterns.move`](sources/ref_patterns.move) for a dedicated reference semantics walkthrough, [`sources/utxo_patterns.move`](sources/utxo_patterns.move) for UTXO model patterns mapped to Move, and [`sources/clawback.move`](sources/clawback.move) for production clawback/compliance patterns. Tests in [`tests/`](tests/).

## Reference Semantics — Deep Dive

Every function in this module was designed to showcase one of Move's three reference modes. Understanding these is critical because **the function signature IS the access control** in Move — no runtime modifiers needed.

### The Three Modes

```text
┌──────────────────────────────────────────────────────────────────┐
│ Mode        │ Syntax     │ Can read │ Can write │ Consumed?      │
├─────────────┼────────────┼──────────┼───────────┼────────────────┤
│ Immutable   │ &T         │ ✅       │ ❌        │ ❌ (borrowed)  │
│ Mutable     │ &mut T     │ ✅       │ ✅        │ ❌ (borrowed)  │
│ Owned       │ T          │ ✅       │ ✅        │ ✅ (moved in)  │
└──────────────────────────────────────────────────────────────────┘
```

### `&T` — Immutable Reference (Read-Only)

Used when a function only needs to inspect an object. The caller retains full ownership.

```move
// Anyone can check the supply — read-only access
public fun total_supply(treasury_cap: &TreasuryCap<T>): u64 {
    coin::total_supply(treasury_cap)
}

// Vault example: read balance, check limits, compute stats
public fun balance<T>(vault: &Vault<T>): u64 { ... }
public fun is_empty<T>(vault: &Vault<T>): bool { ... }
```

**Solidity analogy:** `view` functions — `function balanceOf(address) external view returns (uint256)`.

**Key insight:** Multiple `&T` references can exist simultaneously. This is safe because no one can mutate the object while immutable borrows are active.

### `&mut T` — Mutable Reference (Read + Write)

Used when a function needs to modify an object's internal state. Only the object owner can supply `&mut`, making this an implicit ownership check.

```move
// Only the TreasuryCap holder can mint — &mut required
public fun mint(treasury_cap: &mut TreasuryCap<T>, amount: u64, ...) {
    coin::mint(treasury_cap, amount, ctx)  // increments supply counter
}

// Only the vault owner can deposit/withdraw
public fun deposit<T>(vault: &mut Vault<T>, coin: Coin<T>) { ... }
public fun withdraw<T>(vault: &mut Vault<T>, amount: u64, ...): Coin<T> { ... }
```

**Solidity analogy:** State-modifying functions behind `onlyOwner` — `function mint(address to, uint256 amount) external onlyMinter`.

**Key insight:** Only ONE `&mut T` reference can exist at a time. This prevents data races and ensures sequential consistency — similar to Rust's borrow checker.

### `T` — Owned / By Value (Consume)

Used when a function destroys or takes permanent ownership of a value. After the call, the original variable no longer exists — the compiler erases it.

```move
// The coin is DESTROYED — it cannot be spent again
public fun burn(treasury_cap: &mut TreasuryCap<T>, coin: Coin<T>) {
    coin::burn(treasury_cap, coin)  // coin is consumed
}

// The vault is DESTROYED — returns remaining balance
public fun close_vault<T>(vault: Vault<T>, ctx: &mut TxContext): Coin<T> { ... }
```

**Solidity analogy:** `selfdestruct()` or `_burn()` — but enforced at compile time, not runtime.

**Key insight:** This is how Move prevents double-spend at the language level. If a coin is passed by value into `burn()`, the compiler will reject any code that tries to use that coin variable afterward.

### Combining Modes — Real Patterns

Real stablecoin and DeFi code constantly combines these modes:

```move
// Split: &mut (original coin mutated) → new coin returned by value
let payment = coin::split(&mut my_coin, 100, ctx);

// Merge: &mut (target receives balance) + Coin by value (consumed)
coin::join(&mut my_coin, other_coin);

// Deposit: &mut vault (balance increases) + Coin by value (consumed)
vault::deposit(&mut vault, payment);

// Withdraw: &mut vault (balance decreases) → Coin returned by value
let withdrawn = vault::withdraw(&mut vault, 50, ctx);
```

### Stablecoin Context

The [`stablecoin.move`](../08-defi-patterns/sources/stablecoin.move) module in Module 08 demonstrates how references compose in a production-like pattern:

```move
public fun mint(
    _admin: &AdminCap,              // & — proof of authority (read-only, not consumed)
    treasury: &mut TreasuryCap<T>,  // &mut — supply counter mutation
    state: &StablecoinState,        // & — read pause/deny status
    amount: u64,
    recipient: address,
    ctx: &mut TxContext,            // &mut — object creation needs unique IDs
) { ... }
```

Three different reference modes in one function signature, each chosen for a specific reason:
- `&AdminCap` — proves the caller is an admin without consuming the capability
- `&mut TreasuryCap` — mutates the supply counter; only the treasury owner can call
- `&StablecoinState` — reads the pause flag and deny list; no mutation needed

## References

- [Sui Coin Standard](https://docs.sui.io/standards/coin)
- [The Move Book — Coin](https://move-book.com/programmability/coin.html)
- [Sui Display Standard](https://docs.sui.io/standards/display)
- [Aptos Coin Standard](https://aptos.dev/en/build/smart-contracts/coins)
- [Aptos Fungible Asset](https://aptos.dev/en/build/smart-contracts/fungible-asset)

## UTXO Model in Move — Why It's the Default

Move's `Coin<T>` is not inspired by UTXOs — it **IS** a UTXO. Every coin object is a discrete, unique, indivisible value that must be explicitly consumed, split, or merged. This is the foundational design choice of Move, not an afterthought.

### The Mapping

```text
┌─────────────────────────────────────────────────────────────────────┐
│  Concept          │ Bitcoin UTXO         │ Sui Move Coin<T>        │
├───────────────────┼──────────────────────┼─────────────────────────┤
│ Identity          │ txid:vout            │ ObjectID (UID)          │
│ Value             │ satoshis             │ Balance<T>              │
│ Ownership         │ scriptPubKey         │ owner field (address)   │
│ Spend             │ Consume + new UTXOs  │ By-value move + split   │
│ Double-spend      │ Consensus prevents   │ Compiler prevents       │
│ No-copy           │ Protocol rule        │ No `copy` ability       │
│ No-discard        │ Must spend fully     │ No `drop` ability       │
│ Change output     │ New UTXO to self     │ coin::split remainder   │
│ Consolidation     │ Multiple inputs      │ coin::join              │
│ Batch pay         │ Multiple outputs     │ Multiple transfers      │
└─────────────────────────────────────────────────────────────────────┘
```

### Why UTXO Over Account Model?

Solidity uses an **account-balance model** where all ERC-20 balances live in `mapping(address => uint256)`. Move chose the UTXO-inspired object model because:

1. **Type safety** — `Coin<SUI>` ≠ `Coin<USDC>` at compile time, not just by contract address
2. **Linear types** — no `copy`, no `drop` → double-spend is impossible at the language level
3. **No reentrancy** — coins are passed by value; no callback-based transfer mechanism
4. **Parallel execution** — independent coin objects can be processed in parallel (Sui's key scaling advantage)
5. **No approval/allowance** — you either own the coin and can move it, or you don't. No `approve()` + `transferFrom()` attack surface

### UTXO Patterns

See [`sources/utxo_patterns.move`](sources/utxo_patterns.move) for all five patterns:

| Pattern | Bitcoin Equivalent | Move Implementation |
|---------|-------------------|---------------------|
| **Simple Pay** | 1 input → 1 output + change | `coin::split(&mut coin, amount)` |
| **Consolidate** | N inputs → 1 output | `coin::join(&mut primary, other)` |
| **Batch Pay** | 1 input → N outputs + change | Loop of `coin::split` + `transfer` |
| **Pay Exact** | 1 input → 1 output (no change) | Pass `Coin<T>` by value |
| **Coin Selection** | Choose UTXOs to meet target | Consolidate + split + return change |

```move
// The mental model — physical bills, not a ledger balance:
// Bitcoin:  [50 UTXO] → tx → [30 to merchant] + [20 change]
// Move:     [50 Coin] → split → [30 Coin transferred] + [20 Coin kept]
// Solidity: balances[you] -= 30; balances[merchant] += 30;  (no objects)
```

## Clawback — Compliance for Regulated Tokens

Clawback is the ability for an authorized entity to forcibly reclaim tokens from a holder. This is a **mandatory requirement** for regulated financial tokens and is actively used in production by USDC (Circle), PYUSD (PayPal), EURC, Paxos, and Tether.

### The UTXO Challenge

In Solidity's account model, clawback is trivial — the issuer modifies `balances[target]` directly. In Move's object model, coins are **owned objects** that only the owner can move. This requires different architectural strategies.

### Three Production Strategies

See [`sources/clawback.move`](sources/clawback.move) for full implementations:

#### Strategy 1: Custodial Vault

All user balances are held in a shared `ClawbackVault` object. The issuer retains a `ClawbackCap` that can extract from any user's slot.

```move
// Users deposit coins into the vault (UTXO → account bridge)
clawback::vault_deposit(&mut vault, coin, ctx);

// Issuer can freeze accounts and claw back funds
clawback::freeze_account(&cap, &mut vault, target_addr);
clawback::clawback(&cap, &mut vault, target_addr, amount, b"OFAC sanctions", ctx);
```

**Trade-off:** Users don't directly own coins (custodial model), but the issuer has full compliance power. Analogous to a bank account where the bank can freeze/seize per court order.

#### Strategy 2: Deny List (Sui Native)

Sui's framework includes `coin::deny_list` for framework-level address blocking. The issuer can prevent transfers to/from sanctioned addresses. This is how Circle implements USDC on Sui — no custom vault needed.

#### Strategy 3: Revocable Grants with Vesting

Tokens are issued in a `RevocableGrant` wrapper with a linear vesting schedule. The issuer can revoke unvested tokens at any time.

```move
// Issue a 1000 SUI grant vesting over 10 epochs
clawback::issue_grant(&cap, coin, employee, 10, ctx);

// After 5 epochs: 500 vested (employee's), 500 unvested (revocable)
clawback::revoke_unvested(&cap, &mut grant, current_epoch, ctx);

// Employee can claim vested tokens at any time
clawback::claim_vested(&mut grant, ctx);
```

**Use cases:** Employee token compensation, DAO contributor grants, airdrop clawbacks, investor lockups.

### Regulatory Context

Multiple jurisdictions require clawback mechanisms for compliant token issuance:
- **OFAC (US)** — sanctions enforcement, asset freezing
- **MiCA (EU)** — Markets in Crypto-Assets regulation (effective 2024) requires stablecoin issuers to demonstrate clawback capability
- **Travel Rule** — FATF requirements for transaction monitoring above thresholds

## References

- [Sui Coin Standard](https://docs.sui.io/standards/coin)
- [The Move Book — Coin](https://move-book.com/programmability/coin.html)
- [Sui Display Standard](https://docs.sui.io/standards/display)
- [Aptos Coin Standard](https://aptos.dev/en/build/smart-contracts/coins)
- [Aptos Fungible Asset](https://aptos.dev/en/build/smart-contracts/fungible-asset)

---

← [Module 06 — Testing](../06-testing/) · [Module 08 — DeFi Patterns →](../08-defi-patterns/)
