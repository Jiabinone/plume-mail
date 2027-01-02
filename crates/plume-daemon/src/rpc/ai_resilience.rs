use std::sync::Arc;

use plume_ai::{AiClient, AiResilienceSnapshot, CircuitState, reset_circuit, resilience_snapshot};
use plume_core::{AiBackend, AiConfig, AiTestResult, OpenAiProtocol, SecretValue};
use plume_protocol::{
    AiResetCircuitResult, AiResilienceEventDto, AiResilienceStatusResult, AiTestFallbackParams,
    ERR_INTERNAL, ERR_INVALID_PARAMS, RpcResponse,
};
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
        "ai.resilience_status" => handle_resilience_status(state, id).await,
        "ai.test_fallback" => handle_test_fallback(state, &id, params).await,
        "ai.reset_circuit" => handle_reset_circuit(state, id).await,
        _ => unreachable!("unexpected rpc method routed to ai_resilience: {method}"),
    }
}

pub(super) fn resolve_fallback_api_key(
    state: &Arc<DaemonState>,
    config: &AiConfig,
) -> Option<SecretValue> {
    config
        .fallback
        .api_key_vault_id
        .as_deref()
        .and_then(|k| state.vault.get(k).ok())
}

async fn resolve_draft_fallback_api_key(
    state: &Arc<DaemonState>,
    draft_config: &AiConfig,
    draft_plaintext: Option<String>,
) -> Option<SecretValue> {
    if let Some(plain) = draft_plaintext.filter(|s| !s.trim().is_empty()) {
        return Some(SecretValue::new(plain));
    }
    if let Some(vault_id) = draft_config.fallback.api_key_vault_id.as_deref()
        && let Ok(secret) = state.vault.get(vault_id)
    {
        return Some(secret);
    }
    if let Ok(saved) = state.store.get_settings().await
        && let Some(vault_id) = saved.ai.fallback.api_key_vault_id.as_deref()
        && let Ok(secret) = state.vault.get(vault_id)
    {
        return Some(secret);
    }
    None
}

async fn handle_resilience_status(state: &Arc<DaemonState>, id: String) -> RpcResponse {
    let settings = state.store.get_settings().await.unwrap_or_default();
    let snapshot = resilience_snapshot(&settings.ai);
    let has_live_activity = snapshot.total_retries > 0
        || snapshot.total_failovers > 0
        || snapshot.total_primary_failures > 0
        || !snapshot.recent_events.is_empty();

    let result = if !has_live_activity && state.config.demo_mode {
        build_demo_status(&settings.ai)
    } else {
        map_snapshot(snapshot, false)
    };
    ok_serialized(id, result)
}

async fn handle_test_fallback(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiTestFallbackParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };

    if !p.config.fallback.has_valid_target() {
        return ok_serialized(
            id,
            AiTestResult {
                ok: false,
                message: "Fallback provider is not configured. Provide a Base URL + Model or select a local CLI preset.".to_owned(),
                protocol_used: None,
                latency_ms: 0,
            },
        );
    }

    if state.config.demo_mode && !p.config.enabled {
        let proto = match p.config.fallback.backend {
            AiBackend::Cli => "cli|fallback",
            AiBackend::Api => match p.config.fallback.api_protocol {
                OpenAiProtocol::Responses => "responses|fallback",
                OpenAiProtocol::ChatCompletions => "chat_completions|fallback",
                OpenAiProtocol::Auto => "responses|fallback",
            },
        };
        let target = p.config.fallback.target_label();
        let latency_ms = 148;
        return ok_serialized(
            id,
            AiTestResult {
                ok: true,
                message: format!("OK (demo probe · {proto} · {target}, {latency_ms} ms)"),
                protocol_used: Some(proto.to_owned()),
                latency_ms,
            },
        );
    }

    let fb_key = resolve_draft_fallback_api_key(state, &p.config, p.fallback_api_key_plaintext).await;
    let fb_config = p.config.fallback.to_ai_config(&p.config);
    let client = match AiClient::new(fb_config, fb_key) {
        Ok(c) => c.with_fallback_role(true),
        Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
    };
    let mut result = client.test_connection().await;
    if let Some(proto) = result.protocol_used.as_mut()
        && !proto.ends_with("|fallback")
    {
        proto.push_str("|fallback");
    }
    ok_serialized(id, result)
}

