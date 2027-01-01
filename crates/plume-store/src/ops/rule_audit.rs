#![forbid(unsafe_code)]

use crate::StoreResult;
use plume_core::{
    RULE_EXECUTION_LOG_MAX_ROWS, RuleExecutionLogEntry, RuleHitStat, RuleTriggerSource,
    clamp_rule_audit_limit,
};
use rusqlite::{Connection, Transaction, params};
use uuid::Uuid;

pub use plume_core::format_rule_actions_summary;

fn normalize_filter(value: Option<&str>) -> Option<&str> {
    value.map(str::trim).filter(|s| !s.is_empty())
}

/// Persists a single rule execution log entry within an existing transaction and prunes
/// older records so at most `RULE_EXECUTION_LOG_MAX_ROWS` (1,000) rows remain.
#[allow(clippy::too_many_arguments)]
pub fn record_rule_execution_in_tx(
    tx: &Transaction<'_>,
    rule_id: &str,
    rule_name: &str,
    message_id: &str,
    account_id: &str,
    message_subject: &str,
    from_addr: &str,
    actions_summary: &str,
    trigger_source: RuleTriggerSource,
    executed_at_ts: i64,
) -> StoreResult<String> {
    let id = Uuid::new_v4().to_string();
    insert_rule_execution_entry_in_tx(
        tx,
        &RuleExecutionLogEntry {
            id: id.clone(),
            rule_id: rule_id.to_owned(),
            rule_name: rule_name.to_owned(),
            message_id: message_id.to_owned(),
            account_id: account_id.to_owned(),
            message_subject: message_subject.to_owned(),
            from_addr: from_addr.to_owned(),
            actions_summary: actions_summary.to_owned(),
            trigger_source,
            executed_at_ts,
        },
    )?;
    Ok(id)
}

/// Inserts an explicit [`RuleExecutionLogEntry`] (idempotent by `id`) and prunes overflow rows.
pub fn insert_rule_execution_entry_in_tx(
    tx: &Transaction<'_>,
    entry: &RuleExecutionLogEntry,
) -> StoreResult<()> {
    tx.execute(
        "INSERT OR IGNORE INTO rule_execution_logs (
            id, rule_id, rule_name, message_id, account_id,
            message_subject, from_addr, actions_summary, trigger_source, executed_at_ts
        ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)",
        params![
            &entry.id,
            &entry.rule_id,
            &entry.rule_name,
            &entry.message_id,
            &entry.account_id,
            &entry.message_subject,
            &entry.from_addr,
            &entry.actions_summary,
            entry.trigger_source.as_str(),
            entry.executed_at_ts,
        ],
    )?;
    prune_rule_execution_logs_in_tx(tx, RULE_EXECUTION_LOG_MAX_ROWS)?;
    Ok(())
}

/// Keeps only the newest `max_rows` records ordered by `(executed_at_ts DESC, rowid DESC)`.
pub fn prune_rule_execution_logs_in_tx(tx: &Transaction<'_>, max_rows: usize) -> StoreResult<u64> {
    let deleted = tx.execute(
        "DELETE FROM rule_execution_logs
         WHERE id NOT IN (
             SELECT id FROM rule_execution_logs
             ORDER BY executed_at_ts DESC, rowid DESC
             LIMIT ?1
         )",
        params![max_rows as i64],
    )?;
    Ok(deleted as u64)
}

/// Inserts an explicit rule execution log entry using a new transaction.
pub fn insert_rule_execution_log(
    conn: &mut Connection,
    entry: &RuleExecutionLogEntry,
) -> StoreResult<()> {
    let tx = conn.transaction()?;
    insert_rule_execution_entry_in_tx(&tx, entry)?;
    tx.commit()?;
    Ok(())
}

