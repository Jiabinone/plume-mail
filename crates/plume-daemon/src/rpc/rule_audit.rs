#![forbid(unsafe_code)]

use super::{map_store_err, ok_serialized, parse_params};
use crate::DaemonState;
use plume_protocol::{
    ERR_INVALID_PARAMS, RpcResponse, RuleAuditLogClearParams, RuleAuditLogClearResult,
    RuleAuditLogListParams,
};
use serde_json::Value;
use std::sync::Arc;

pub(super) async fn handle_rules_audit_log(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: RuleAuditLogListParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    match state
        .store
        .list_rule_execution_logs(p.rule_id, p.account_id, p.limit)
        .await
    {
        Ok(entries) => ok_serialized(id, entries),
        Err(e) => map_store_err(id, e),
    }
}

pub(super) async fn handle_rules_hit_stats(state: &Arc<DaemonState>, id: String) -> RpcResponse {
    match state.store.list_rule_hit_stats().await {
        Ok(stats) => ok_serialized(id, stats),
        Err(e) => map_store_err(&id, e),
    }
}

pub(super) async fn handle_rules_clear_audit_log(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: RuleAuditLogClearParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    match state
        .store
        .clear_rule_execution_logs(p.rule_id, p.older_than_days, now_ts)
        .await
    {
        Ok(deleted_count) => ok_serialized(id, RuleAuditLogClearResult { deleted_count }),
        Err(e) => map_store_err(id, e),
    }
}
