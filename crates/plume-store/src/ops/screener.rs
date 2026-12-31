use super::{map_sender_preference, now_unix};
use crate::{StoreError, StoreResult};
use plume_core::{
    AccountConfig, EmailAddress, MailCategory, ScreenerCandidate, ScreenerDecision,
    ScreenerDecisionRecord, ScreenerDecisionResult, ScreenerSummary, SendRequest, SenderPreference,
    extract_screener_domain, normalize_screener_sender,
};
use rusqlite::{Connection, OptionalExtension, params};
use std::collections::{HashMap, HashSet};

const INBOX_FILTER_SQL: &str = "m.is_draft = 0
    AND trim(m.from_addr) != ''
    AND (
        lower(m.folder_path) = 'inbox'
        OR EXISTS (
            SELECT 1 FROM folders f
            WHERE f.account_id = m.account_id
              AND f.path = m.folder_path
              AND f.special_use = 'inbox'
        )
    )
    AND lower(m.folder_path) NOT LIKE '%trash%'
    AND lower(m.folder_path) NOT LIKE '%deleted%'
    AND lower(m.folder_path) NOT LIKE '%spam%'
    AND lower(m.folder_path) NOT LIKE '%junk%'
    AND lower(m.folder_path) NOT LIKE '%sent%'
    AND lower(m.folder_path) NOT LIKE '%draft%'
    AND m.folder_path NOT LIKE '%已删除%'
    AND m.folder_path NOT LIKE '%废纸篓%'
    AND m.folder_path NOT LIKE '%垃圾%'
    AND m.folder_path NOT LIKE '%草稿%'
    AND m.folder_path NOT LIKE '%已发送%'";

fn collect_excluded_senders(conn: &Connection) -> StoreResult<HashSet<String>> {
    let mut excluded = HashSet::new();

    // 1. Existing screener decisions
    {
        let mut stmt = conn.prepare("SELECT sender_address FROM sender_screener_decisions")?;
        let rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
        for row in rows {
            if let Some(norm) = normalize_screener_sender(&row?) {
                excluded.insert(norm);
            }
        }
    }

    // 2. VIP senders
    {
        let mut stmt =
            conn.prepare("SELECT sender_addr FROM sender_preferences WHERE is_vip = 1")?;
        let rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
        for row in rows {
            if let Some(norm) = normalize_screener_sender(&row?) {
                excluded.insert(norm);
            }
        }
    }

    // 3. Local accounts' own email addresses
    {
        let mut stmt = conn.prepare("SELECT config_json FROM accounts")?;
        let rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
        for row in rows {
            if let Ok(cfg) = serde_json::from_str::<AccountConfig>(&row?)
                && let Some(norm) = normalize_screener_sender(&cfg.email.address)
            {
                excluded.insert(norm);
            }
        }
    }

    // 4. Recipients ever sent to via outbox
    {
        let mut stmt = conn.prepare("SELECT payload_json FROM outbox")?;
        let rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
        for row in rows {
            if let Ok(req) = serde_json::from_str::<SendRequest>(&row?) {
                for addr in req.to.iter().chain(req.cc.iter()).chain(req.bcc.iter()) {
                    if let Some(norm) = normalize_screener_sender(&addr.address) {
                        excluded.insert(norm);
                    }
                }
            }
        }
    }

    // 5. Recipients in Sent folders
    {
        let mut stmt = conn.prepare(
            "SELECT m.to_json, m.cc_json
             FROM messages m
             WHERE lower(m.folder_path) LIKE '%sent%'
                OR m.folder_path LIKE '%已发送%'
                OR EXISTS (
                    SELECT 1 FROM folders f
                    WHERE f.account_id = m.account_id
                      AND f.path = m.folder_path
                      AND f.special_use = 'sent'
                )",
        )?;
        let rows = stmt.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?)))?;
        for row in rows {
            let (to_json, cc_json) = row?;
            if let Ok(addrs) = serde_json::from_str::<Vec<EmailAddress>>(&to_json) {
                for addr in addrs {
                    if let Some(norm) = normalize_screener_sender(&addr.address) {
                        excluded.insert(norm);
                    }
                }
            }
            if let Ok(addrs) = serde_json::from_str::<Vec<EmailAddress>>(&cc_json) {
                for addr in addrs {
                    if let Some(norm) = normalize_screener_sender(&addr.address) {
                        excluded.insert(norm);
                    }
                }
            }
        }
    }

    Ok(excluded)
}

