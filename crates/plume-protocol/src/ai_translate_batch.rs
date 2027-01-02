#![forbid(unsafe_code)]

use serde::{Deserialize, Serialize};

use crate::TranslationGlossaryParam;

/// Single inbox list row input for `ai.translate_batch_stream`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BatchTranslateRowInput {
    pub message_id: String,
    #[serde(default)]
    pub subject: String,
    #[serde(default)]
    pub snippet: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub source_language_code: Option<String>,
}

/// Request parameters for the `ai.translate_batch_stream` JSON-RPC method.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiTranslateBatchStreamParams {
    #[serde(default)]
    pub stream_id: Option<String>,
    #[serde(default)]
    pub target_language: Option<String>,
    #[serde(default)]
    pub tone: Option<String>,
    #[serde(default)]
    pub force_refresh: bool,
    #[serde(default)]
    pub items: Vec<BatchTranslateRowInput>,
    #[serde(default)]
    pub glossary: Vec<TranslationGlossaryParam>,
}

/// Single translated list row returned either synchronously in `cached_items`
/// or incrementally via `DaemonEvent::AiStreamDelta` (`kind = "translate_batch_item"`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BatchTranslatedRowItem {
    pub message_id: String,
    pub target_language: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub source_language_code: Option<String>,
    pub translated_subject: String,
    pub translated_snippet: String,
    #[serde(default)]
    pub from_cache: bool,
    pub completed_count: u32,
    pub total_count: u32,
}

/// Immediate acknowledgment returned by `ai.translate_batch_stream` with all
/// SQLite-cached rows resolved upfront and the count of rows streaming asynchronously.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiTranslateBatchStreamResult {
    pub stream_id: String,
    pub target_language: String,
    pub cached_items: Vec<BatchTranslatedRowItem>,
    pub pending_count: u32,
    pub total_count: u32,
    pub is_demo: bool,
}
