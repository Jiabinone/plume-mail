#![forbid(unsafe_code)]

use crate::{AccountId, AccountProtocol};
use serde::{Deserialize, Serialize};

/// Live synchronization health state for an individual mail account.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SyncHealthState {
    Healthy,
    Syncing,
    Idle,
    Backoff,
    Error,
    Disabled,
}

/// Per-account sync health telemetry snapshot returned by `sync.health`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AccountSyncHealth {
    pub account_id: AccountId,
    pub display_name: String,
    pub email: String,
    pub protocol: AccountProtocol,
    pub state: SyncHealthState,
    pub idle_active: bool,
    pub last_sync_ts: Option<i64>,
    pub consecutive_errors: u32,
    pub backoff_secs: Option<u64>,
    pub next_retry_ts: Option<i64>,
    pub last_error: Option<String>,
}

/// Aggregated sync health report across all configured accounts.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SyncHealthReport {
    pub generated_at_ts: i64,
    pub accounts: Vec<AccountSyncHealth>,
}

/// Per-account local storage summary included in [`StorageBreakdown`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AccountStorageSummary {
    pub account_id: AccountId,
    pub display_name: String,
    pub email: String,
    pub message_count: u64,
    pub body_bytes: u64,
    pub attachment_count: u64,
    pub attachment_bytes: u64,
}

/// Complete local disk & SQLite storage breakdown returned by `storage.stats`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct StorageBreakdown {
    pub db_bytes: u64,
    pub wal_bytes: u64,
    pub total_disk_bytes: u64,
    pub message_count: u64,
    pub cached_body_count: u64,
    pub cached_body_bytes: u64,
    pub cached_attachment_count: u64,
    pub cached_attachment_bytes: u64,
    pub ai_cache_count: u64,
    pub ai_cache_bytes: u64,
    pub metadata_and_index_bytes: u64,
    pub accounts: Vec<AccountStorageSummary>,
}

/// Request payload for `storage.prune_cache`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct CachePruneRequest {
    /// Remove locally cached attachment files older than this many days.
    /// Defaults to 30 when omitted; `0` clears all cached attachment files.
    #[serde(default)]
    pub older_than_days: Option<u32>,
    /// Also clear cached AI responses in `ai_cache`.
    #[serde(default)]
    pub include_ai_cache: Option<bool>,
    /// If true, only clear `ai_cache` without pruning attachment cache files.
    #[serde(default)]
    pub ai_cache_only: Option<bool>,
}

impl CachePruneRequest {
    /// Effective retention threshold in days (defaults to 30).
    pub fn effective_older_than_days(&self) -> u32 {
        self.older_than_days.unwrap_or(30)
    }

    pub fn should_prune_attachments(&self) -> bool {
        !self.ai_cache_only.unwrap_or(false)
    }

    pub fn should_clear_ai_cache(&self) -> bool {
        self.ai_cache_only.unwrap_or(false) || self.include_ai_cache.unwrap_or(false)
    }

    /// Validates that request flags are mutually consistent.
    pub fn validate(&self) -> Result<(), String> {
        if self.ai_cache_only == Some(true) {
            if self.include_ai_cache == Some(false) {
                return Err(
                    "contradictory parameters: ai_cache_only=true cannot be combined with include_ai_cache=false"
                        .to_owned(),
                );
            }
            if self.older_than_days.is_some() {
                return Err(
                    "contradictory parameters: ai_cache_only=true cannot be combined with older_than_days"
                        .to_owned(),
                );
            }
        }
        Ok(())
    }
}

/// Result returned by `storage.prune_cache`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CachePruneResult {
    pub pruned_attachments: u64,
    pub reclaimed_attachment_bytes: u64,
    pub cleared_ai_entries: u64,
    pub reclaimed_ai_bytes: u64,
    pub total_reclaimed_bytes: u64,
}

