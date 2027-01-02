#![forbid(unsafe_code)]

use plume_core::AiScenario;
use serde::{Deserialize, Serialize};

use crate::TranslationGlossaryParam;

/// Request parameters for the `ai.complete_text_stream` generic streaming completion RPC method.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiCompleteTextStreamParams {
    #[serde(default)]
    pub stream_id: Option<String>,
    #[serde(default)]
    pub system: Option<String>,
    pub prompt: String,
    #[serde(default)]
    pub scenario: Option<AiScenario>,
    #[serde(default)]
    pub output_language: Option<String>,
    #[serde(default)]
    pub response_format: Option<String>,
    #[serde(default)]
    pub glossary: Vec<TranslationGlossaryParam>,
    #[serde(default)]
    pub inject_stored_glossary: Option<bool>,
}

/// Immediate acknowledgment returned by `ai.complete_text_stream` before SSE deltas begin arriving.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiCompleteTextStreamResult {
    pub stream_id: String,
    pub scenario: String,
    pub glossary_injected_count: usize,
    pub is_demo: bool,
}
