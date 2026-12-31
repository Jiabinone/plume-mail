#![forbid(unsafe_code)]

use super::{escape_like, map_message_summary, now_unix};
use crate::{StoreError, StoreResult};
use plume_core::{
    MessageSummary, RETENTION_PREVIEW_MAX_SAMPLES, RetentionAction, RetentionPolicy,
    RetentionPreview, RetentionRunResult, RetentionScope, clamp_retention_days,
    normalize_retention_policy,
};
use rusqlite::{Connection, OptionalExtension, Row, params, params_from_iter};
use std::collections::HashMap;

const INBOX_RETENTION_FILTER_SQL: &str = "m.is_draft = 0
    AND (
        lower(m.folder_path) = 'inbox'
        OR EXISTS (
            SELECT 1 FROM folders f
            WHERE f.account_id = m.account_id
              AND f.path = m.folder_path
              AND f.special_use = 'inbox'
        )
    )
    AND NOT EXISTS (
        SELECT 1 FROM folders f
        WHERE f.account_id = m.account_id
          AND f.path = m.folder_path
          AND f.special_use IN ('trash', 'junk', 'sent', 'drafts', 'archive', 'all')
    )
    AND lower(m.folder_path) NOT LIKE '%trash%'
    AND lower(m.folder_path) NOT LIKE '%deleted%'
    AND lower(m.folder_path) NOT LIKE '%bin%'
    AND lower(m.folder_path) NOT LIKE '%spam%'
    AND lower(m.folder_path) NOT LIKE '%junk%'
    AND lower(m.folder_path) NOT LIKE '%sent%'
    AND lower(m.folder_path) NOT LIKE '%draft%'
    AND lower(m.folder_path) NOT LIKE '%archive%'
    AND lower(m.folder_path) NOT LIKE '%all mail%'
    AND m.folder_path NOT LIKE '%已删除%'
    AND m.folder_path NOT LIKE '%废纸篓%'
    AND m.folder_path NOT LIKE '%垃圾%'
    AND m.folder_path NOT LIKE '%草稿%'
    AND m.folder_path NOT LIKE '%已发送%'
    AND m.folder_path NOT LIKE '%归档%'";

fn map_retention_policy(r: &Row<'_>) -> rusqlite::Result<RetentionPolicy> {
    let scope_kind: String = r.get(3)?;
    let scope_value: String = r.get(4)?;
    let scope =
        RetentionScope::from_db(&scope_kind, &scope_value).unwrap_or(RetentionScope::Promotions);
    let action_str: String = r.get(10)?;
    let action = RetentionAction::parse_loose(&action_str).unwrap_or(RetentionAction::Archive);
    let older_than_raw: i64 = r.get(5)?;
    let older_than_days = clamp_retention_days(u32::try_from(older_than_raw.max(1)).unwrap_or(1));

    Ok(RetentionPolicy {
        id: r.get(0)?,
        name: r.get(1)?,
        enabled: r.get::<_, i32>(2)? != 0,
        scope,
        older_than_days,
        only_if_read: r.get::<_, i32>(6)? != 0,
        exclude_starred: r.get::<_, i32>(7)? != 0,
        exclude_pinned: r.get::<_, i32>(8)? != 0,
        exclude_vip: r.get::<_, i32>(9)? != 0,
        action,
        last_run_ts: r.get(11)?,
        last_matched_count: r.get::<_, i64>(12)?.max(0) as u64,
        created_at_ts: r.get(13)?,
        updated_at_ts: r.get(14)?,
    })
}

pub fn list_retention_policies(conn: &Connection) -> StoreResult<Vec<RetentionPolicy>> {
    let mut stmt = conn.prepare(
        "SELECT id, name, enabled, scope_kind, scope_value, older_than_days,
                only_if_read, exclude_starred, exclude_pinned, exclude_vip,
                action, last_run_ts, last_matched_count, created_at_ts, updated_at_ts
         FROM retention_policies
         ORDER BY created_at_ts ASC, id ASC",
    )?;
    let rows = stmt.query_map([], map_retention_policy)?;
    let mut out = Vec::new();
    for row in rows {
        out.push(row?);
    }
    Ok(out)
}

pub fn get_retention_policy(conn: &Connection, policy_id: &str) -> StoreResult<RetentionPolicy> {
    conn.query_row(
        "SELECT id, name, enabled, scope_kind, scope_value, older_than_days,
                only_if_read, exclude_starred, exclude_pinned, exclude_vip,
                action, last_run_ts, last_matched_count, created_at_ts, updated_at_ts
         FROM retention_policies
         WHERE id = ?1",
        params![policy_id],
        map_retention_policy,
    )
    .optional()?
    .ok_or_else(|| StoreError::NotFound(format!("retention policy '{policy_id}'")))
}

