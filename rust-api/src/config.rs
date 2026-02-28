/// Application configuration loaded from environment variables.
///
/// Set values in a `.env` file at the repository root or export them directly.

#[derive(Debug, Clone)]
pub struct Config {
    /// gRPC server listen address (default: `[::1]:50051`).
    pub listen_addr: String,

    /// Sui JSON-RPC endpoint (default: `https://fullnode.testnet.sui.io:443`).
    pub sui_rpc_url: String,
}

impl Config {
    /// Load configuration from environment, falling back to defaults.
    pub fn from_env() -> Self {
        Self {
            listen_addr: std::env::var("LISTEN_ADDR").unwrap_or_else(|_| "[::1]:50051".to_string()),
            sui_rpc_url: std::env::var("SUI_RPC_URL")
                .unwrap_or_else(|_| "https://fullnode.testnet.sui.io:443".to_string()),
        }
    }
}
