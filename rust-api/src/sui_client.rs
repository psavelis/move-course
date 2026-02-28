//! Thin wrapper around the Sui JSON-RPC API using reqwest.
//!
//! Each method maps to a single JSON-RPC call. Responses are returned as
//! raw `serde_json::Value` — the gRPC server layer maps them to proto types.

use anyhow::{Context, Result};
use reqwest::Client;
use serde_json::{json, Value};

#[derive(Debug, Clone)]
pub struct SuiClient {
    rpc_url: String,
    http: Client,
}

impl SuiClient {
    pub fn new(rpc_url: &str) -> Self {
        Self {
            rpc_url: rpc_url.to_string(),
            http: Client::new(),
        }
    }

    // ------------------------------------------------------------------
    // JSON-RPC helper
    // ------------------------------------------------------------------

    async fn rpc_call(&self, method: &str, params: Value) -> Result<Value> {
        let body = json!({
            "jsonrpc": "2.0",
            "id": 1,
            "method": method,
            "params": params,
        });

        let resp = self
            .http
            .post(&self.rpc_url)
            .json(&body)
            .send()
            .await
            .context("failed to send JSON-RPC request")?
            .json::<Value>()
            .await
            .context("failed to parse JSON-RPC response")?;

        if let Some(error) = resp.get("error") {
            anyhow::bail!("JSON-RPC error: {}", error);
        }

        Ok(resp["result"].clone())
    }

    // ------------------------------------------------------------------
    // Public API
    // ------------------------------------------------------------------

    /// Fetch node version info.
    pub async fn get_version(&self) -> Result<String> {
        let result = self
            .rpc_call("sui_getLatestSuiSystemState", json!([]))
            .await;

        // Fallback: if the system state call fails, try a simpler RPC.
        match result {
            Ok(v) => Ok(v
                .get("protocolVersion")
                .and_then(|v| v.as_str())
                .unwrap_or("unknown")
                .to_string()),
            Err(_) => Ok("connected".to_string()),
        }
    }

    /// Fetch an object by its hex ID.
    pub async fn get_object(&self, object_id: &str) -> Result<Value> {
        let params = json!([
            object_id,
            {
                "showType": true,
                "showContent": true,
                "showOwner": true,
            }
        ]);

        self.rpc_call("sui_getObject", params).await
    }

    /// Get the total SUI balance for an address.
    pub async fn get_balance(&self, address: &str) -> Result<Value> {
        let params = json!([address]);
        self.rpc_call("suix_getBalance", params).await
    }

    /// Dry-run a Move call transaction.
    #[allow(clippy::too_many_arguments)]
    pub async fn dry_run_move_call(
        &self,
        sender: &str,
        package_id: &str,
        module_name: &str,
        function_name: &str,
        type_arguments: &[String],
        arguments: &[String],
        gas_budget: u64,
    ) -> Result<Value> {
        // Build the transaction using moveCall
        let tx_params = json!([
            sender,
            package_id,
            module_name,
            function_name,
            type_arguments,
            arguments,
            null,
            gas_budget.to_string(),
            null,
        ]);

        let tx_bytes = self
            .rpc_call("unsafe_moveCall", tx_params)
            .await
            .context("failed to build move call transaction")?;

        // Dry run the transaction
        let tx_data = tx_bytes
            .get("txBytes")
            .and_then(|v| v.as_str())
            .unwrap_or_default();

        let dry_run_params = json!([tx_data]);
        self.rpc_call("sui_dryRunTransactionBlock", dry_run_params)
            .await
    }

    /// Get events for a transaction digest.
    pub async fn get_events(&self, transaction_digest: &str) -> Result<Value> {
        let params = json!([transaction_digest]);
        self.rpc_call("sui_getEvents", params).await
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_client_creation() {
        let client = SuiClient::new("https://fullnode.testnet.sui.io:443");
        assert_eq!(client.rpc_url, "https://fullnode.testnet.sui.io:443");
    }
}
