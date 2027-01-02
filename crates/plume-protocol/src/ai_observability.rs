use plume_core::AiScenario;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct AiTelemetrySummaryParams {
    #[serde(default)]
    pub limit: Option<usize>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiTelemetryRecord {
    pub id: String,
    pub timestamp_ts: i64,
    pub scenario: AiScenario,
    pub model: String,
    pub protocol: String,
    pub sse_fallback: bool,
    pub reasoning_chunks: u64,
    pub latency_ms: u64,
    #[serde(default)]
    pub input_tokens: Option<u64>,
    #[serde(default)]
    pub output_tokens: Option<u64>,
    #[serde(default)]
    pub reasoning_tokens: Option<u64>,
    pub ok: bool,
    #[serde(default)]
    pub error_summary: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiTelemetryScenarioStat {
    pub scenario: AiScenario,
    pub calls: u64,
    pub success_calls: u64,
    pub total_tokens: u64,
    pub avg_latency_ms: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiTelemetrySummaryResult {
    pub total_calls: u64,
    pub success_calls: u64,
    pub error_calls: u64,
    pub responses_calls: u64,
    pub chat_completions_calls: u64,
    pub cli_calls: u64,
    pub total_input_tokens: u64,
    pub total_output_tokens: u64,
    pub total_reasoning_tokens: u64,
    pub avg_latency_ms: u64,
    pub p95_latency_ms: u64,
    pub by_scenario: Vec<AiTelemetryScenarioStat>,
    pub recent_records: Vec<AiTelemetryRecord>,
    pub is_demo_seeded: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiTelemetryClearResult {
    pub cleared: usize,
}
