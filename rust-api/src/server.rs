//! gRPC server implementation.
//!
//! Each RPC handler delegates to [`SuiClient`] for the JSON-RPC call and
//! maps the response into the generated proto types.

use tonic::{Request, Response, Status};
use tracing::{info, warn};

use crate::sui_client::SuiClient;

pub mod pb {
    tonic::include_proto!("move_service");
}

use pb::move_service_server::MoveService;
use pb::*;

pub struct MoveServiceImpl {
    sui: SuiClient,
}

impl MoveServiceImpl {
    pub fn new(sui: SuiClient) -> Self {
        Self { sui }
    }
}

#[tonic::async_trait]
impl MoveService for MoveServiceImpl {
    // ------------------------------------------------------------------
    // HealthCheck
    // ------------------------------------------------------------------

    async fn health_check(
        &self,
        _req: Request<HealthCheckRequest>,
    ) -> Result<Response<HealthCheckResponse>, Status> {
        let version = self
            .sui
            .get_version()
            .await
            .map_err(|e| Status::internal(format!("failed to reach Sui node: {e}")))?;

        info!(version = %version, "health check ok");

        Ok(Response::new(HealthCheckResponse {
            ok: true,
            sui_node_version: version,
        }))
    }

    // ------------------------------------------------------------------
    // GetObject
    // ------------------------------------------------------------------

    async fn get_object(
        &self,
        req: Request<GetObjectRequest>,
    ) -> Result<Response<GetObjectResponse>, Status> {
        let object_id = &req.get_ref().object_id;
        if object_id.is_empty() {
            return Err(Status::invalid_argument("object_id is required"));
        }

        let result = self
            .sui
            .get_object(object_id)
            .await
            .map_err(|e| Status::internal(format!("sui_getObject failed: {e}")))?;

        let data = result
            .get("data")
            .ok_or_else(|| Status::not_found("object not found"))?;

        let object_type = data
            .get("type")
            .and_then(|v| v.as_str())
            .unwrap_or("unknown")
            .to_string();

        let owner = data.get("owner").map(|v| v.to_string()).unwrap_or_default();

        let content_json = data
            .get("content")
            .map(|v| v.to_string())
            .unwrap_or_else(|| "{}".to_string());

        Ok(Response::new(GetObjectResponse {
            object_id: object_id.clone(),
            object_type,
            owner,
            content_json,
        }))
    }

    // ------------------------------------------------------------------
    // GetBalance
    // ------------------------------------------------------------------

    async fn get_balance(
        &self,
        req: Request<GetBalanceRequest>,
    ) -> Result<Response<GetBalanceResponse>, Status> {
        let address = &req.get_ref().address;
        if address.is_empty() {
            return Err(Status::invalid_argument("address is required"));
        }

        let result = self
            .sui
            .get_balance(address)
            .await
            .map_err(|e| Status::internal(format!("suix_getBalance failed: {e}")))?;

        let total_balance_mist: u64 = result
            .get("totalBalance")
            .and_then(|v| v.as_str())
            .and_then(|s| s.parse().ok())
            .unwrap_or(0);

        let coin_object_count: u32 = result
            .get("coinObjectCount")
            .and_then(|v| v.as_u64())
            .unwrap_or(0) as u32;

        Ok(Response::new(GetBalanceResponse {
            total_balance_mist,
            coin_object_count,
        }))
    }

    // ------------------------------------------------------------------
    // DryRunMoveCall
    // ------------------------------------------------------------------

    async fn dry_run_move_call(
        &self,
        req: Request<DryRunMoveCallRequest>,
    ) -> Result<Response<DryRunMoveCallResponse>, Status> {
        let r = req.get_ref();

        if r.package_id.is_empty() || r.module_name.is_empty() || r.function_name.is_empty() {
            return Err(Status::invalid_argument(
                "package_id, module_name, and function_name are required",
            ));
        }

        let result = self
            .sui
            .dry_run_move_call(
                &r.sender,
                &r.package_id,
                &r.module_name,
                &r.function_name,
                &r.type_arguments,
                &r.arguments,
                r.gas_budget,
            )
            .await;

        match result {
            Ok(val) => {
                let status = val
                    .get("effects")
                    .and_then(|e| e.get("status"))
                    .and_then(|s| s.get("status"))
                    .and_then(|s| s.as_str())
                    .unwrap_or("unknown")
                    .to_string();

                let gas_used = val
                    .get("effects")
                    .and_then(|e| e.get("gasUsed"))
                    .and_then(|g| g.get("computationCost"))
                    .and_then(|c| c.as_str())
                    .and_then(|s| s.parse().ok())
                    .unwrap_or(0u64);

                let success = status == "success";

                Ok(Response::new(DryRunMoveCallResponse {
                    success,
                    status,
                    gas_used,
                    effects_json: val.to_string(),
                }))
            }
            Err(e) => {
                warn!(error = %e, "dry run failed");
                Ok(Response::new(DryRunMoveCallResponse {
                    success: false,
                    status: format!("error: {e}"),
                    gas_used: 0,
                    effects_json: "{}".to_string(),
                }))
            }
        }
    }

    // ------------------------------------------------------------------
    // GetEvents
    // ------------------------------------------------------------------

    async fn get_events(
        &self,
        req: Request<GetEventsRequest>,
    ) -> Result<Response<GetEventsResponse>, Status> {
        let digest = &req.get_ref().transaction_digest;
        if digest.is_empty() {
            return Err(Status::invalid_argument("transaction_digest is required"));
        }

        let result = self
            .sui
            .get_events(digest)
            .await
            .map_err(|e| Status::internal(format!("sui_getEvents failed: {e}")))?;

        let events: Vec<EventInfo> = match result.as_array() {
            Some(arr) => arr
                .iter()
                .map(|e| EventInfo {
                    event_type: e
                        .get("type")
                        .and_then(|v| v.as_str())
                        .unwrap_or("unknown")
                        .to_string(),
                    data_json: e
                        .get("parsedJson")
                        .map(|v| v.to_string())
                        .unwrap_or_else(|| "{}".to_string()),
                    sender: e
                        .get("sender")
                        .and_then(|v| v.as_str())
                        .unwrap_or("")
                        .to_string(),
                })
                .collect(),
            None => vec![],
        };

        Ok(Response::new(GetEventsResponse { events }))
    }
}
