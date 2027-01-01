#![forbid(unsafe_code)]

use super::list_account_configs;
use crate::StoreResult;
use plume_core::{
    AccountIndexCoverage, FTS_INDEX_TOKENIZER, FtsShadowTableStat, SearchIndexAction,
    SearchIndexHealthReport, SearchIndexMaintenanceResult, compute_search_coverage_pct,
    derive_search_index_status,
};
use rusqlite::{Connection, params};
use std::collections::HashMap;
use std::time::Instant;

fn run_fts_integrity_check(conn: &Connection) -> (bool, Option<String>) {
    match conn.execute(
        "INSERT INTO messages_fts(messages_fts) VALUES('integrity-check')",
        [],
    ) {
        Ok(_) => (true, None),
        Err(err) => (false, Some(err.to_string())),
    }
}

fn collect_shadow_table_stats(
    conn: &Connection,
) -> StoreResult<(Vec<FtsShadowTableStat>, u64, bool)> {
    let mut stmt = conn.prepare(
        "SELECT name FROM sqlite_master
         WHERE type = 'table' AND name LIKE 'messages_fts\\_%' ESCAPE '\\'
         ORDER BY name ASC",
    )?;
    let table_names: Vec<String> = stmt
        .query_map([], |r| r.get::<_, String>(0))?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    drop(stmt);

    let dbstat_available = conn
        .query_row("SELECT 1 FROM dbstat LIMIT 1", [], |_| Ok(true))
        .is_ok();

    let mut stats = Vec::with_capacity(table_names.len());
    let mut total_bytes = 0u64;

    if dbstat_available {
        let mut size_stmt =
            conn.prepare("SELECT COALESCE(SUM(pgsize), 0) FROM dbstat WHERE name = ?1")?;
        for name in table_names {
            let bytes = size_stmt
                .query_row(params![&name], |r| r.get::<_, i64>(0))
                .map(|v| v.max(0) as u64)
                .unwrap_or(0);
            total_bytes = total_bytes.saturating_add(bytes);
            stats.push(FtsShadowTableStat {
                table_name: name,
                estimated_bytes: bytes,
                size_available: true,
            });
        }
    } else {
        for name in table_names {
            stats.push(FtsShadowTableStat {
                table_name: name,
                estimated_bytes: 0,
                size_available: false,
            });
        }
    }

    Ok((stats, total_bytes, dbstat_available))
}

/// Inspects the health, drift, per-account coverage, shadow-table footprint,
/// and optional internal B-Tree integrity of the local SQLite FTS5 search index.
pub fn compute_search_index_health(
    conn: &mut Connection,
    run_integrity_check: bool,
    now_ts: i64,
) -> StoreResult<SearchIndexHealthReport> {
    let message_count = conn
        .query_row("SELECT COUNT(*) FROM messages", [], |r| r.get::<_, i64>(0))?
        .max(0) as u64;

    let body_cached_count = conn
        .query_row("SELECT COUNT(*) FROM message_bodies", [], |r| {
            r.get::<_, i64>(0)
        })?
        .max(0) as u64;

    let fts_row_count = conn
        .query_row("SELECT COUNT(*) FROM messages_fts", [], |r| {
            r.get::<_, i64>(0)
        })?
        .max(0) as u64;

    let missing_fts_count = conn
        .query_row(
            "SELECT COUNT(*) FROM messages m
             WHERE NOT EXISTS (
                 SELECT 1 FROM messages_fts f WHERE f.message_id = m.id
             )",
            [],
            |r| r.get::<_, i64>(0),
        )?
        .max(0) as u64;

    let orphan_fts_count = conn
        .query_row(
            "SELECT COUNT(*) FROM messages_fts f
             WHERE NOT EXISTS (
                 SELECT 1 FROM messages m WHERE m.id = f.message_id
             )",
            [],
            |r| r.get::<_, i64>(0),
        )?
        .max(0) as u64;

    let drift_count = missing_fts_count.saturating_add(orphan_fts_count);
    let indexed_existing_count = message_count.saturating_sub(missing_fts_count);
    let coverage_pct = compute_search_coverage_pct(indexed_existing_count, message_count);

    // Aggregate per-account message, cached-body, and indexed counts.
    let mut acct_stats: HashMap<String, (u64, u64, u64)> = HashMap::new();
    {
        let mut stmt = conn.prepare(
            "SELECT
                 m.account_id,
                 COUNT(*) AS message_count,
                 SUM(CASE WHEN EXISTS (
                     SELECT 1 FROM message_bodies mb
                     WHERE mb.account_id = m.account_id
                       AND mb.message_id_key = COALESCE(NULLIF(TRIM(m.message_id_header), ''), m.id)
                 ) THEN 1 ELSE 0 END) AS body_cached_count,
                 SUM(CASE WHEN EXISTS (
                     SELECT 1 FROM messages_fts f WHERE f.message_id = m.id
                 ) THEN 1 ELSE 0 END) AS indexed_count
             FROM messages m
             GROUP BY m.account_id",
        )?;
        let rows = stmt.query_map([], |r| {
            Ok((
                r.get::<_, String>(0)?,
                r.get::<_, i64>(1)?.max(0) as u64,
                r.get::<_, i64>(2)?.max(0) as u64,
                r.get::<_, i64>(3)?.max(0) as u64,
            ))
        })?;
        for row in rows {
            let (aid, total, bodies, indexed) = row?;
            acct_stats.insert(aid, (total, bodies, indexed));
        }
    }

    let configs = list_account_configs(conn)?;
    let mut accounts: Vec<AccountIndexCoverage> = configs
        .into_iter()
        .map(|cfg| {
            let (acct_msgs, acct_bodies, acct_indexed) = acct_stats
                .get(cfg.id.as_str())
                .copied()
                .unwrap_or((0, 0, 0));
            let acct_missing = acct_msgs.saturating_sub(acct_indexed);
            AccountIndexCoverage {
                account_id: cfg.id,
                display_name: cfg.display_name,
                message_count: acct_msgs,
                body_cached_count: acct_bodies,
                indexed_count: acct_indexed,
                missing_count: acct_missing,
                coverage_pct: compute_search_coverage_pct(acct_indexed, acct_msgs),
            }
        })
        .collect();
    accounts.sort_by(|a, b| {
        b.message_count
            .cmp(&a.message_count)
            .then_with(|| a.display_name.cmp(&b.display_name))
    });

    let (shadow_tables, fts_total_bytes, dbstat_available) = collect_shadow_table_stats(conn)?;

    let (integrity_ok, integrity_detail) = if run_integrity_check {
        let (ok, detail) = run_fts_integrity_check(conn);
        (Some(ok), detail)
    } else {
        (None, None)
    };

    let status = derive_search_index_status(drift_count, integrity_ok);

    Ok(SearchIndexHealthReport {
        status,
        tokenizer: FTS_INDEX_TOKENIZER.to_owned(),
        message_count,
        body_cached_count,
        fts_row_count,
        orphan_fts_count,
        missing_fts_count,
        drift_count,
        coverage_pct,
        fts_total_bytes,
        dbstat_available,
        integrity_ok,
        integrity_detail,
        accounts,
        shadow_tables,
        checked_at_ts: now_ts,
    })
}

