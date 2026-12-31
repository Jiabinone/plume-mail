use super::list_account_configs;
use crate::StoreResult;
use plume_core::{AccountStorageSummary, StorageBreakdown, VacuumResult};
use rusqlite::Connection;

fn sqlite_file_and_wal_bytes(conn: &Connection, db_path: Option<&std::path::Path>) -> (u64, u64) {
    if let Some(path) = db_path {
        let db_bytes = std::fs::metadata(path).map(|m| m.len()).unwrap_or(0);
        let mut wal_os = path.as_os_str().to_os_string();
        wal_os.push("-wal");
        let wal_bytes = std::fs::metadata(std::path::PathBuf::from(wal_os))
            .map(|m| m.len())
            .unwrap_or(0);
        return (db_bytes, wal_bytes);
    }
    let page_count: u64 = conn
        .query_row("PRAGMA page_count", [], |r| r.get::<_, i64>(0))
        .unwrap_or(0)
        .max(0) as u64;
    let page_size: u64 = conn
        .query_row("PRAGMA page_size", [], |r| r.get::<_, i64>(0))
        .unwrap_or(4096)
        .max(0) as u64;
    (page_count.saturating_mul(page_size), 0)
}

fn scan_regular_files_recursive(dir: &std::path::Path) -> (u64, u64) {
    let mut count = 0u64;
    let mut bytes = 0u64;
    let Ok(entries) = std::fs::read_dir(dir) else {
        return (0, 0);
    };
    for entry in entries.flatten() {
        let path = entry.path();
        let Ok(meta) = std::fs::symlink_metadata(&path) else {
            continue;
        };
        if meta.file_type().is_symlink() {
            continue;
        }
        if meta.file_type().is_file() {
            count = count.saturating_add(1);
            bytes = bytes.saturating_add(meta.len());
        } else if meta.file_type().is_dir() {
            let (c, b) = scan_regular_files_recursive(&path);
            count = count.saturating_add(c);
            bytes = bytes.saturating_add(b);
        }
    }
    (count, bytes)
}