pub fn upsert_retention_policy(
    conn: &mut Connection,
    policy: &RetentionPolicy,
    now_ts: Option<i64>,
) -> StoreResult<RetentionPolicy> {
    let mut normalized = normalize_retention_policy(policy).map_err(StoreError::InvalidState)?;
    let now = now_ts.unwrap_or_else(now_unix);

    let id = if normalized.id.is_empty() {
        uuid::Uuid::new_v4().to_string()
    } else {
        normalized.id.clone()
    };

    let existing: Option<(Option<i64>, u64, i64)> = conn
        .query_row(
            "SELECT last_run_ts, last_matched_count, created_at_ts
             FROM retention_policies
             WHERE id = ?1",
            params![&id],
            |r| Ok((r.get(0)?, r.get::<_, i64>(1)?.max(0) as u64, r.get(2)?)),
        )
        .optional()?;

    let (last_run_ts, last_matched_count, created_at_ts) = match existing {
        Some((prev_run, prev_matched, prev_created)) => (prev_run, prev_matched, prev_created),
        None => (
            normalized.last_run_ts,
            normalized.last_matched_count,
            if normalized.created_at_ts > 0 {
                normalized.created_at_ts
            } else {
                now
            },
        ),
    };

    normalized.id = id;
    normalized.last_run_ts = last_run_ts;
    normalized.last_matched_count = last_matched_count;
    normalized.created_at_ts = created_at_ts;
    normalized.updated_at_ts = now;

    conn.execute(
        "INSERT OR REPLACE INTO retention_policies (
             id, name, enabled, scope_kind, scope_value, older_than_days,
             only_if_read, exclude_starred, exclude_pinned, exclude_vip,
             action, last_run_ts, last_matched_count, created_at_ts, updated_at_ts
         ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15)",
        params![
            &normalized.id,
            &normalized.name,
            i32::from(normalized.enabled),
            normalized.scope.kind_str(),
            normalized.scope.value_str(),
            i64::from(normalized.older_than_days),
            i32::from(normalized.only_if_read),
            i32::from(normalized.exclude_starred),
            i32::from(normalized.exclude_pinned),
            i32::from(normalized.exclude_vip),
            normalized.action.as_str(),
            normalized.last_run_ts,
            normalized.last_matched_count as i64,
            normalized.created_at_ts,
            normalized.updated_at_ts,
        ],
    )?;

    Ok(normalized)
}

pub fn delete_retention_policy(conn: &mut Connection, policy_id: &str) -> StoreResult<bool> {
    let trimmed = policy_id.trim();
    if trimmed.is_empty() {
        return Err(StoreError::InvalidState(
            "policy_id must not be empty".to_owned(),
        ));
    }
    let deleted = conn.execute(
        "DELETE FROM retention_policies WHERE id = ?1",
        params![trimmed],
    )?;
    Ok(deleted > 0)
}

fn build_policy_where_clause(
    policy: &RetentionPolicy,
    now_ts: i64,
) -> (String, Vec<rusqlite::types::Value>) {
    let cutoff_ts = now_ts.saturating_sub(i64::from(policy.older_than_days) * 86_400);
    let mut clauses = vec![
        INBOX_RETENTION_FILTER_SQL.to_owned(),
        "m.date_ts <= ?1".to_owned(),
    ];
    let mut bind_vals = vec![rusqlite::types::Value::Integer(cutoff_ts)];

    match &policy.scope {
        RetentionScope::Otp => {
            clauses.push("m.otp_code IS NOT NULL AND trim(m.otp_code) != ''".to_owned());
        }
        RetentionScope::Promotions => {
            clauses.push("m.mail_category = 'promotions'".to_owned());
        }
        RetentionScope::Newsletters => {
            clauses.push("m.mail_category = 'newsletters'".to_owned());
        }
        RetentionScope::Notifications => {
            clauses.push("m.mail_category = 'updates'".to_owned());
        }
        RetentionScope::SenderDomain { domain } => {
            let escaped = escape_like(&domain.to_ascii_lowercase());
            let exact_pattern = format!("%@{escaped}");
            let sub_pattern = format!("%@%.{escaped}");
            let idx_exact = bind_vals.len() + 1;
            let idx_sub = bind_vals.len() + 2;
            bind_vals.push(rusqlite::types::Value::Text(exact_pattern));
            bind_vals.push(rusqlite::types::Value::Text(sub_pattern));
            clauses.push(format!(
                "(lower(trim(m.from_addr)) LIKE ?{idx_exact} ESCAPE '\\' \
                  OR lower(trim(m.from_addr)) LIKE ?{idx_sub} ESCAPE '\\')"
            ));
        }
    }

    if policy.only_if_read {
        clauses.push("m.is_read = 1".to_owned());
    }
    if policy.exclude_starred {
        clauses.push("m.is_starred = 0".to_owned());
    }
    if policy.exclude_pinned {
        clauses.push("m.is_pinned = 0".to_owned());
    }
    if policy.exclude_vip {
        clauses.push(
            "NOT EXISTS (
                SELECT 1 FROM sender_preferences sp
                WHERE sp.sender_addr = lower(trim(m.from_addr))
                  AND sp.is_vip = 1
            )"
            .to_owned(),
        );
    }

    (clauses.join(" AND "), bind_vals)
}

