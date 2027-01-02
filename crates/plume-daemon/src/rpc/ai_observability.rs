use std::sync::Arc;

use plume_ai::{AiTelemetryEntry, all_telemetry_entries, clear_ai_telemetry};
use plume_core::AiScenario;
use plume_protocol::{
    AiTelemetryClearResult, AiTelemetryRecord, AiTelemetryScenarioStat, AiTelemetrySummaryParams,
    AiTelemetrySummaryResult, ERR_INVALID_PARAMS, RpcResponse,
};
use serde_json::Value;

use super::{ok_serialized, parse_params};
use crate::DaemonState;

const DEFAULT_RECENT_LIMIT: usize = 50;
const MAX_RECENT_LIMIT: usize = 120;

pub(super) async fn handle_ai_telemetry_summary(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiTelemetrySummaryParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let limit = p
        .limit
        .unwrap_or(DEFAULT_RECENT_LIMIT)
        .clamp(1, MAX_RECENT_LIMIT);

    let live_entries = all_telemetry_entries();
    let (entries, is_demo_seeded) = if live_entries.is_empty() && state.config.demo_mode {
        (demo_seeded_entries(), true)
    } else {
        (live_entries, false)
    };

    let summary = build_summary(&entries, limit, is_demo_seeded);
    ok_serialized(id, summary)
}

pub(super) async fn handle_ai_telemetry_clear(
    state: &Arc<DaemonState>,
    id: String,
) -> RpcResponse {
    let mem_cleared = clear_ai_telemetry();
    let db_cleared = if state.config.demo_mode {
        0
    } else {
        match state.store.clear_ai_telemetry_traces().await {
            Ok(count) => count,
            Err(err) => {
                tracing::warn!(error = %err, "failed to clear persisted AI telemetry traces");
                0
            }
        }
    };
    let cleared = mem_cleared.max(db_cleared);
    ok_serialized(id, AiTelemetryClearResult { cleared })
}

fn build_summary(
    entries: &[AiTelemetryEntry],
    limit: usize,
    is_demo_seeded: bool,
) -> AiTelemetrySummaryResult {
    let total_calls = entries.len() as u64;
    let mut success_calls: u64 = 0;
    let mut error_calls: u64 = 0;
    let mut responses_calls: u64 = 0;
    let mut chat_completions_calls: u64 = 0;
    let mut cli_calls: u64 = 0;
    let mut total_input_tokens: u64 = 0;
    let mut total_output_tokens: u64 = 0;
    let mut total_reasoning_tokens: u64 = 0;
    let mut total_latency_ms: u64 = 0;
    let mut latencies: Vec<u64> = Vec::with_capacity(entries.len());

    for entry in entries {
        if entry.ok {
            success_calls += 1;
        } else {
            error_calls += 1;
        }
        let proto = entry.protocol.as_str();
        if proto.starts_with("responses") {
            responses_calls += 1;
        } else if proto.starts_with("chat_completions") {
            chat_completions_calls += 1;
        } else if proto.starts_with("cli") || proto.starts_with("acp") {
            cli_calls += 1;
        }
        total_input_tokens = total_input_tokens.saturating_add(entry.input_tokens.unwrap_or(0));
        total_output_tokens = total_output_tokens.saturating_add(entry.output_tokens.unwrap_or(0));
        total_reasoning_tokens =
            total_reasoning_tokens.saturating_add(entry.reasoning_tokens.unwrap_or(0));
        total_latency_ms = total_latency_ms.saturating_add(entry.latency_ms);
        latencies.push(entry.latency_ms);
    }

    let avg_latency_ms = total_latency_ms.checked_div(total_calls).unwrap_or(0);
    let p95_latency_ms = compute_p95(&mut latencies);

    let ordered_scenarios = [
        AiScenario::Translation,
        AiScenario::Analysis,
        AiScenario::Compose,
        AiScenario::Triage,
        AiScenario::General,
    ];
    let mut by_scenario = Vec::new();
    for scenario in ordered_scenarios {
        let mut calls: u64 = 0;
        let mut ok_count: u64 = 0;
        let mut tokens: u64 = 0;
        let mut lat_sum: u64 = 0;
        for entry in entries.iter().filter(|e| e.scenario == scenario) {
            calls += 1;
            if entry.ok {
                ok_count += 1;
            }
            tokens = tokens
                .saturating_add(entry.input_tokens.unwrap_or(0))
                .saturating_add(entry.output_tokens.unwrap_or(0));
            lat_sum = lat_sum.saturating_add(entry.latency_ms);
        }
        if calls > 0 {
            by_scenario.push(AiTelemetryScenarioStat {
                scenario,
                calls,
                success_calls: ok_count,
                total_tokens: tokens,
                avg_latency_ms: lat_sum / calls,
            });
        }
    }

    let recent_records = entries
        .iter()
        .take(limit)
        .map(record_from_entry)
        .collect();

    AiTelemetrySummaryResult {
        total_calls,
        success_calls,
        error_calls,
        responses_calls,
        chat_completions_calls,
        cli_calls,
        total_input_tokens,
        total_output_tokens,
        total_reasoning_tokens,
        avg_latency_ms,
        p95_latency_ms,
        by_scenario,
        recent_records,
        is_demo_seeded,
    }
}

