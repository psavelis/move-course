# Module 11 — Rust SDK Integration

Interacting with Move contracts from off-chain Rust services.

## Why Rust?

Move contracts run on-chain. Production systems need off-chain services to:

- Build and submit transactions programmatically.
- Stream and index events for analytics or downstream processing.
- Query object state for dashboards, APIs, or automated workflows.
- Run keeper bots (liquidation, oracle updates, rebalancing).

Sui provides a first-party Rust SDK. This module covers the core patterns; the [`rust-api/`](../../rust-api/) directory contains a working gRPC server that demonstrates these in practice.

## Sui Rust SDK

### Installation

```toml
# Cargo.toml
[dependencies]
sui-sdk = { git = "https://github.com/MystenLabs/sui.git", branch = "testnet", package = "sui-sdk" }
tokio = { version = "1", features = ["full"] }
anyhow = "1"
```

### Connecting to a Node

```rust
use sui_sdk::SuiClientBuilder;

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    // Devnet
    let client = SuiClientBuilder::default()
        .build("https://fullnode.devnet.sui.io:443")
        .await?;

    // Testnet
    let client = SuiClientBuilder::default()
        .build("https://fullnode.testnet.sui.io:443")
        .await?;

    // Local
    let client = SuiClientBuilder::default()
        .build("http://127.0.0.1:9000")
        .await?;

    Ok(())
}
```

> **🔶 Aptos**: Use the [Aptos Rust SDK](https://github.com/aptos-labs/aptos-core/tree/main/sdk). Connection is via `aptos_sdk::rest_client::Client::new(url)`.

### Reading Objects

```rust
use sui_sdk::types::base_types::ObjectID;

let object_id = ObjectID::from_hex_literal("0x...")?;
let object = client
    .read_api()
    .get_object_with_options(object_id, SuiObjectDataOptions::full_content())
    .await?;

if let Some(data) = object.data {
    println!("Owner: {:?}", data.owner);
    println!("Type: {:?}", data.type_);
}
```

### Building & Executing Transactions

```rust
use sui_sdk::types::transaction::Transaction;
use sui_sdk::types::quorum_driver_types::ExecuteTransactionRequestType;

// Build a Move call transaction
let tx = client
    .transaction_builder()
    .move_call(
        sender,
        package_id,
        "module_name",
        "function_name",
        vec![],                  // type arguments
        vec![arg1, arg2],        // call arguments
        None,                    // gas object (auto-select if None)
        gas_budget,
        None,                    // gas price
    )
    .await?;

// Sign and execute
let signature = keystore.sign_secure(&sender, &tx, Intent::sui_transaction())?;
let response = client
    .quorum_driver_api()
    .execute_transaction_block(
        Transaction::from_data(tx, vec![signature]),
        SuiTransactionBlockResponseOptions::full_content(),
        Some(ExecuteTransactionRequestType::WaitForLocalExecution),
    )
    .await?;
```

### Querying Events

```rust
use sui_sdk::rpc_types::EventFilter;

// Subscribe to events from a specific package
let mut event_stream = client
    .event_api()
    .subscribe_event(EventFilter::Package(package_id))
    .await?;

while let Some(event) = event_stream.next().await {
    match event {
        Ok(e) => println!("Event: {:?}", e),
        Err(e) => eprintln!("Error: {:?}", e),
    }
}
```

### Querying Balances

```rust
let balance = client
    .coin_read_api()
    .get_balance(address, None) // None = SUI native token
    .await?;

println!("Balance: {} MIST", balance.total_balance);
println!("Balance: {} SUI", balance.total_balance as f64 / 1_000_000_000.0);
```

## Alternative: JSON-RPC with reqwest

For lightweight integrations that don't need the full SDK, call the Sui JSON-RPC directly:

```rust
use reqwest::Client;
use serde_json::json;

let client = Client::new();
let response = client
    .post("https://fullnode.testnet.sui.io:443")
    .json(&json!({
        "jsonrpc": "2.0",
        "id": 1,
        "method": "sui_getObject",
        "params": [object_id, { "showContent": true }]
    }))
    .send()
    .await?;
```

This is the approach used in the [`rust-api/`](../../rust-api/) gRPC server for portability and minimal dependencies.

## The Course gRPC API

The [`rust-api/`](../../rust-api/) directory contains a complete, working gRPC server that demonstrates these patterns. It wraps Sui JSON-RPC calls behind a typed protobuf service with endpoints for:

| RPC | Description |
|-----|-------------|
| `HealthCheck` | Liveness probe |
| `GetObject` | Fetch an on-chain object by ID |
| `GetBalance` | Query SUI balance for an address |
| `DryRunMoveCall` | Simulate a Move function call |
| `GetEvents` | Query transaction events |

See [`rust-api/README.md`](../../rust-api/README.md) for setup and usage.

## References

- [Sui Rust SDK](https://github.com/MystenLabs/sui/tree/main/crates/sui-sdk)
- [Sui JSON-RPC Reference](https://docs.sui.io/references/sui-api)
- [Aptos Rust SDK](https://github.com/aptos-labs/aptos-core/tree/main/sdk)
- [Sui TypeScript SDK](https://sdk.mystenlabs.com/typescript) (alternative for frontend integrations)

---

← [Module 10 — Deployment & Upgrades](../10-deployment-upgrades/) · [Module 12 — CI & Production →](../12-ci-production/)