/// Computes local SQLite, WAL, cached body, cached attachment, AI cache, and per-account
/// storage metrics without modifying any database rows or files.
pub fn compute_storage_breakdown(
    conn: &mut Connection,
    db_path: Option<&std::path::Path>,
    attachment_cache_dir: Option<&std::path::Path>,
) -> StoreResult<StorageBreakdown> {
    let (db_bytes, wal_bytes) = sqlite_file_and_wal_bytes(conn, db_path);

    let message_count: u64 = conn
        .query_row("SELECT COUNT(*) FROM messages", [], |r| r.get::<_, i64>(0))?
        .max(0) as u64;

    let (cached_body_count, cached_body_bytes): (u64, u64) = conn.query_row(
        "SELECT COUNT(*), COALESCE(SUM(LENGTH(CAST(text_body AS BLOB)) + COALESCE(LENGTH(CAST(html_body AS BLOB)), 0)), 0)
         FROM message_bodies",
        [],
        |r| {
            Ok((
                r.get::<_, i64>(0)?.max(0) as u64,
                r.get::<_, i64>(1)?.max(0) as u64,
            ))
        },
    )?;

    let (ai_cache_count, ai_cache_bytes): (u64, u64) = conn.query_row(
        "SELECT COUNT(*), COALESCE(SUM(LENGTH(CAST(content_json AS BLOB)) + LENGTH(CAST(cache_key AS BLOB))), 0)
         FROM ai_cache",
        [],
        |r| {
            Ok((
                r.get::<_, i64>(0)?.max(0) as u64,
                r.get::<_, i64>(1)?.max(0) as u64,
            ))
        },
    )?;

    let mut per_account_cache: std::collections::HashMap<String, (u64, u64)> =
        std::collections::HashMap::new();
    let mut cached_attachment_count = 0u64;
    let mut cached_attachment_bytes = 0u64;

    if let Some(cache_root) = attachment_cache_dir
        && cache_root.exists()
        && let Ok(entries) = std::fs::read_dir(cache_root)
    {
        for entry in entries.flatten() {
            let path = entry.path();
            let Ok(meta) = std::fs::symlink_metadata(&path) else {
                continue;
            };
            if meta.file_type().is_symlink() {
                continue;
            }
            if meta.file_type().is_file() {
                cached_attachment_count = cached_attachment_count.saturating_add(1);
                cached_attachment_bytes = cached_attachment_bytes.saturating_add(meta.len());
            } else if meta.file_type().is_dir() {
                let (c, b) = scan_regular_files_recursive(&path);
                cached_attachment_count = cached_attachment_count.saturating_add(c);
                cached_attachment_bytes = cached_attachment_bytes.saturating_add(b);
                if let Some(acct_key) = entry.file_name().to_str() {
                    let slot = per_account_cache
                        .entry(acct_key.to_owned())
                        .or_insert((0, 0));
                    slot.0 = slot.0.saturating_add(c);
                    slot.1 = slot.1.saturating_add(b);
                }
            }
        }
    }

    let mut msg_counts: std::collections::HashMap<String, u64> = std::collections::HashMap::new();
    {
        let mut stmt =
            conn.prepare("SELECT account_id, COUNT(*) FROM messages GROUP BY account_id")?;
        let rows = stmt.query_map([], |r| {
            Ok((r.get::<_, String>(0)?, r.get::<_, i64>(1)?.max(0) as u64))
        })?;
        for row in rows {
            let (aid, cnt) = row?;
            msg_counts.insert(aid, cnt);
        }
    }

    let mut body_sizes: std::collections::HashMap<String, u64> = std::collections::HashMap::new();
    {
        let mut stmt = conn.prepare(
            "SELECT account_id, COALESCE(SUM(LENGTH(CAST(text_body AS BLOB)) + COALESCE(LENGTH(CAST(html_body AS BLOB)), 0)), 0)
             FROM message_bodies
             GROUP BY account_id",
        )?;
        let rows = stmt.query_map([], |r| {
            Ok((r.get::<_, String>(0)?, r.get::<_, i64>(1)?.max(0) as u64))
        })?;
        for row in rows {
            let (aid, sz) = row?;
            body_sizes.insert(aid, sz);
        }
    }

    let configs = list_account_configs(conn)?;
    let mut accounts: Vec<AccountStorageSummary> = configs
        .into_iter()
        .map(|cfg| {
            let aid = cfg.id.as_str().to_owned();
            let (att_cnt, att_bytes) = per_account_cache.get(&aid).copied().unwrap_or((0, 0));
            AccountStorageSummary {
                account_id: cfg.id,
                display_name: cfg.display_name,
                email: cfg.email.address,
                message_count: msg_counts.get(&aid).copied().unwrap_or(0),
                body_bytes: body_sizes.get(&aid).copied().unwrap_or(0),
                attachment_count: att_cnt,
                attachment_bytes: att_bytes,
            }
        })
        .collect();
    accounts.sort_by(|a, b| {
        let total_a = a.body_bytes.saturating_add(a.attachment_bytes);
        let total_b = b.body_bytes.saturating_add(b.attachment_bytes);
        total_b
            .cmp(&total_a)
            .then_with(|| a.display_name.cmp(&b.display_name))
    });

    let sqlite_total = db_bytes.saturating_add(wal_bytes);
    let metadata_and_index_bytes =
        sqlite_total.saturating_sub(cached_body_bytes.saturating_add(ai_cache_bytes));
    let total_disk_bytes = sqlite_total.saturating_add(cached_attachment_bytes);

    Ok(StorageBreakdown {
        db_bytes,
        wal_bytes,
        total_disk_bytes,
        message_count,
        cached_body_count,
        cached_body_bytes,
        cached_attachment_count,
        cached_attachment_bytes,
        ai_cache_count,
        ai_cache_bytes,
        metadata_and_index_bytes,
        accounts,
    })
}

