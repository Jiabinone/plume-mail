#![forbid(unsafe_code)]

use super::body_cache_key;
use crate::StoreResult;
use plume_core::{
    AccountId, EvictMessageCacheResult, MessageId, StorageHeavyMessage, StorageHeavySender,
    StorageSpaceHogsReport,
};
use rusqlite::{Connection, OptionalExtension, params};
use std::collections::HashSet;
use std::path::{Component, Path};

const DEFAULT_LIMIT: usize = 10;
const MAX_LIMIT: usize = 50;

/// Computes the top heaviest locally cached messages and senders ranked by
/// `body_bytes + attachment_bytes` (descending), optionally scoped to one account.
pub fn compute_storage_space_hogs(
    conn: &mut Connection,
    account_id: Option<&AccountId>,
    limit: usize,
) -> StoreResult<StorageSpaceHogsReport> {
    let effective_limit = if limit == 0 {
        DEFAULT_LIMIT
    } else {
        limit.clamp(1, MAX_LIMIT)
    } as i64;
    let account_filter = account_id
        .map(|id| id.as_str().trim())
        .filter(|s| !s.is_empty());

    let mut msg_stmt = conn.prepare(
        "WITH att_agg AS (
             SELECT
                 message_id,
                 COALESCE(SUM(size_bytes), 0) AS att_bytes,
                 COUNT(*) AS att_count
             FROM message_attachments
             GROUP BY message_id
         ),
         msg_sizes AS (
             SELECT
                 m.id AS message_id,
                 m.account_id AS account_id,
                 m.subject AS subject,
                 m.from_addr AS from_addr,
                 m.from_name AS from_name,
                 m.date_ts AS date_ts,
                 COALESCE(
                     LENGTH(CAST(mb.text_body AS BLOB)) + COALESCE(LENGTH(CAST(mb.html_body AS BLOB)), 0),
                     0
                 ) AS body_bytes,
                 COALESCE(a.att_bytes, 0) AS attachment_bytes,
                 COALESCE(a.att_count, 0) AS attachment_count
             FROM messages m
             LEFT JOIN message_bodies mb
                 ON mb.account_id = m.account_id
                AND mb.message_id_key = COALESCE(NULLIF(TRIM(m.message_id_header), ''), m.id)
             LEFT JOIN att_agg a
                 ON a.message_id = m.id
             WHERE (?1 IS NULL OR m.account_id = ?1)
         )
         SELECT
             message_id,
             account_id,
             subject,
             from_addr,
             from_name,
             date_ts,
             body_bytes,
             attachment_bytes,
             attachment_count,
             (body_bytes + attachment_bytes) AS total_bytes
         FROM msg_sizes
         WHERE (body_bytes + attachment_bytes) > 0
         ORDER BY total_bytes DESC, date_ts DESC, message_id ASC
         LIMIT ?2",
    )?;

    let top_messages: Vec<StorageHeavyMessage> = msg_stmt
        .query_map(params![account_filter, effective_limit], |r| {
            let from_name: Option<String> = r.get(4)?;
            Ok(StorageHeavyMessage {
                message_id: r.get(0)?,
                account_id: r.get(1)?,
                subject: r.get(2)?,
                from_address: r.get(3)?,
                from_name: from_name.filter(|s| !s.trim().is_empty()),
                date_ts: r.get(5)?,
                body_bytes: r.get::<_, i64>(6)?.max(0) as u64,
                attachment_bytes: r.get::<_, i64>(7)?.max(0) as u64,
                attachment_count: r.get::<_, i64>(8)?.max(0) as u64,
                total_bytes: r.get::<_, i64>(9)?.max(0) as u64,
            })
        })?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    drop(msg_stmt);

    let mut sender_stmt = conn.prepare(
        "WITH att_agg AS (
             SELECT
                 message_id,
                 COALESCE(SUM(size_bytes), 0) AS att_bytes,
                 COUNT(*) AS att_count
             FROM message_attachments
             GROUP BY message_id
         ),
         msg_sizes AS (
             SELECT
                 LOWER(TRIM(m.from_addr)) AS sender_address,
                 NULLIF(TRIM(m.from_name), '') AS sender_name,
                 COALESCE(
                     LENGTH(CAST(mb.text_body AS BLOB)) + COALESCE(LENGTH(CAST(mb.html_body AS BLOB)), 0),
                     0
                 ) AS body_bytes,
                 COALESCE(a.att_bytes, 0) AS attachment_bytes,
                 COALESCE(a.att_count, 0) AS attachment_count
             FROM messages m
             LEFT JOIN message_bodies mb
                 ON mb.account_id = m.account_id
                AND mb.message_id_key = COALESCE(NULLIF(TRIM(m.message_id_header), ''), m.id)
             LEFT JOIN att_agg a
                 ON a.message_id = m.id
             WHERE (?1 IS NULL OR m.account_id = ?1)
         )
         SELECT
             sender_address,
             MAX(sender_name) AS sender_name,
             COUNT(*) AS message_count,
             COALESCE(SUM(attachment_count), 0) AS attachment_count,
             COALESCE(SUM(body_bytes + attachment_bytes), 0) AS total_bytes
         FROM msg_sizes
         WHERE (body_bytes + attachment_bytes) > 0
           AND sender_address <> ''
         GROUP BY sender_address
         ORDER BY total_bytes DESC, message_count DESC, sender_address ASC
         LIMIT ?2",
    )?;

    let top_senders: Vec<StorageHeavySender> = sender_stmt
        .query_map(params![account_filter, effective_limit], |r| {
            let sender_name: Option<String> = r.get(1)?;
            Ok(StorageHeavySender {
                sender_address: r.get(0)?,
                sender_name: sender_name.filter(|s| !s.trim().is_empty()),
                message_count: r.get::<_, i64>(2)?.max(0) as u64,
                attachment_count: r.get::<_, i64>(3)?.max(0) as u64,
                total_bytes: r.get::<_, i64>(4)?.max(0) as u64,
            })
        })?
        .collect::<rusqlite::Result<Vec<_>>>()?;

    let total_reclaimable_bytes = top_messages
        .iter()
        .fold(0u64, |acc, item| acc.saturating_add(item.total_bytes));

    Ok(StorageSpaceHogsReport {
        top_messages,
        top_senders,
        total_reclaimable_bytes,
    })
}

