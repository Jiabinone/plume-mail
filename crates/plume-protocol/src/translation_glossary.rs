#![forbid(unsafe_code)]

use serde::{Deserialize, Serialize};

fn default_glossary_domain() -> String {
    "general".to_owned()
}

fn default_true() -> bool {
    true
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationGlossaryRecord {
    pub id: String,
    pub source_term: String,
    pub target_term: String,
    pub preserve_original: bool,
    pub note: String,
    pub domain: String,
    pub is_enabled: bool,
    pub created_at_ts: i64,
    pub updated_at_ts: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationGlossaryUpsertItem {
    #[serde(default)]
    pub id: Option<String>,
    pub source_term: String,
    #[serde(default)]
    pub target_term: String,
    #[serde(default)]
    pub preserve_original: bool,
    #[serde(default)]
    pub note: String,
    #[serde(default = "default_glossary_domain")]
    pub domain: String,
    #[serde(default = "default_true")]
    pub is_enabled: bool,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationGlossaryListParams {
    #[serde(default)]
    pub query: Option<String>,
    #[serde(default)]
    pub domain: Option<String>,
    #[serde(default)]
    pub enabled_only: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationGlossaryListResult {
    pub entries: Vec<TranslationGlossaryRecord>,
    pub enabled_count: u64,
    #[serde(default)]
    pub is_demo_seeded: bool,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationGlossaryUpsertParams {
    #[serde(default)]
    pub entries: Vec<TranslationGlossaryUpsertItem>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationGlossaryUpsertResult {
    pub upserted_count: u64,
    pub total_count: u64,
    pub entries: Vec<TranslationGlossaryRecord>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationGlossarySyncParams {
    #[serde(default)]
    pub entries: Vec<TranslationGlossaryUpsertItem>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationGlossarySyncResult {
    pub synced_count: u64,
    pub enabled_count: u64,
    pub entries: Vec<TranslationGlossaryRecord>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationGlossaryDeleteParams {
    #[serde(default)]
    pub ids: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationGlossaryDeleteResult {
    pub deleted_count: u64,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationGlossaryMatchPreviewParams {
    #[serde(default)]
    pub text: String,
    #[serde(default)]
    pub max_items: Option<usize>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TranslationGlossaryMatchPreviewResult {
    pub matched_entries: Vec<TranslationGlossaryRecord>,
    pub total_enabled_in_store: u64,
    pub effective_injection_count: u64,
    #[serde(default)]
    pub is_demo_seeded: bool,
}