fn compute_p95(latencies: &mut [u64]) -> u64 {
    if latencies.is_empty() {
        return 0;
    }
    latencies.sort_unstable();
    let idx = ((latencies.len() * 95).div_ceil(100)).saturating_sub(1);
    latencies[idx.min(latencies.len() - 1)]
}

fn record_from_entry(entry: &AiTelemetryEntry) -> AiTelemetryRecord {
    AiTelemetryRecord {
        id: entry.id.clone(),
        timestamp_ts: entry.timestamp_ts,
        scenario: entry.scenario,
        model: entry.model.clone(),
        protocol: entry.protocol.clone(),
        sse_fallback: entry.sse_fallback,
        reasoning_chunks: entry.reasoning_chunks,
        latency_ms: entry.latency_ms,
        input_tokens: entry.input_tokens,
        output_tokens: entry.output_tokens,
        reasoning_tokens: entry.reasoning_tokens,
        ok: entry.ok,
        error_summary: entry.error_summary.clone(),
    }
}

fn demo_seeded_entries() -> Vec<AiTelemetryEntry> {
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    vec![
        AiTelemetryEntry {
            id: "demo-trace-01".to_owned(),
            timestamp_ts: now - 42,
            scenario: AiScenario::Translation,
            model: "deepseek-v4.1-flash".to_owned(),
            protocol: "responses_stream".to_owned(),
            sse_fallback: false,
            reasoning_chunks: 4,
            latency_ms: 840,
            input_tokens: Some(1_120),
            output_tokens: Some(680),
            reasoning_tokens: Some(140),
            ok: true,
            error_summary: None,
        },
        AiTelemetryEntry {
            id: "demo-trace-02".to_owned(),
            timestamp_ts: now - 185,
            scenario: AiScenario::Analysis,
            model: "o4-mini".to_owned(),
            protocol: "responses_stream".to_owned(),
            sse_fallback: false,
            reasoning_chunks: 18,
            latency_ms: 2_310,
            input_tokens: Some(2_460),
            output_tokens: Some(920),
            reasoning_tokens: Some(540),
            ok: true,
            error_summary: None,
        },
        AiTelemetryEntry {
            id: "demo-trace-03".to_owned(),
            timestamp_ts: now - 410,
            scenario: AiScenario::Compose,
            model: "gpt-4o".to_owned(),
            protocol: "responses_stream".to_owned(),
            sse_fallback: false,
            reasoning_chunks: 0,
            latency_ms: 1_240,
            input_tokens: Some(1_380),
            output_tokens: Some(510),
            reasoning_tokens: None,
            ok: true,
            error_summary: None,
        },
        AiTelemetryEntry {
            id: "demo-trace-04".to_owned(),
            timestamp_ts: now - 760,
            scenario: AiScenario::Triage,
            model: "gpt-4o-mini".to_owned(),
            protocol: "responses".to_owned(),
            sse_fallback: true,
            reasoning_chunks: 0,
            latency_ms: 520,
            input_tokens: Some(640),
            output_tokens: Some(145),
            reasoning_tokens: None,
            ok: true,
            error_summary: None,
        },
        AiTelemetryEntry {
            id: "demo-trace-05".to_owned(),
            timestamp_ts: now - 1_290,
            scenario: AiScenario::Translation,
            model: "gpt-4o-mini".to_owned(),
            protocol: "chat_completions_stream".to_owned(),
            sse_fallback: false,
            reasoning_chunks: 0,
            latency_ms: 910,
            input_tokens: Some(980),
            output_tokens: Some(610),
            reasoning_tokens: None,
            ok: true,
            error_summary: None,
        },
        AiTelemetryEntry {
            id: "demo-trace-06".to_owned(),
            timestamp_ts: now - 2_140,
            scenario: AiScenario::Analysis,
            model: "o4-mini".to_owned(),
            protocol: "responses".to_owned(),
            sse_fallback: false,
            reasoning_chunks: 2,
            latency_ms: 3_480,
            input_tokens: Some(1_890),
            output_tokens: None,
            reasoning_tokens: Some(96),
            ok: false,
            error_summary: Some(
                "ai responses error 429 Too Many Requests: upstream rate limit exceeded; retry after 12s"
                    .to_owned(),
            ),
        },
    ]
}