/// Validates that a cache path segment is a single normal path component
/// (rejecting empty strings, `.`, `..`, path separators, and control characters).
fn sanitize_cache_segment(raw: &str) -> Option<&str> {
    if raw.is_empty()
        || raw == "."
        || raw == ".."
        || raw.contains('/')
        || raw.contains('\\')
        || raw.chars().any(char::is_control)
    {
        return None;
    }
    let mut comps = Path::new(raw).components();
    match (comps.next(), comps.next()) {
        (Some(Component::Normal(_)), None) => Some(raw),
        _ => None,
    }
}

/// Matches the FNV-1a 64-bit attachment cache filename computed in `plume-daemon`.
pub(crate) fn attachment_cache_filename(message_id: &str, part_id: &str) -> String {
    let mut h: u64 = 0xcbf29ce484222325;
    for &b in message_id.as_bytes() {
        h ^= u64::from(b);
        h = h.wrapping_mul(0x100000001b3);
    }
    h ^= u64::from(b':');
    h = h.wrapping_mul(0x100000001b3);
    for &b in part_id.as_bytes() {
        h ^= u64::from(b);
        h = h.wrapping_mul(0x100000001b3);
    }
    format!("{h:016x}.bin")
}

/// Removes a regular file or directory tree without following symlinks.
/// Returns total reclaimed regular-file bytes.
fn remove_regular_path_no_symlinks(path: &Path) -> u64 {
    let Ok(meta) = std::fs::symlink_metadata(path) else {
        return 0;
    };
    if meta.file_type().is_symlink() {
        return 0;
    }
    if meta.file_type().is_file() {
        let len = meta.len();
        return if std::fs::remove_file(path).is_ok() {
            len
        } else {
            0
        };
    }
    if meta.file_type().is_dir() {
        let mut reclaimed = 0u64;
        if let Ok(entries) = std::fs::read_dir(path) {
            for entry in entries.flatten() {
                reclaimed =
                    reclaimed.saturating_add(remove_regular_path_no_symlinks(&entry.path()));
            }
        }
        let _ = std::fs::remove_dir(path);
        return reclaimed;
    }
    0
}

