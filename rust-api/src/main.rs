mod config;
mod server;
mod sui_client;

use anyhow::Result;
use tonic::transport::Server;
use tracing::info;

use config::Config;
use server::pb::move_service_server::MoveServiceServer;
use server::MoveServiceImpl;
use sui_client::SuiClient;

#[tokio::main]
async fn main() -> Result<()> {
    // Load .env if present (ignored in CI / production).
    let _ = dotenvy::dotenv();

    // Initialize structured logging.
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| "move_course_api=info,tower_http=info".into()),
        )
        .init();

    let cfg = Config::from_env();
    info!(listen = %cfg.listen_addr, rpc = %cfg.sui_rpc_url, "starting gRPC server");

    let sui = SuiClient::new(&cfg.sui_rpc_url);
    let service = MoveServiceImpl::new(sui);

    let addr = cfg.listen_addr.parse()?;

    Server::builder()
        .add_service(MoveServiceServer::new(service))
        .serve(addr)
        .await?;

    Ok(())
}
