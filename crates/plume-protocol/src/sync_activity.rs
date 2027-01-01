#![forbid(unsafe_code)]

use plume_core::AccountId;
use serde::{Deserialize, Serialize};

pub use plume_core::{
    SyncActivityEntry, SyncActivityKind, SyncActivityLevel, SyncActivityReport, SyncActivitySummary,
};

/// Parameters for `sync.activity_log`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct SyncActivityLogParams {
    /// Optional account filter.
    #[serde(default)]
    pub account_id: Option<AccountId>,
    /// Optional severity filter (`info`, `warn`, `error`).
    #[serde(default)]
    pub level: Option<SyncActivityLevel>,
    /// Optional max entry count (default 100, clamped `1..=250`).
    #[serde(default)]
    pub limit: Option<usize>,
}

/// Parameters for `sync.clear_activity_log`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct SyncClearActivityLogParams {
    /// Optional account ID; clears all accounts when omitted.
    #[serde(default)]
    pub account_id: Option<AccountId>,
}

/// Result returned by `sync.clear_activity_log`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct SyncClearActivityLogResult {
    /// Number of buffered activity events cleared.
    pub cleared_count: u64,
}
