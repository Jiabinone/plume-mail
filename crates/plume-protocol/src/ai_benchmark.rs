use plume_core::{AiConfig, OpenAiProtocol, ReasoningEffort};
use serde::{Deserialize, Serialize};

use crate::TranslationGlossaryParam;

/// Request parameters for the `ai.benchmark_probe` streaming latency & translation fidelity probe.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AiBenchmarkProbeParams {
    #[serde(default)]
    pub config_override: Option<AiConfig>,
    #[serde(default)]
    pub api_key_plaintext: Option<String>,
    #[serde(default)]
    pub protocol_override: Option<OpenAiProtocol>,
    #[serde(default)]
    pub model_override: Option<String>,
    #[serde(default)]
    pub reasoning_effort_override: Option<ReasoningEffort>,
    #[serde(default)]
    pub temperature_override: Option<f32>,
    #[serde(default)]
    pub target_language: String,
    #[serde(default)]
    pub tone: Option<String>,
    #[serde(default)]
    pub sample_subject: String,
    #[serde(default)]
    pub sample_body: String,
    #[serde(default)]
    pub glossary: Vec<TranslationGlossaryParam>,
    #[serde(default)]
    pub expected_facts: Vec<String>,
}

/// Measured TTFT, throughput, and deterministic translation fidelity metrics for one benchmark arm.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AiBenchmarkProbeResult {
    pub ok: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
    pub is_demo_simulated: bool,
    pub protocol_used: String,
    pub model_used: String,
    pub reasoning_effort: String,
    pub ttft_ms: u64,
    pub total_latency_ms: u64,
    pub output_chars: u64,
    pub chars_per_sec: f64,
    pub translated_subject: String,
    pub translated_body: String,
    pub glossary_total: u32,
    pub glossary_matched: u32,
    pub glossary_score_pct: u8,
    pub matched_terms: Vec<String>,
    pub missed_terms: Vec<String>,
    pub facts_total: u32,
    pub facts_preserved: u32,
    pub facts_score_pct: u8,
    pub missing_facts: Vec<String>,
    pub overall_score: u8,
}
