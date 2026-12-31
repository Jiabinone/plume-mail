use super::{emit_counts, map_store_err, ok_serialized, parse_params};
use crate::DaemonState;
use plume_protocol::{
    ERR_INVALID_PARAMS, RpcResponse, ScreenerDecideParams, ScreenerDecideResult,
    ScreenerListDecisionsResult, ScreenerListParams, ScreenerListPendingResult,
    ScreenerResetParams, ScreenerResetResult,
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
        "screener.list_pending" => handle_list_pending(state, id, params).await,
        "screener.list_decisions" => handle_list_decisions(state, id, params).await,
        "screener.decide" => handle_decide(state, &id, params).await,
        "screener.reset" => handle_reset(state, &id, params).await,
        _ => RpcResponse::err(id, ERR_INVALID_PARAMS, format!("unknown method: {method}")),
    }
}

async fn handle_list_pending(state: &Arc<DaemonState>, id: String, params: Value) -> RpcResponse {
    let p: ScreenerListParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let candidates = match state.store.list_pending_screener_candidates(p.limit).await {
        Ok(v) => v,
        Err(e) => return map_store_err(&id, e),
    };
    let summary = match state.store.screener_summary().await {
        Ok(v) => v,
        Err(e) => return map_store_err(&id, e),
    };
    ok_serialized(
        id,
        ScreenerListPendingResult {
            candidates,
            summary,
        },
    )
}

async fn handle_list_decisions(state: &Arc<DaemonState>, id: String, params: Value) -> RpcResponse {
    let p: ScreenerListParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let decisions = match state.store.list_screener_decisions(p.limit).await {
        Ok(v) => v,
        Err(e) => return map_store_err(&id, e),
    };
    let summary = match state.store.screener_summary().await {
        Ok(v) => v,
        Err(e) => return map_store_err(&id, e),
    };
    ok_serialized(id, ScreenerListDecisionsResult { decisions, summary })
}

async fn handle_decide(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: ScreenerDecideParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    match state
        .store
        .apply_screener_decision(p.sender_address, p.display_name, p.decision, Some(now))
        .await
    {
        Ok(res) => {
            if res.affected_messages > 0 {
                emit_counts(state).await;
            }
            ok_serialized(
                id,
                ScreenerDecideResult {
                    record: res.record,
                    affected_messages: res.affected_messages,
                    summary: res.summary,
                },
            )
        }
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_reset(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: ScreenerResetParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    match state.store.reset_screener_decision(p.sender_address).await {
        Ok((removed, summary)) => ok_serialized(id, ScreenerResetResult { removed, summary }),
        Err(e) => map_store_err(id, e),
    }
}
