#![forbid(unsafe_code)]

use plume_core::MessageId;
use serde::{Deserialize, Serialize};

fn default_batch_mode() -> String {
    "executive_brief".to_owned()
}

/// Parameters for the `ai.batch_analyze` JSON-RPC endpoint.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiBatchAnalyzeParams {
    pub message_ids: Vec<MessageId>,
    #[serde(default = "default_batch_mode")]
    pub mode: String,
    #[serde(default)]
    pub output_language: Option<String>,
    #[serde(default)]
    pub ui_locale: Option<String>,
    #[serde(default)]
    pub force_refresh: bool,
}

/// Structured cross-language fact row extracted for a single selected message.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiBatchFactRow {
    pub message_id: MessageId,
    pub sender: String,
    pub topic: String,
    pub key_value: String,
    pub detected_language: String,
    pub translated_summary: String,
}

/// AI-recommended priority and triage action for a single selected message.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiBatchTriageItem {
    pub message_id: MessageId,
    pub priority: String,
    pub recommended_action: String,
    pub reason: String,
}

/// Structured result returned by `ai.batch_analyze`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiBatchAnalyzeResult {
    pub mode: String,
    pub output_language: String,
    pub headline: String,
    pub key_findings: Vec<String>,
    pub comparison_rows: Vec<AiBatchFactRow>,
    pub triage_items: Vec<AiBatchTriageItem>,
    pub analyzed_count: usize,
    pub languages_detected: Vec<String>,
    pub cached: bool,
}