/// Safely runs an FTS5 maintenance action (`integrity_check`, `rebuild`, or `optimize`)
/// and returns before/after health snapshots along with elapsed duration in milliseconds.
///
/// Note: `messages_fts` is a standalone contentful FTS5 table (not external-content),
/// so `Rebuild` atomically clears and repopulates it inside a SQLite transaction from
/// `messages` LEFT JOIN `message_bodies` to avoid dropping data or missing rows.
pub fn maintain_search_index(
    conn: &mut Connection,
    action: SearchIndexAction,
    now_ts: i64,
) -> StoreResult<SearchIndexMaintenanceResult> {
    let started = Instant::now();
    let before = compute_search_index_health(conn, false, now_ts)?;

    let (succeeded, message, run_after_integrity) = match action {
        SearchIndexAction::IntegrityCheck => {
            let (ok, detail) = run_fts_integrity_check(conn);
            (ok, detail, true)
        }
        SearchIndexAction::Rebuild => {
            let tx = conn.transaction()?;
            tx.execute("DELETE FROM messages_fts", [])?;
            let rebuilt_rows = tx.execute(
                "INSERT INTO messages_fts (
                     message_id, account_id, subject, from_name, from_addr, snippet, text_body
                 )
                 SELECT
                     m.id,
                     m.account_id,
                     m.subject,
                     COALESCE(m.from_name, ''),
                     m.from_addr,
                     m.snippet,
                     COALESCE(mb.text_body, '')
                 FROM messages m
                 LEFT JOIN message_bodies mb
                     ON mb.account_id = m.account_id
                    AND mb.message_id_key = COALESCE(NULLIF(TRIM(m.message_id_header), ''), m.id)",
                [],
            )?;
            tx.commit()?;
            (
                true,
                Some(format!("rebuilt {rebuilt_rows} indexed row(s)")),
                true,
            )
        }
        SearchIndexAction::Optimize => {
            match conn.execute(
                "INSERT INTO messages_fts(messages_fts) VALUES('optimize')",
                [],
            ) {
                Ok(_) => (
                    true,
                    Some("optimized FTS5 index segments".to_owned()),
                    false,
                ),
                Err(err) => (false, Some(err.to_string()), false),
            }
        }
    };

    let after = compute_search_index_health(conn, run_after_integrity, now_ts)?;
    let duration_ms = started.elapsed().as_millis().min(u64::MAX as u128) as u64;

    let final_succeeded = match action {
        SearchIndexAction::IntegrityCheck => after.integrity_ok.unwrap_or(succeeded),
        SearchIndexAction::Rebuild => succeeded && after.integrity_ok != Some(false),
        SearchIndexAction::Optimize => succeeded,
    };
    let final_message = if !final_succeeded {
        after.integrity_detail.clone().or(message)
    } else {
        message
    };

    Ok(SearchIndexMaintenanceResult {
        action,
        succeeded: final_succeeded,
        duration_ms,
        message: final_message,
        before,
        after,
    })
}
