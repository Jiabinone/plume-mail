#![forbid(unsafe_code)]

use serde::{Deserialize, Serialize};

/// Parameters for `rules.audit_log`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleAuditLogListParams {
    /// Optional rule ID filter.
    #[serde(default)]
    pub rule_id: Option<String>,
    /// Optional account ID filter.
    #[serde(default)]
    pub account_id: Option<String>,
    /// Optional result limit (clamped to `1..=200`, default `50`).
    #[serde(default)]
    pub limit: Option<usize>,
}

/// Parameters for `rules.clear_audit_log`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleAuditLogClearParams {
    /// Optional rule ID filter; when omitted, clears across all rules.
    #[serde(default)]
    pub rule_id: Option<String>,
    /// Optional age threshold in days; when omitted, clears all matching entries.
    #[serde(default)]
    pub older_than_days: Option<u32>,
}

/// Result returned by `rules.clear_audit_log`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleAuditLogClearResult {
    /// Number of deleted audit log rows.
    pub deleted_count: u64,
}