fn collect_all_pending_candidates(conn: &Connection) -> StoreResult<Vec<ScreenerCandidate>> {
    let excluded = collect_excluded_senders(conn)?;

    struct InboxRow {
        id: String,
        from_name: Option<String>,
        from_addr: String,
        subject: String,
        snippet: String,
        date_ts: i64,
    }

    let sql = format!(
        "SELECT m.id, m.from_name, m.from_addr, m.subject, m.snippet, m.date_ts
         FROM messages m
         WHERE {INBOX_FILTER_SQL}
         ORDER BY m.date_ts DESC, m.id DESC"
    );

    let rows: Vec<InboxRow> = {
        let mut stmt = conn.prepare(&sql)?;
        stmt.query_map([], |r| {
            Ok(InboxRow {
                id: r.get(0)?,
                from_name: r.get(1)?,
                from_addr: r.get(2)?,
                subject: r.get(3)?,
                snippet: r.get(4)?,
                date_ts: r.get(5)?,
            })
        })?
        .collect::<rusqlite::Result<Vec<_>>>()?
    };

    let mut grouped: HashMap<String, ScreenerCandidate> = HashMap::new();
    for row in rows {
        let Some(sender_address) = normalize_screener_sender(&row.from_addr) else {
            continue;
        };
        if excluded.contains(&sender_address) {
            continue;
        }
        let cleaned_name = row
            .from_name
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .unwrap_or("");

        match grouped.get_mut(&sender_address) {
            Some(existing) => {
                existing.message_count = existing.message_count.saturating_add(1);
                if existing.display_name.is_empty() && !cleaned_name.is_empty() {
                    existing.display_name = cleaned_name.to_owned();
                }
            }
            None => {
                let domain = extract_screener_domain(&sender_address);
                grouped.insert(
                    sender_address.clone(),
                    ScreenerCandidate {
                        sender_address,
                        display_name: cleaned_name.to_owned(),
                        domain,
                        message_count: 1,
                        latest_message_id: row.id,
                        latest_subject: row.subject,
                        latest_snippet: row.snippet,
                        latest_received_at: row.date_ts,
                    },
                );
            }
        }
    }

    let mut candidates: Vec<ScreenerCandidate> = grouped.into_values().collect();
    candidates.sort_by(|a, b| {
        b.latest_received_at
            .cmp(&a.latest_received_at)
            .then_with(|| a.sender_address.cmp(&b.sender_address))
    });
    Ok(candidates)
}

pub fn list_pending_screener_candidates(
    conn: &mut Connection,
    limit: usize,
) -> StoreResult<Vec<ScreenerCandidate>> {
    let clamped = limit.clamp(1, 200);
    let mut all = collect_all_pending_candidates(conn)?;
    all.truncate(clamped);
    Ok(all)
}

pub fn list_screener_decisions(
    conn: &mut Connection,
    limit: usize,
) -> StoreResult<Vec<ScreenerDecisionRecord>> {
    let clamped = limit.clamp(1, 500) as i64;
    let mut stmt = conn.prepare(
        "SELECT sender_address, display_name, decision, decided_at
         FROM sender_screener_decisions
         ORDER BY decided_at DESC, sender_address ASC
         LIMIT ?1",
    )?;
    let rows = stmt.query_map(params![clamped], |r| {
        let decision_str: String = r.get(2)?;
        let decision = ScreenerDecision::parse_loose(&decision_str)
            .unwrap_or(ScreenerDecision::ApprovedPrimary);
        Ok(ScreenerDecisionRecord {
            sender_address: r.get(0)?,
            display_name: r.get(1)?,
            decision,
            decided_at: r.get(3)?,
        })
    })?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn screener_summary(conn: &Connection) -> StoreResult<ScreenerSummary> {
    let pending_count = collect_all_pending_candidates(conn)?.len() as u64;
    let mut approved_primary_count = 0u64;
    let mut approved_feed_count = 0u64;
    let mut screened_out_count = 0u64;

    let mut stmt = conn.prepare(
        "SELECT decision, COUNT(*)
         FROM sender_screener_decisions
         GROUP BY decision",
    )?;
    let rows = stmt.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, i64>(1)?)))?;
    for row in rows {
        let (decision_str, count) = row?;
        let count_u64 = count.max(0) as u64;
        match ScreenerDecision::parse_loose(&decision_str) {
            Some(ScreenerDecision::ApprovedPrimary) => approved_primary_count = count_u64,
            Some(ScreenerDecision::ApprovedFeed) => approved_feed_count = count_u64,
            Some(ScreenerDecision::ScreenedOut) => screened_out_count = count_u64,
            None => {}
        }
    }

    Ok(ScreenerSummary {
        pending_count,
        approved_primary_count,
        approved_feed_count,
        screened_out_count,
    })
}

