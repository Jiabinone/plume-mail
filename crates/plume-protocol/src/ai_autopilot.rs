#![forbid(unsafe_code)]

use plume_core::AiAutopilotConfig;
use serde::{Deserialize, Serialize};

/// Per-message eligibility outcome produced by a zero-cost autopilot dry-run.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AiAutopilotCandidateStatus {
    EligibleTranslate,
    EligibleClassify,
    SkippedCached,
    SkippedSameLanguage,
    SkippedExcludedDomain,
    SkippedBudgetCap,
}

/// Single inbox candidate evaluated during `ai.autopilot_dry_run`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAutopilotCandidateItem {
    pub message_id: String,
    pub subject: String,
    pub sender_address: String,
    pub sender_domain: String,
    pub detected_language: String,
    pub target_language: String,
    pub status: AiAutopilotCandidateStatus,
    pub estimated_tokens: u64,
    pub reason: String,
}

/// Structured activity entry retained in the daemon's autopilot ring buffer (max 40).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAutopilotRunEntry {
    pub id: String,
    pub timestamp_ts: i64,
    pub message_id: String,
    pub subject: String,
    pub sender_domain: String,
    pub detected_language: String,
    pub target_language: String,
    pub action: String,
    pub outcome: String,
    pub tokens_used: u64,
    pub latency_ms: u64,
    pub reason: String,
}

/// Daily call and token budget consumption snapshot enforced by the daemon guard.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAutopilotBudgetSnapshot {
    pub calls_today: u32,
    pub daily_call_cap: u32,
    pub tokens_today: u64,
    pub daily_token_cap: u64,
    pub budget_exhausted: bool,
    pub remaining_calls: u32,
    pub remaining_tokens: u64,
}

/// Response payload for `ai.autopilot_status`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAutopilotStatusResult {
    pub config: AiAutopilotConfig,
    pub budget: AiAutopilotBudgetSnapshot,
    pub pending_candidate_count: u32,
    pub warmed_today: u32,
    pub skipped_privacy_today: u32,
    #[serde(default)]
    pub last_run_ts: Option<i64>,
    #[serde(default)]
    pub recent_runs: Vec<AiAutopilotRunEntry>,
    #[serde(default)]
    pub is_demo: bool,
}

/// Response payload for `ai.autopilot_dry_run`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAutopilotDryRunResult {
    pub budget: AiAutopilotBudgetSnapshot,
    #[serde(default)]
    pub candidates: Vec<AiAutopilotCandidateItem>,
    pub eligible_count: u32,
    pub estimated_total_tokens: u64,
    #[serde(default)]
    pub is_demo: bool,
}

/// Request payload for `ai.autopilot_run_now`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAutopilotRunNowParams {
    #[serde(default)]
    pub max_items: Option<u8>,
}

/// Response payload for `ai.autopilot_run_now`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAutopilotRunNowResult {
    pub processed_count: u32,
    pub warmed_count: u32,
    pub classified_count: u32,
    pub skipped_count: u32,
    pub budget_capped: bool,
    #[serde(default)]
    pub entries: Vec<AiAutopilotRunEntry>,
    pub status: AiAutopilotStatusResult,
}

/// Response payload for `ai.autopilot_reset_log`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAutopilotResetLogResult {
    pub cleared_count: u32,
    pub status: AiAutopilotStatusResult,
}