pub fn preview_retention_policy(
    conn: &Connection,
    policy_id: &str,
    now_ts: i64,
    sample_limit: usize,
) -> StoreResult<RetentionPreview> {
    let policy = get_retention_policy(conn, policy_id)?;
    let (where_sql, bind_vals) = build_policy_where_clause(&policy, now_ts);

    let count_sql = format!("SELECT COUNT(*) FROM messages m WHERE {where_sql}");
    let matched_count: u64 = conn
        .query_row(&count_sql, params_from_iter(bind_vals.iter()), |r| {
            r.get::<_, i64>(0)
        })?
        .max(0) as u64;

    let clamped_limit = sample_limit.min(RETENTION_PREVIEW_MAX_SAMPLES);
    if clamped_limit == 0 || matched_count == 0 {
        return Ok(RetentionPreview {
            policy_id: policy.id,
            matched_count,
            sample_messages: Vec::new(),
        });
    }

    let mut sample_binds = bind_vals;
    sample_binds.push(rusqlite::types::Value::Integer(clamped_limit as i64));
    let limit_idx = sample_binds.len();

    let sample_sql = format!(
        "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
                m.from_name, m.from_addr, m.to_json, m.date_ts, m.snippet, m.is_read, m.is_starred, m.is_draft,
                m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service,
                m.mail_category, m.category_source, m.list_unsubscribe_url, m.list_unsubscribe_mailto, m.list_unsubscribe_post,
                EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(m.from_addr)) AND sp.is_vip = 1) AS is_vip,
                m.is_pinned
         FROM messages m
         WHERE {where_sql}
         ORDER BY m.date_ts ASC, m.id ASC
         LIMIT ?{limit_idx}"
    );

    let mut stmt = conn.prepare(&sample_sql)?;
    let rows = stmt.query_map(params_from_iter(sample_binds.iter()), map_message_summary)?;
    let mut sample_messages: Vec<MessageSummary> = Vec::new();
    for row in rows {
        sample_messages.push(row?);
    }

    Ok(RetentionPreview {
        policy_id: policy.id,
        matched_count,
        sample_messages,
    })
}

fn resolve_target_folder_tx(
    tx: &rusqlite::Transaction<'_>,
    account_id: &str,
    action: RetentionAction,
    cache: &mut HashMap<String, String>,
) -> StoreResult<String> {
    if let Some(cached) = cache.get(account_id) {
        return Ok(cached.clone());
    }

    let resolved: Option<String> = match action {
        RetentionAction::Archive => {
            let by_special = tx
                .query_row(
                    "SELECT path FROM folders
                     WHERE account_id = ?1 AND special_use IN ('archive', 'all')
                     ORDER BY CASE WHEN special_use = 'archive' THEN 0 ELSE 1 END
                     LIMIT 1",
                    params![account_id],
                    |r| r.get(0),
                )
                .optional()?;
            match by_special {
                Some(p) => Some(p),
                None => tx
                    .query_row(
                        "SELECT path FROM folders
                         WHERE account_id = ?1
                           AND (lower(path) LIKE '%archive%'
                                OR lower(path) LIKE '%all mail%'
                                OR path LIKE '%归档%')
                         ORDER BY CASE WHEN lower(path) LIKE '%archive%' THEN 0 ELSE 1 END
                         LIMIT 1",
                        params![account_id],
                        |r| r.get(0),
                    )
                    .optional()?,
            }
        }
        RetentionAction::Trash => {
            let by_special = tx
                .query_row(
                    "SELECT path FROM folders
                     WHERE account_id = ?1 AND special_use = 'trash'
                     LIMIT 1",
                    params![account_id],
                    |r| r.get(0),
                )
                .optional()?;
            match by_special {
                Some(p) => Some(p),
                None => tx
                    .query_row(
                        "SELECT path FROM folders
                         WHERE account_id = ?1
                           AND (lower(path) LIKE '%trash%'
                                OR lower(path) LIKE '%deleted%'
                                OR lower(path) LIKE '%bin%'
                                OR path LIKE '%已删除%'
                                OR path LIKE '%废纸篓%')
                         LIMIT 1",
                        params![account_id],
                        |r| r.get(0),
                    )
                    .optional()?,
            }
        }
    };

    let fallback = match action {
        RetentionAction::Archive => "Archive",
        RetentionAction::Trash => "Trash",
    };
    let path = resolved.unwrap_or_else(|| fallback.to_owned());
    cache.insert(account_id.to_owned(), path.clone());
    Ok(path)
}

