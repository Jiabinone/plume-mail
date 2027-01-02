#![forbid(unsafe_code)]

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationMemoryKindBreakdown {
    pub kind: String,
    pub count: u64,
    pub total_bytes: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationMemoryLangBreakdown {
    pub target_language: String,
    pub count: u64,
    pub total_bytes: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct SenderTranslationOverride {
    pub sender_addr: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub auto_translate: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub display_mode: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub engine: Option<String>,
    pub updated_at_ts: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationMemorySummaryResult {
    pub total_entries: u64,
    pub total_bytes: u64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub oldest_created_at_ts: Option<i64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub newest_created_at_ts: Option<i64>,
    pub by_kind: Vec<TranslationMemoryKindBreakdown>,
    pub by_target_language: Vec<TranslationMemoryLangBreakdown>,
    pub sender_overrides: Vec<SenderTranslationOverride>,
    #[serde(default)]
    pub is_demo_seeded: bool,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationMemoryListParams {
    #[serde(default)]
    pub query: Option<String>,
    #[serde(default)]
    pub kind: Option<String>,
    #[serde(default)]
    pub target_language: Option<String>,
    #[serde(default)]
    pub limit: Option<usize>,
    #[serde(default)]
    pub offset: Option<usize>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationMemoryEntry {
    pub cache_key: String,
    pub kind: String,
    pub target_language: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub source_language: Option<String>,
    pub subject_preview: String,
    pub body_preview: String,
    pub byte_size: u64,
    pub created_at_ts: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationMemoryListResult {
    pub total_matched: u64,
    pub entries: Vec<TranslationMemoryEntry>,
    #[serde(default)]
    pub is_demo_seeded: bool,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationMemoryDeleteParams {
    #[serde(default)]
    pub cache_keys: Vec<String>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationMemoryPurgeParams {
    #[serde(default)]
    pub kind: Option<String>,
    #[serde(default)]
    pub target_language: Option<String>,
    #[serde(default)]
    pub older_than_days: Option<u32>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationMemoryMutationResult {
    pub deleted_count: u64,
    pub reclaimed_bytes: u64,
}