fn upsert_sender_default_category_tx(
    tx: &rusqlite::Transaction<'_>,
    normalized_sender: &str,
    category: MailCategory,
    now_ts: i64,
) -> StoreResult<()> {
    let existing: Option<SenderPreference> = tx
        .query_row(
            "SELECT sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, is_vip, unsubscribed_at_ts, updated_at_ts
             FROM sender_preferences
             WHERE sender_addr = ?1",
            params![normalized_sender],
            map_sender_preference,
        )
        .optional()?;

    let updated = match existing {
        Some(mut pref) => {
            pref.default_category = Some(category);
            pref.updated_at_ts = now_ts;
            pref
        }
        None => SenderPreference {
            sender_addr: normalized_sender.to_owned(),
            auto_translate: None,
            display_mode: None,
            engine: None,
            force_light_paper: None,
            default_category: Some(category),
            is_vip: None,
            unsubscribed_at_ts: None,
            updated_at_ts: now_ts,
        },
    };

    tx.execute(
        "INSERT OR REPLACE INTO sender_preferences
         (sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, is_vip, unsubscribed_at_ts, updated_at_ts)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)",
        params![
            &updated.sender_addr,
            updated.auto_translate.map(i64::from),
            &updated.display_mode,
            &updated.engine,
            updated.force_light_paper.map(i64::from),
            updated.default_category.map(MailCategory::as_str),
            updated.is_vip.map(i64::from),
            updated.unsubscribed_at_ts,
            updated.updated_at_ts,
        ],
    )?;
    Ok(())
}

fn resolve_archive_folder_tx(
    tx: &rusqlite::Transaction<'_>,
    account_id: &str,
    cache: &mut HashMap<String, String>,
) -> StoreResult<String> {
    if let Some(cached) = cache.get(account_id) {
        return Ok(cached.clone());
    }
    let resolved: Option<String> = tx
        .query_row(
            "SELECT path FROM folders
             WHERE account_id = ?1 AND special_use IN ('archive', 'all')
             ORDER BY CASE WHEN special_use = 'archive' THEN 0 ELSE 1 END
             LIMIT 1",
            params![account_id],
            |r| r.get(0),
        )
        .optional()?;
    let resolved = match resolved {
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
    };
    let path = resolved.unwrap_or_else(|| "Archive".to_owned());
    cache.insert(account_id.to_owned(), path.clone());
    Ok(path)
}

fn screen_out_inbox_messages_tx(
    tx: &rusqlite::Transaction<'_>,
    normalized_sender: &str,
) -> StoreResult<u64> {
    let sql = format!(
        "SELECT m.id, m.account_id, m.uid, m.message_id_header
         FROM messages m
         WHERE lower(trim(m.from_addr)) = ?1
           AND {INBOX_FILTER_SQL}"
    );
    let candidates: Vec<(String, String, u32, Option<String>)> = {
        let mut stmt = tx.prepare(&sql)?;
        stmt.query_map(params![normalized_sender], |r| {
            Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?))
        })?
        .collect::<rusqlite::Result<Vec<_>>>()?
    };

    let mut archive_folders: HashMap<String, String> = HashMap::new();
    let mut affected = 0u64;

    for (msg_id, account_id, uid, msg_id_header) in candidates {
        let archive_path = resolve_archive_folder_tx(tx, &account_id, &mut archive_folders)?;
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
                    params![&account_id, &archive_path, hdr, &msg_id],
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
                    params![&account_id, &archive_path, uid, &msg_id],
                    |r| r.get::<_, i32>(0),
                )
                .unwrap_or(0)
                != 0;

            if uid_collision {
                let max_uid: u32 = tx
                    .query_row(
                        "SELECT COALESCE(MAX(uid), 0) FROM messages
                         WHERE account_id = ?1 AND folder_path = ?2",
                        params![&account_id, &archive_path],
                        |r| r.get(0),
                    )
                    .unwrap_or(0);
                let new_uid = max_uid.max(0x7000_0000).saturating_add(1);
                tx.execute(
                    "UPDATE messages
                     SET folder_path = ?2, uid = ?3, is_read = 1, snooze_until_ts = NULL, needs_reply = 0
                     WHERE id = ?1",
                    params![&msg_id, &archive_path, new_uid],
                )?;
            } else {
                tx.execute(
                    "UPDATE messages
                     SET folder_path = ?2, is_read = 1, snooze_until_ts = NULL, needs_reply = 0
                     WHERE id = ?1",
                    params![&msg_id, &archive_path],
                )?;
            }
        }
        affected = affected.saturating_add(1);
    }

    Ok(affected)
}