fn prune_attachment_cache_recursive(
    dir: &std::path::Path,
    older_than_days: u32,
    cutoff_ts: i64,
    is_root: bool,
) -> (u64, u64) {
    let mut pruned = 0u64;
    let mut reclaimed = 0u64;
    let Ok(entries) = std::fs::read_dir(dir) else {
        return (0, 0);
    };
    for entry in entries.flatten() {
        let path = entry.path();
        let Ok(meta) = std::fs::symlink_metadata(&path) else {
            continue;
        };
        if meta.file_type().is_symlink() {
            continue;
        }
        if meta.file_type().is_file() {
            let len = meta.len();
            let should_delete = if older_than_days == 0 {
                true
            } else {
                let mtime_ts = meta
                    .modified()
                    .ok()
                    .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
                    .map(|d| d.as_secs() as i64)
                    .unwrap_or(0);
                mtime_ts <= cutoff_ts
            };
            if should_delete && std::fs::remove_file(&path).is_ok() {
                pruned = pruned.saturating_add(1);
                reclaimed = reclaimed.saturating_add(len);
            }
        } else if meta.file_type().is_dir() {
            let (p, r) = prune_attachment_cache_recursive(&path, older_than_days, cutoff_ts, false);
            pruned = pruned.saturating_add(p);
            reclaimed = reclaimed.saturating_add(r);
        }
    }
    if !is_root {
        let _ = std::fs::remove_dir(dir);
    }
    (pruned, reclaimed)
}

/// Prunes locally cached attachment files older than `older_than_days` (or all cached files
/// when `older_than_days == 0`). Never touches SQLite `message_attachments` metadata rows.
pub fn prune_attachment_cache(
    attachment_cache_dir: &std::path::Path,
    older_than_days: u32,
    now_ts: i64,
) -> StoreResult<(u64, u64)> {
    if !attachment_cache_dir.exists() {
        return Ok((0, 0));
    }
    let cutoff_ts = now_ts.saturating_sub(i64::from(older_than_days).saturating_mul(86_400));
    Ok(prune_attachment_cache_recursive(
        attachment_cache_dir,
        older_than_days,
        cutoff_ts,
        true,
    ))
}

/// Removes all rows from `ai_cache` and returns `(cleared_entries, estimated_reclaimed_bytes)`.
pub fn clear_ai_cache(conn: &mut Connection) -> StoreResult<(u64, u64)> {
    let (count, bytes): (u64, u64) = conn.query_row(
        "SELECT COUNT(*), COALESCE(SUM(LENGTH(CAST(content_json AS BLOB)) + LENGTH(CAST(cache_key AS BLOB))), 0)
         FROM ai_cache",
        [],
        |r| {
            Ok((
                r.get::<_, i64>(0)?.max(0) as u64,
                r.get::<_, i64>(1)?.max(0) as u64,
            ))
        },
    )?;
    conn.execute("DELETE FROM ai_cache", [])?;
    Ok((count, bytes))
}

/// Checkpoints the WAL and runs SQLite `VACUUM` to reclaim fragmented database pages.
pub fn vacuum_database(
    conn: &mut Connection,
    db_path: Option<&std::path::Path>,
) -> StoreResult<VacuumResult> {
    let (before_db, before_wal) = sqlite_file_and_wal_bytes(conn, db_path);
    let before_bytes = before_db.saturating_add(before_wal);

    conn.execute_batch(
        "PRAGMA wal_checkpoint(TRUNCATE);
         VACUUM;
         PRAGMA wal_checkpoint(TRUNCATE);",
    )?;

    let (after_db, after_wal) = sqlite_file_and_wal_bytes(conn, db_path);
    let after_bytes = after_db.saturating_add(after_wal);
    let reclaimed_bytes = before_bytes.saturating_sub(after_bytes);

    Ok(VacuumResult {
        before_bytes,
        after_bytes,
        reclaimed_bytes,
    })
}
