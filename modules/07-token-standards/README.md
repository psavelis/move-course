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

See [`sources/managed_coin.move`](sources/managed_coin.move) for a full fungible token implementation and [`sources/nft.move`](sources/nft.move) for an NFT with collection management. Tests in [`tests/token_tests.move`](tests/token_tests.move).

## References

- [Sui Coin Standard](https://docs.sui.io/standards/coin)
- [The Move Book — Coin](https://move-book.com/programmability/coin.html)
- [Sui Display Standard](https://docs.sui.io/standards/display)
- [Aptos Coin Standard](https://aptos.dev/en/build/smart-contracts/coins)
- [Aptos Fungible Asset](https://aptos.dev/en/build/smart-contracts/fungible-asset)

---

← [Module 06 — Testing](../06-testing/) · [Module 08 — DeFi Patterns →](../08-defi-patterns/)
