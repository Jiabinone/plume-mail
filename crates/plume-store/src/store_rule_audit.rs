#![forbid(unsafe_code)]

use crate::{Store, StoreResult, ops};
use plume_core::{RuleExecutionLogEntry, RuleHitStat};

impl Store {
    /// Lists persisted rule execution audit log entries newest-first.
    pub async fn list_rule_execution_logs(
        &self,
        rule_id: Option<String>,
        account_id: Option<String>,
        limit: Option<usize>,
    ) -> StoreResult<Vec<RuleExecutionLogEntry>> {
        self.exec(move |conn| {
            ops::list_rule_execution_logs(conn, rule_id.as_deref(), account_id.as_deref(), limit)
        })
        .await
    }

    /// Returns aggregated logged hit counts and latest hit timestamps per rule.
    pub async fn list_rule_hit_stats(&self) -> StoreResult<Vec<RuleHitStat>> {
        self.exec(|conn| ops::list_rule_hit_stats(conn)).await
    }

    /// Clears rule execution audit log entries matching optional rule and age filters.
    pub async fn clear_rule_execution_logs(
        &self,
        rule_id: Option<String>,
        older_than_days: Option<u32>,
        now_ts: i64,
    ) -> StoreResult<u64> {
        self.exec(move |conn| {
            ops::clear_rule_execution_logs(conn, rule_id.as_deref(), older_than_days, now_ts)
        })
        .await
    }

    /// Inserts a rule execution audit log entry directly (used by demo seeding and tests).
    pub async fn insert_rule_execution_log(&self, entry: RuleExecutionLogEntry) -> StoreResult<()> {
        self.exec(move |conn| ops::insert_rule_execution_log(conn, &entry))
            .await
    }
}