fn evict_message_disk_cache(
    cache_root: &Path,
    account_id: &str,
    message_id: &str,
    part_ids: &[String],
) -> u64 {
    let Ok(root_meta) = std::fs::symlink_metadata(cache_root) else {
        return 0;
    };
    if root_meta.file_type().is_symlink() || !root_meta.file_type().is_dir() {
        return 0;
    }

    let mut reclaimed = 0u64;

    if let Some(safe_acct) = sanitize_cache_segment(account_id) {
        let acct_dir = cache_root.join(safe_acct);
        if let Ok(acct_meta) = std::fs::symlink_metadata(&acct_dir)
            && !acct_meta.file_type().is_symlink()
            && acct_meta.file_type().is_dir()
        {
            for part_id in part_ids {
                let hashed_name = attachment_cache_filename(message_id, part_id);
                let hashed_path = acct_dir.join(hashed_name);
                reclaimed = reclaimed.saturating_add(remove_regular_path_no_symlinks(&hashed_path));
            }
            if let Some(safe_msg) = sanitize_cache_segment(message_id) {
                let msg_path = acct_dir.join(safe_msg);
                reclaimed = reclaimed.saturating_add(remove_regular_path_no_symlinks(&msg_path));
            }
        }
    }

    if let Some(safe_msg) = sanitize_cache_segment(message_id) {
        let direct_msg_path = cache_root.join(safe_msg);
        reclaimed = reclaimed.saturating_add(remove_regular_path_no_symlinks(&direct_msg_path));
    }

    reclaimed
}

struct MessageCacheTarget {
    message_id: String,
    account_id: String,
    part_ids: Vec<String>,
    body_evicted: bool,
}

/// Evicts local cached bodies (`message_bodies`) and cached attachment files on disk
/// for the specified message IDs, while preserving `messages` metadata and
/// `message_attachments` index rows so emails remain searchable and re-downloadable.
pub fn evict_message_cache(
    conn: &mut Connection,
    attachment_cache_dir: Option<&Path>,
    message_ids: &[MessageId],
) -> StoreResult<EvictMessageCacheResult> {
    if message_ids.is_empty() {
        return Ok(EvictMessageCacheResult::default());
    }

    let mut seen = HashSet::new();
    let mut unique_ids = Vec::new();
    for id in message_ids {
        let trimmed = id.as_str().trim();
        if !trimmed.is_empty() && seen.insert(trimmed.to_owned()) {
            unique_ids.push(MessageId::new(trimmed));
        }
    }

    if unique_ids.is_empty() {
        return Ok(EvictMessageCacheResult::default());
    }

    let mut reclaimed_body_bytes = 0u64;
    let mut targets: Vec<MessageCacheTarget> = Vec::with_capacity(unique_ids.len());

    let tx = conn.transaction()?;
    for msg_id in &unique_ids {
        let msg_row: Option<(String, Option<String>)> = tx
            .query_row(
                "SELECT account_id, message_id_header FROM messages WHERE id = ?1",
                params![msg_id.as_str()],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )
            .optional()?;

        let Some((account_id, message_id_header)) = msg_row else {
            continue;
        };

        let body_key = body_cache_key(message_id_header.as_deref(), msg_id);
        let body_bytes: Option<i64> = tx
            .query_row(
                "SELECT LENGTH(CAST(text_body AS BLOB)) + COALESCE(LENGTH(CAST(html_body AS BLOB)), 0)
                 FROM message_bodies
                 WHERE account_id = ?1 AND message_id_key = ?2",
                params![account_id.as_str(), body_key.as_str()],
                |r| r.get(0),
            )
            .optional()?;

        let mut body_evicted = false;
        if let Some(bytes) = body_bytes {
            let deleted = tx.execute(
                "DELETE FROM message_bodies WHERE account_id = ?1 AND message_id_key = ?2",
                params![account_id.as_str(), body_key.as_str()],
            )?;
            if deleted > 0 {
                body_evicted = true;
                reclaimed_body_bytes = reclaimed_body_bytes.saturating_add(bytes.max(0) as u64);
            }
        }

        let part_ids: Vec<String> = {
            let mut part_stmt =
                tx.prepare("SELECT part_id FROM message_attachments WHERE message_id = ?1")?;
            let mapped =
                part_stmt.query_map(params![msg_id.as_str()], |r| r.get::<_, String>(0))?;
            mapped.collect::<rusqlite::Result<Vec<_>>>()?
        };

        targets.push(MessageCacheTarget {
            message_id: msg_id.as_str().to_owned(),
            account_id,
            part_ids,
            body_evicted,
        });
    }
    tx.commit()?;

    let mut evicted_messages = 0u64;
    let mut reclaimed_attachment_bytes = 0u64;

    for target in &targets {
        let att_reclaimed = if let Some(cache_dir) = attachment_cache_dir {
            evict_message_disk_cache(
                cache_dir,
                &target.account_id,
                &target.message_id,
                &target.part_ids,
            )
        } else {
            0
        };
        reclaimed_attachment_bytes = reclaimed_attachment_bytes.saturating_add(att_reclaimed);
        if target.body_evicted || att_reclaimed > 0 {
            evicted_messages = evicted_messages.saturating_add(1);
        }
    }

    Ok(EvictMessageCacheResult {
        evicted_messages,
        reclaimed_body_bytes,
        reclaimed_attachment_bytes,
    })
}