pub fn apply_screener_decision(
    conn: &mut Connection,
    sender_address: &str,
    display_name: &str,
    decision: ScreenerDecision,
    now_ts: Option<i64>,
) -> StoreResult<ScreenerDecisionResult> {
    let normalized = normalize_screener_sender(sender_address).ok_or_else(|| {
        StoreError::InvalidState("sender_address must be a valid email address".to_owned())
    })?;
    let decided_at = now_ts.unwrap_or_else(now_unix);
    let cleaned_name = display_name.trim().to_owned();

    let tx = conn.transaction()?;

    tx.execute(
        "INSERT INTO sender_screener_decisions (sender_address, decision, display_name, decided_at)
         VALUES (?1, ?2, ?3, ?4)
         ON CONFLICT(sender_address) DO UPDATE SET
             decision = excluded.decision,
             display_name = CASE WHEN excluded.display_name != '' THEN excluded.display_name ELSE sender_screener_decisions.display_name END,
             decided_at = excluded.decided_at",
        params![&normalized, decision.as_str(), &cleaned_name, decided_at],
    )?;

    let affected_messages = match decision {
        ScreenerDecision::ApprovedPrimary => {
            upsert_sender_default_category_tx(&tx, &normalized, MailCategory::Primary, decided_at)?;
            let sql = format!(
                "UPDATE messages
                 SET mail_category = 'primary', category_source = 'sender_pref'
                 WHERE id IN (
                     SELECT m.id FROM messages m
                     WHERE lower(trim(m.from_addr)) = ?1
                       AND {INBOX_FILTER_SQL}
                 )"
            );
            tx.execute(&sql, params![&normalized])? as u64
        }
        ScreenerDecision::ApprovedFeed => {
            upsert_sender_default_category_tx(
                &tx,
                &normalized,
                MailCategory::Newsletters,
                decided_at,
            )?;
            let sql = format!(
                "UPDATE messages
                 SET mail_category = 'newsletters', category_source = 'sender_pref'
                 WHERE id IN (
                     SELECT m.id FROM messages m
                     WHERE lower(trim(m.from_addr)) = ?1
                       AND {INBOX_FILTER_SQL}
                 )"
            );
            tx.execute(&sql, params![&normalized])? as u64
        }
        ScreenerDecision::ScreenedOut => screen_out_inbox_messages_tx(&tx, &normalized)?,
    };

    let stored_name: String = tx.query_row(
        "SELECT display_name FROM sender_screener_decisions WHERE sender_address = ?1",
        params![&normalized],
        |r| r.get(0),
    )?;

    tx.commit()?;

    let summary = screener_summary(conn)?;
    Ok(ScreenerDecisionResult {
        record: ScreenerDecisionRecord {
            sender_address: normalized,
            display_name: stored_name,
            decision,
            decided_at,
        },
        affected_messages,
        summary,
    })
}

pub fn reset_screener_decision(
    conn: &mut Connection,
    sender_address: &str,
) -> StoreResult<(bool, ScreenerSummary)> {
    let normalized = normalize_screener_sender(sender_address).ok_or_else(|| {
        StoreError::InvalidState("sender_address must be a valid email address".to_owned())
    })?;
    let changed = conn.execute(
        "DELETE FROM sender_screener_decisions WHERE sender_address = ?1",
        params![normalized],
    )?;
    let summary = screener_summary(conn)?;
    Ok((changed > 0, summary))
}
