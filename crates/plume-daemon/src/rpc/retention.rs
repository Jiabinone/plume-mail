#![forbid(unsafe_code)]

use super::{emit_counts, map_store_err, ok_serialized, parse_params};
use crate::DaemonState;
use plume_protocol::{
    ERR_INVALID_PARAMS, RetentionDeleteResult, RetentionListResult, RetentionPolicyIdParams,
    RetentionPolicyUpsertParams, RetentionPreviewParams, RpcResponse,
};
use serde_json::Value;
use std::sync::Arc;

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "retention.list" => handle_list(state, id).await,
        "retention.upsert" => handle_upsert(state, &id, params).await,
        "retention.delete" => handle_delete(state, &id, params).await,
        "retention.preview" => handle_preview(state, &id, params).await,
        "retention.run" => handle_run(state, &id, params).await,
        _ => RpcResponse::err(id, ERR_INVALID_PARAMS, format!("unknown method: {method}")),
    }
}

async fn handle_list(state: &Arc<DaemonState>, id: String) -> RpcResponse {
    match state.store.list_retention_policies().await {
        Ok(policies) => ok_serialized(id, RetentionListResult { policies }),
        Err(e) => map_store_err(&id, e),
    }
}

async fn handle_upsert(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: RetentionPolicyUpsertParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    match state.store.upsert_retention_policy(p.policy).await {
        Ok(saved) => ok_serialized(id, saved),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_delete(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: RetentionPolicyIdParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    match state.store.delete_retention_policy(p.policy_id).await {
        Ok(deleted) => ok_serialized(id, RetentionDeleteResult { deleted }),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_preview(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: RetentionPreviewParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    match state
        .store
        .preview_retention_policy(p.policy_id, now, p.sample_limit)
        .await
    {
        Ok(preview) => ok_serialized(id, preview),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_run(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: RetentionPolicyIdParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    match state.store.execute_retention_policy(p.policy_id, now).await {
        Ok(result) => {
            if result.affected_count > 0 {
                emit_counts(state).await;
            }
            ok_serialized(id, result)
        }
        Err(e) => map_store_err(id, e),
    }
}
