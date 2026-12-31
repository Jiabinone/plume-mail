#![forbid(unsafe_code)]

use plume_core::{RETENTION_PREVIEW_MAX_SAMPLES, RetentionPolicy};
use serde::{Deserialize, Serialize};

fn default_retention_sample_limit() -> usize {
    RETENTION_PREVIEW_MAX_SAMPLES
}

/// Parameters identifying a retention policy by ID (`retention.delete`, `retention.run`).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RetentionPolicyIdParams {
    pub policy_id: String,
}

/// Parameters for creating or updating a retention policy (`retention.upsert`).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RetentionPolicyUpsertParams {
    pub policy: RetentionPolicy,
}

/// Parameters for dry-run previewing a retention policy (`retention.preview`).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RetentionPreviewParams {
    pub policy_id: String,
    #[serde(default = "default_retention_sample_limit")]
    pub sample_limit: usize,
}

/// Response payload for `retention.list`.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RetentionListResult {
    pub policies: Vec<RetentionPolicy>,
}

/// Response payload for `retention.delete`.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RetentionDeleteResult {
    pub deleted: bool,
}
