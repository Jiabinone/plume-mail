use plume_core::AiConfig;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiResilienceEventDto {
    pub id: String,
    pub timestamp_ts: i64,
    pub kind: String,
    pub target: String,
    pub detail: String,
    pub latency_ms: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiResilienceStatusResult {
    pub circuit_state: String,
    pub consecutive_failures: u32,
    pub failure_threshold: u8,
    pub cooldown_secs: u64,
    pub cooldown_remaining_secs: u64,
    pub max_retries: u8,
    pub total_retries: u64,
    pub total_failovers: u64,
    pub total_primary_failures: u64,
    pub fallback_enabled: bool,
    pub fallback_configured: bool,
    pub fallback_target: String,
    #[serde(default)]
    pub last_error: Option<String>,
    #[serde(default)]
    pub last_failover_ts: Option<i64>,
    #[serde(default)]
    pub recent_events: Vec<AiResilienceEventDto>,
    #[serde(default)]
    pub is_demo_seeded: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiTestFallbackParams {
    pub config: AiConfig,
    #[serde(default)]
    pub fallback_api_key_plaintext: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiResetCircuitResult {
    pub reset: bool,
    pub status: AiResilienceStatusResult,
}
