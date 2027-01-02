#![forbid(unsafe_code)]

use serde::{Deserialize, Serialize};

use crate::AiBatchAnalyzeResult;

fn default_batch_stream_mode() -> String {
    "executive_brief".to_owned()
}

fn default_inject_stored_glossary() -> bool {
    true
}

/// Parameters for the `ai.batch_analyze_stream` JSON-RPC endpoint.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiBatchAnalyzeStreamParams {
    #[serde(default)]
    pub stream_id: Option<String>,
    pub message_ids: Vec<String>,
    #[serde(default = "default_batch_stream_mode")]
    pub mode: String,
    #[serde(default)]
    pub output_language: Option<String>,
    #[serde(default)]
    pub ui_locale: Option<String>,
    #[serde(default)]
    pub force_refresh: bool,
    #[serde(default = "default_inject_stored_glossary")]
    pub inject_stored_glossary: bool,
}

/// Immediate acknowledgment returned by `ai.batch_analyze_stream`.
///
/// When `cached` is `true` and `force_refresh` is `false`, `result` is populated immediately
/// and no background stream events are emitted.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiBatchAnalyzeStreamStartResult {
    pub stream_id: String,
    pub cached: bool,
    pub glossary_injected_count: usize,
    pub analyzed_count: usize,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub result: Option<AiBatchAnalyzeResult>,
}