/// Result returned by `storage.vacuum`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct VacuumResult {
    pub before_bytes: u64,
    pub after_bytes: u64,
    pub reclaimed_bytes: u64,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sync_health_report_serde_roundtrip() {
        let report = SyncHealthReport {
            generated_at_ts: 1_767_000_000,
            accounts: vec![
                AccountSyncHealth {
                    account_id: AccountId::new("gmail"),
                    display_name: "Personal Gmail".to_owned(),
                    email: "jiabin@gmail.com".to_owned(),
                    protocol: AccountProtocol::ImapSmtp,
                    state: SyncHealthState::Idle,
                    idle_active: true,
                    last_sync_ts: Some(1_766_999_880),
                    consecutive_errors: 0,
                    backoff_secs: None,
                    next_retry_ts: None,
                    last_error: None,
                },
                AccountSyncHealth {
                    account_id: AccountId::new("icloud"),
                    display_name: "iCloud".to_owned(),
                    email: "jiabin@icloud.com".to_owned(),
                    protocol: AccountProtocol::ImapSmtp,
                    state: SyncHealthState::Backoff,
                    idle_active: false,
                    last_sync_ts: Some(1_766_998_000),
                    consecutive_errors: 3,
                    backoff_secs: Some(30),
                    next_retry_ts: Some(1_767_000_030),
                    last_error: Some("connection reset".to_owned()),
                },
            ],
        };

        let json = serde_json::to_string(&report).expect("serialize SyncHealthReport");
        assert!(json.contains("\"state\":\"idle\""));
        assert!(json.contains("\"state\":\"backoff\""));
        let decoded: SyncHealthReport =
            serde_json::from_str(&json).expect("deserialize SyncHealthReport");
        assert_eq!(decoded, report);
    }

    #[test]
    fn cache_prune_request_defaults_and_flags() {
        let empty: CachePruneRequest = serde_json::from_str("{}").unwrap();
        assert_eq!(empty.effective_older_than_days(), 30);
        assert!(empty.should_prune_attachments());
        assert!(!empty.should_clear_ai_cache());

        let ai_only: CachePruneRequest =
            serde_json::from_str(r#"{"ai_cache_only": true}"#).unwrap();
        assert!(!ai_only.should_prune_attachments());
        assert!(ai_only.should_clear_ai_cache());

        let both: CachePruneRequest =
            serde_json::from_str(r#"{"older_than_days": 0, "include_ai_cache": true}"#).unwrap();
        assert_eq!(both.effective_older_than_days(), 0);
        assert!(both.should_prune_attachments());
        assert!(both.should_clear_ai_cache());
        assert!(empty.validate().is_ok());
        assert!(ai_only.validate().is_ok());
        assert!(both.validate().is_ok());
    }

    #[test]
    fn cache_prune_request_validate_rejects_contradictory_flags() {
        let conflicting_ai: CachePruneRequest = serde_json::from_str(
            r#"{"ai_cache_only": true, "include_ai_cache": false}"#,
        )
        .unwrap();
        assert!(conflicting_ai.validate().is_err());

        let conflicting_days: CachePruneRequest = serde_json::from_str(
            r#"{"ai_cache_only": true, "older_than_days": 30}"#,
        )
        .unwrap();
        assert!(conflicting_days.validate().is_err());

        let ai_only_with_true: CachePruneRequest = serde_json::from_str(
            r#"{"ai_cache_only": true, "include_ai_cache": true}"#,
        )
        .unwrap();
        assert!(ai_only_with_true.validate().is_ok());

        let ai_only_false_with_days: CachePruneRequest = serde_json::from_str(
            r#"{"ai_cache_only": false, "older_than_days": 7, "include_ai_cache": false}"#,
        )
        .unwrap();
        assert!(ai_only_false_with_days.validate().is_ok());
    }

    #[test]
    fn storage_breakdown_and_maintenance_results_roundtrip() {
        let stats = StorageBreakdown {
            db_bytes: 1_048_576,
            wal_bytes: 65_536,
            total_disk_bytes: 3_114_112,
            message_count: 142,
            cached_body_count: 142,
            cached_body_bytes: 524_288,
            cached_attachment_count: 6,
            cached_attachment_bytes: 2_000_000,
            ai_cache_count: 12,
            ai_cache_bytes: 32_768,
            metadata_and_index_bytes: 557_056,
            accounts: vec![AccountStorageSummary {
                account_id: AccountId::new("work"),
                display_name: "Work".to_owned(),
                email: "work@example.com".to_owned(),
                message_count: 142,
                body_bytes: 524_288,
                attachment_count: 6,
                attachment_bytes: 2_000_000,
            }],
        };
        let encoded = serde_json::to_string(&stats).unwrap();
        let decoded: StorageBreakdown = serde_json::from_str(&encoded).unwrap();
        assert_eq!(decoded, stats);

        let prune = CachePruneResult {
            pruned_attachments: 4,
            reclaimed_attachment_bytes: 1_500_000,
            cleared_ai_entries: 12,
            reclaimed_ai_bytes: 32_768,
            total_reclaimed_bytes: 1_532_768,
        };
        let prune_rt: CachePruneResult =
            serde_json::from_str(&serde_json::to_string(&prune).unwrap()).unwrap();
        assert_eq!(prune_rt, prune);

        let vac = VacuumResult {
            before_bytes: 2_000_000,
            after_bytes: 1_400_000,
            reclaimed_bytes: 600_000,
        };
        let vac_rt: VacuumResult =
            serde_json::from_str(&serde_json::to_string(&vac).unwrap()).unwrap();
        assert_eq!(vac_rt, vac);
    }
}
