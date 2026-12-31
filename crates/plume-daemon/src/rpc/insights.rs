#![forbid(unsafe_code)]

use super::{map_store_err, ok_serialized, parse_params};
use crate::DaemonState;
use plume_core::{DEFAULT_INSIGHTS_WINDOW_DAYS, clamp_insights_days};
use plume_protocol::{ERR_INVALID_PARAMS, InboxInsightsParams, RpcResponse};
use serde_json::Value;
use std::sync::Arc;

pub(super) async fn handle_inbox_insights(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: InboxInsightsParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let window_days = clamp_insights_days(p.window_days.unwrap_or(DEFAULT_INSIGHTS_WINDOW_DAYS));
    match state
        .store
        .get_inbox_insights(window_days, p.account_id)
        .await
    {
        Ok(report) => ok_serialized(id, report),
        Err(e) => map_store_err(id, e),
    }
}