pub fn execute_retention_policy(
    conn: &mut Connection,
    policy_id: &str,
    now_ts: i64,
) -> StoreResult<RetentionRunResult> {
    let policy = get_retention_policy(conn, policy_id)?;
    let (where_sql, bind_vals) = build_policy_where_clause(&policy, now_ts);

    let tx = conn.transaction()?;

    let select_sql = format!(
        "SELECT m.id, m.account_id, m.uid, m.message_id_header
         FROM messages m
         WHERE {where_sql}
         ORDER BY m.date_ts ASC, m.id ASC"
    );

    let candidates: Vec<(String, String, u32, Option<String>)> = {
        let mut stmt = tx.prepare(&select_sql)?;
        stmt.query_map(params_from_iter(bind_vals.iter()), |r| {
            Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?))
        })?
        .collect::<rusqlite::Result<Vec<_>>>()?
    };

    let mut target_folders: HashMap<String, String> = HashMap::new();
    let mut affected_count = 0u64;

    for (msg_id, account_id, uid, msg_id_header) in candidates {
        let target_path =
            resolve_target_folder_tx(&tx, &account_id, policy.action, &mut target_folders)?;

        let is_true_duplicate = match msg_id_header
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            Some(hdr) => {
                tx.query_row(
                    "SELECT EXISTS(
                        SELECT 1 FROM messages
                        WHERE account_id = ?1 AND folder_path = ?2 AND message_id_header = ?3 AND id != ?4
                    )",
                    params![&account_id, &target_path, hdr, &msg_id],
                    |r| r.get::<_, i32>(0),
                )
                .unwrap_or(0)
                    != 0
            }
            None => false,
        };

        if is_true_duplicate {
            tx.execute(
                "DELETE FROM messages_fts WHERE message_id = ?1",
                params![&msg_id],
            )?;
            tx.execute("DELETE FROM messages WHERE id = ?1", params![&msg_id])?;
        } else {
            let uid_collision: bool = tx
                .query_row(
                    "SELECT EXISTS(
                        SELECT 1 FROM messages
                        WHERE account_id = ?1 AND folder_path = ?2 AND uid = ?3 AND id != ?4
                    )",
                    params![&account_id, &target_path, uid, &msg_id],
                    |r| r.get::<_, i32>(0),
                )
                .unwrap_or(0)
                != 0;

            if uid_collision {
                let max_uid: u32 = tx
                    .query_row(
                        "SELECT COALESCE(MAX(uid), 0) FROM messages
                         WHERE account_id = ?1 AND folder_path = ?2",
                        params![&account_id, &target_path],
                        |r| r.get(0),
                    )
                    .unwrap_or(0);
                let new_uid = max_uid.max(0x7000_0000).saturating_add(1);
                tx.execute(
                    "UPDATE messages
                     SET folder_path = ?2, uid = ?3, is_read = 1, snooze_until_ts = NULL, needs_reply = 0
                     WHERE id = ?1",
                    params![&msg_id, &target_path, new_uid],
                )?;
            } else {
                tx.execute(
                    "UPDATE messages
                     SET folder_path = ?2, is_read = 1, snooze_until_ts = NULL, needs_reply = 0
                     WHERE id = ?1",
                    params![&msg_id, &target_path],
                )?;
            }
        }
        affected_count = affected_count.saturating_add(1);
    }

    tx.execute(
        "UPDATE retention_policies
         SET last_run_ts = ?2, last_matched_count = ?3, updated_at_ts = ?2
         WHERE id = ?1",
        params![&policy.id, now_ts, affected_count as i64],
    )?;

    tx.commit()?;

    Ok(RetentionRunResult {
        policy_id: policy.id,
        affected_count,
        action: policy.action,
        ran_at_ts: now_ts,
    })
}

pub fn execute_due_retention_policies(
    conn: &mut Connection,
    now_ts: i64,
    min_interval_secs: i64,
) -> StoreResult<Vec<RetentionRunResult>> {
    let cutoff = now_ts.saturating_sub(min_interval_secs.max(0));
    let due_ids: Vec<String> = {
        let mut stmt = conn.prepare(
            "SELECT id FROM retention_policies
             WHERE enabled = 1
               AND (last_run_ts IS NULL OR last_run_ts <= ?1)
             ORDER BY created_at_ts ASC, id ASC",
        )?;
        stmt.query_map(params![cutoff], |r| r.get::<_, String>(0))?
            .collect::<rusqlite::Result<Vec<_>>>()?
    };

    let mut results = Vec::with_capacity(due_ids.len());
    for id in due_ids {
        results.push(execute_retention_policy(conn, &id, now_ts)?);
    }
    Ok(results)
}
