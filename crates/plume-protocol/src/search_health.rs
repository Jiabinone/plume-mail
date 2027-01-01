#![forbid(unsafe_code)]

use serde::{Deserialize, Serialize};

pub use plume_core::{
    AccountIndexCoverage, FTS_INDEX_TOKENIZER, FtsShadowTableStat, SearchIndexAction,
    SearchIndexHealthReport, SearchIndexMaintenanceResult, SearchIndexStatus,
};

/// Parameters for the `search.index_health` JSON-RPC endpoint.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct SearchIndexHealthParams {
    /// When `true`, runs FTS5 `integrity-check` during the diagnostic snapshot.
    /// Defaults to `false` for a lightweight read-only check.
    #[serde(default)]
    pub run_integrity_check: Option<bool>,
}

impl SearchIndexHealthParams {
    pub fn should_run_integrity_check(&self) -> bool {
        self.run_integrity_check.unwrap_or(false)
    }
}

/// Parameters for the `search.maintain_index` JSON-RPC endpoint.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SearchMaintainIndexParams {
    pub action: SearchIndexAction,
}