async fn handle_reset_circuit(state: &Arc<DaemonState>, id: String) -> RpcResponse {
    reset_circuit();
    let settings = state.store.get_settings().await.unwrap_or_default();
    let status = map_snapshot(resilience_snapshot(&settings.ai), false);
    ok_serialized(id, AiResetCircuitResult { reset: true, status })
}

fn circuit_state_str(state: CircuitState) -> &'static str {
    match state {
        CircuitState::Closed => "closed",
        CircuitState::Open => "open",
        CircuitState::HalfOpen => "half_open",
    }
}

fn map_snapshot(snap: AiResilienceSnapshot, is_demo_seeded: bool) -> AiResilienceStatusResult {
    AiResilienceStatusResult {
        circuit_state: circuit_state_str(snap.circuit_state).to_owned(),
        consecutive_failures: snap.consecutive_failures,
        failure_threshold: snap.failure_threshold,
        cooldown_secs: snap.cooldown_secs,
        cooldown_remaining_secs: snap.cooldown_remaining_secs,
        max_retries: snap.max_retries,
        total_retries: snap.total_retries,
        total_failovers: snap.total_failovers,
        total_primary_failures: snap.total_primary_failures,
        fallback_enabled: snap.fallback_enabled,
        fallback_configured: snap.fallback_configured,
        fallback_target: snap.fallback_target,
        last_error: snap.last_error,
        last_failover_ts: snap.last_failover_ts,
        recent_events: snap
            .recent_events
            .into_iter()
            .map(|ev| AiResilienceEventDto {
                id: ev.id,
                timestamp_ts: ev.timestamp_ts,
                kind: ev.kind,
                target: ev.target,
                detail: ev.detail,
                latency_ms: ev.latency_ms,
            })
            .collect(),
        is_demo_seeded,
    }
}

fn build_demo_status(ai: &AiConfig) -> AiResilienceStatusResult {
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let fallback_target = if ai.fallback.has_valid_target() {
        ai.fallback.target_label()
    } else {
        "qwen2.5:14b (ollama)".to_owned()
    };
    AiResilienceStatusResult {
        circuit_state: "closed".to_owned(),
        consecutive_failures: 0,
        failure_threshold: ai.fallback.effective_threshold(),
        cooldown_secs: ai.fallback.effective_cooldown_secs(),
        cooldown_remaining_secs: 0,
        max_retries: ai.fallback.effective_max_retries(),
        total_retries: 4,
        total_failovers: 2,
        total_primary_failures: 3,
        fallback_enabled: ai.fallback.enabled,
        fallback_configured: ai.fallback.is_configured(),
        fallback_target: fallback_target.clone(),
        last_error: Some("HTTP 429 rate limit exceeded on primary gateway (recovered)".to_owned()),
        last_failover_ts: Some(now.saturating_sub(420)),
        recent_events: vec![
            AiResilienceEventDto {
                id: "demo-resilience-1".to_owned(),
                timestamp_ts: now.saturating_sub(180),
                kind: "primary_recovered".to_owned(),
                target: if ai.model.trim().is_empty() {
                    "gpt-4.1-mini".to_owned()
                } else {
                    ai.model.trim().to_owned()
                },
                detail: "Primary endpoint passed half-open probe; circuit closed".to_owned(),
                latency_ms: 412,
            },
            AiResilienceEventDto {
                id: "demo-resilience-2".to_owned(),
                timestamp_ts: now.saturating_sub(420),
                kind: "failover".to_owned(),
                target: fallback_target,
                detail: "Routed translation burst via secondary fallback (responses|fallback)".to_owned(),
                latency_ms: 536,
            },
            AiResilienceEventDto {
                id: "demo-resilience-3".to_owned(),
                timestamp_ts: now.saturating_sub(424),
                kind: "retry".to_owned(),
                target: if ai.model.trim().is_empty() {
                    "gpt-4.1-mini".to_owned()
                } else {
                    ai.model.trim().to_owned()
                },
                detail: "Retry 1/1 after 390ms: HTTP 429 Too Many Requests".to_owned(),
                latency_ms: 390,
            },
        ],
        is_demo_seeded: true,
    }
}
