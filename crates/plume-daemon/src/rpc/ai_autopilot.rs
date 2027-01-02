#![forbid(unsafe_code)]

use std::sync::Arc;

use plume_protocol::{AiAutopilotRunNowParams, ERR_INVALID_PARAMS, RpcResponse};
use serde_json::Value;

use super::{ok_serialized, parse_params};
use crate::DaemonState;

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "ai.autopilot_status" => {
            let result = crate::ai_autopilot::get_autopilot_status(state).await;
            ok_serialized(id, result)
        }
        "ai.autopilot_dry_run" => {
            let result = crate::ai_autopilot::dry_run_autopilot(state).await;
            ok_serialized(id, result)
        }
        "ai.autopilot_run_now" => {
            let p: AiAutopilotRunNowParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match crate::ai_autopilot::run_autopilot_now(state, p.max_items).await {
                Ok(result) => ok_serialized(id, result),
                Err(err) => RpcResponse::err(id, ERR_INVALID_PARAMS, err),
            }
        }
        "ai.autopilot_reset_log" => {
            let result = crate::ai_autopilot::reset_autopilot_log(state).await;
            ok_serialized(id, result)
        }
        _ => unreachable!("unexpected rpc method routed to ai_autopilot: {method}"),
    }
}
