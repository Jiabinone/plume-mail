#![forbid(unsafe_code)]

use crate::AccountId;
use serde::{Deserialize, Serialize};

/// Canonical tokenizer name configured on `messages_fts`.
pub const FTS_INDEX_TOKENIZER: &str = "trigram";

/// Overall health state of the local SQLite FTS5 search index (`messages_fts`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SearchIndexStatus {
    Healthy,
    Drift,
    Corrupt,
}

/// Supported maintenance actions for the local SQLite FTS5 search index.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SearchIndexAction {
    IntegrityCheck,
    Rebuild,
    Optimize,
}

/// Per-account search index coverage statistics.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AccountIndexCoverage {
    pub account_id: AccountId,
    pub display_name: String,
    pub message_count: u64,
    pub body_cached_count: u64,
    pub indexed_count: u64,
    pub missing_count: u64,
    pub coverage_pct: f64,
}

/// Footprint estimate for a single SQLite FTS5 shadow table (e.g. `messages_fts_data`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FtsShadowTableStat {
    pub table_name: String,
    pub estimated_bytes: u64,
    pub size_available: bool,
}

/// Full diagnostic snapshot of the local SQLite FTS5 search index.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SearchIndexHealthReport {
    pub status: SearchIndexStatus,
    pub tokenizer: String,
    pub message_count: u64,
    pub body_cached_count: u64,
    pub fts_row_count: u64,
    pub orphan_fts_count: u64,
    pub missing_fts_count: u64,
    pub drift_count: u64,
    pub coverage_pct: f64,
    pub fts_total_bytes: u64,
    pub dbstat_available: bool,
    pub integrity_ok: Option<bool>,
    pub integrity_detail: Option<String>,
    pub accounts: Vec<AccountIndexCoverage>,
    pub shadow_tables: Vec<FtsShadowTableStat>,
    pub checked_at_ts: i64,
}

/// Outcome of running an FTS5 maintenance action (`integrity_check`, `rebuild`, or `optimize`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SearchIndexMaintenanceResult {
    pub action: SearchIndexAction,
    pub succeeded: bool,
    pub duration_ms: u64,
    pub message: Option<String>,
    pub before: SearchIndexHealthReport,
    pub after: SearchIndexHealthReport,
}

/// Computes index coverage percentage in `0.0..=100.0` (returns `100.0` when `total == 0`).
pub fn compute_search_coverage_pct(indexed: u64, total: u64) -> f64 {
    if total == 0 {
        return 100.0;
    }
    let ratio = (indexed.min(total) as f64) / (total as f64);
    (ratio * 1000.0).round() / 10.0
}

/// Derives overall FTS5 health status from drift count and optional integrity check result.
pub fn derive_search_index_status(
    drift_count: u64,
    integrity_ok: Option<bool>,
) -> SearchIndexStatus {
    if integrity_ok == Some(false) {
        SearchIndexStatus::Corrupt
    } else if drift_count > 0 {
        SearchIndexStatus::Drift
    } else {
        SearchIndexStatus::Healthy
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn coverage_and_status_helpers_handle_boundaries() {
        assert_eq!(compute_search_coverage_pct(0, 0), 100.0);
        assert_eq!(compute_search_coverage_pct(0, 10), 0.0);
        assert_eq!(compute_search_coverage_pct(2, 3), 66.7);
        assert_eq!(compute_search_coverage_pct(15, 10), 100.0);

        assert_eq!(
            derive_search_index_status(0, None),
            SearchIndexStatus::Healthy
        );
        assert_eq!(
            derive_search_index_status(0, Some(true)),
            SearchIndexStatus::Healthy
        );
        assert_eq!(
            derive_search_index_status(2, Some(true)),
            SearchIndexStatus::Drift
        );
        assert_eq!(
            derive_search_index_status(0, Some(false)),
            SearchIndexStatus::Corrupt
        );
        assert_eq!(
            derive_search_index_status(5, Some(false)),
            SearchIndexStatus::Corrupt
        );
    }

    #[test]
    fn search_health_enums_serialize_snake_case() {
        assert_eq!(
            serde_json::to_string(&SearchIndexStatus::Healthy).unwrap(),
            "\"healthy\""
        );
        assert_eq!(
            serde_json::to_string(&SearchIndexStatus::Drift).unwrap(),
            "\"drift\""
        );
        assert_eq!(
            serde_json::to_string(&SearchIndexStatus::Corrupt).unwrap(),
            "\"corrupt\""
        );
        assert_eq!(
            serde_json::to_string(&SearchIndexAction::IntegrityCheck).unwrap(),
            "\"integrity_check\""
        );
        assert_eq!(
            serde_json::to_string(&SearchIndexAction::Rebuild).unwrap(),
            "\"rebuild\""
        );
        assert_eq!(
            serde_json::to_string(&SearchIndexAction::Optimize).unwrap(),
            "\"optimize\""
        );
    }
}