/// Lists rule execution log entries newest-first, optionally filtered by rule and/or account.
pub fn list_rule_execution_logs(
    conn: &Connection,
    rule_id: Option<&str>,
    account_id: Option<&str>,
    limit: Option<usize>,
) -> StoreResult<Vec<RuleExecutionLogEntry>> {
    let clamped = clamp_rule_audit_limit(limit) as i64;
    let rule_filter = normalize_filter(rule_id);
    let account_filter = normalize_filter(account_id);

    let map_row = |r: &rusqlite::Row<'_>| -> rusqlite::Result<RuleExecutionLogEntry> {
        let raw_source: String = r.get(8)?;
        Ok(RuleExecutionLogEntry {
            id: r.get(0)?,
            rule_id: r.get(1)?,
            rule_name: r.get(2)?,
            message_id: r.get(3)?,
            account_id: r.get(4)?,
            message_subject: r.get(5)?,
            from_addr: r.get(6)?,
            actions_summary: r.get(7)?,
            trigger_source: RuleTriggerSource::parse_loose(&raw_source),
            executed_at_ts: r.get(9)?,
        })
    };

    let mut out = Vec::new();
    match (rule_filter, account_filter) {
        (Some(rid), Some(aid)) => {
            let mut stmt = conn.prepare(
                "SELECT id, rule_id, rule_name, message_id, account_id,
                        message_subject, from_addr, actions_summary, trigger_source, executed_at_ts
                 FROM rule_execution_logs
                 WHERE rule_id = ?1 AND account_id = ?2
                 ORDER BY executed_at_ts DESC, rowid DESC
                 LIMIT ?3",
            )?;
            let rows = stmt.query_map(params![rid, aid, clamped], map_row)?;
            for row in rows {
                out.push(row?);
            }
        }
        (Some(rid), None) => {
            let mut stmt = conn.prepare(
                "SELECT id, rule_id, rule_name, message_id, account_id,
                        message_subject, from_addr, actions_summary, trigger_source, executed_at_ts
                 FROM rule_execution_logs
                 WHERE rule_id = ?1
                 ORDER BY executed_at_ts DESC, rowid DESC
                 LIMIT ?2",
            )?;
            let rows = stmt.query_map(params![rid, clamped], map_row)?;
            for row in rows {
                out.push(row?);
            }
        }
        (None, Some(aid)) => {
            let mut stmt = conn.prepare(
                "SELECT id, rule_id, rule_name, message_id, account_id,
                        message_subject, from_addr, actions_summary, trigger_source, executed_at_ts
                 FROM rule_execution_logs
                 WHERE account_id = ?1
                 ORDER BY executed_at_ts DESC, rowid DESC
                 LIMIT ?2",
            )?;
            let rows = stmt.query_map(params![aid, clamped], map_row)?;
            for row in rows {
                out.push(row?);
            }
        }
        (None, None) => {
            let mut stmt = conn.prepare(
                "SELECT id, rule_id, rule_name, message_id, account_id,
                        message_subject, from_addr, actions_summary, trigger_source, executed_at_ts
                 FROM rule_execution_logs
                 ORDER BY executed_at_ts DESC, rowid DESC
                 LIMIT ?1",
            )?;
            let rows = stmt.query_map(params![clamped], map_row)?;
            for row in rows {
                out.push(row?);
            }
        }
    }
    Ok(out)
}

/// Aggregates logged hit counts and latest hit timestamps grouped by `rule_id`.
pub fn list_rule_hit_stats(conn: &Connection) -> StoreResult<Vec<RuleHitStat>> {
    let mut stmt = conn.prepare(
        "SELECT l.rule_id,
                COALESCE(
                    (SELECT l2.rule_name
                     FROM rule_execution_logs l2
                     WHERE l2.rule_id = l.rule_id
                     ORDER BY l2.executed_at_ts DESC, l2.rowid DESC
                     LIMIT 1),
                    ''
                ) AS latest_rule_name,
                COUNT(*) AS hit_count_logged,
                MAX(l.executed_at_ts) AS last_hit_ts
         FROM rule_execution_logs l
         GROUP BY l.rule_id
         ORDER BY last_hit_ts DESC, hit_count_logged DESC, l.rule_id ASC",
    )?;
    let rows = stmt.query_map([], |r| {
        Ok(RuleHitStat {
            rule_id: r.get(0)?,
            rule_name: r.get(1)?,
            hit_count_logged: r.get::<_, i64>(2)?.max(0) as u64,
            last_hit_ts: r.get(3)?,
        })
    })?;
    let mut stats = Vec::new();
    for row in rows {
        stats.push(row?);
    }
    Ok(stats)
}

/// Deletes rule execution logs matching optional rule ID and/or retention age filters.
pub fn clear_rule_execution_logs(
    conn: &mut Connection,
    rule_id: Option<&str>,
    older_than_days: Option<u32>,
    now_ts: i64,
) -> StoreResult<u64> {
    let rule_filter = normalize_filter(rule_id);
    let cutoff =
        older_than_days.map(|days| now_ts.saturating_sub(i64::from(days).saturating_mul(86_400)));

    let deleted = match (rule_filter, cutoff) {
        (Some(rid), Some(cutoff_ts)) => conn.execute(
            "DELETE FROM rule_execution_logs WHERE rule_id = ?1 AND executed_at_ts < ?2",
            params![rid, cutoff_ts],
        )?,
        (Some(rid), None) => conn.execute(
            "DELETE FROM rule_execution_logs WHERE rule_id = ?1",
            params![rid],
        )?,
        (None, Some(cutoff_ts)) => conn.execute(
            "DELETE FROM rule_execution_logs WHERE executed_at_ts < ?1",
            params![cutoff_ts],
        )?,
        (None, None) => conn.execute("DELETE FROM rule_execution_logs", [])?,
    };
    Ok(deleted as u64)
}
