use super::get_message_summary;
use super::{body_cache_key, map_sender_preference, normalize_sender_addr};
use crate::StoreResult;
use plume_core::{
    AccountConfig, AccountId, EmailAddress, MailCategory, MessageFlagsUpdate, MessageId,
    MessageSummary, SenderPreference,
};
use rusqlite::{Connection, OptionalExtension, params};

pub fn set_message_flags(
    conn: &mut Connection,
    message_id: &MessageId,
    flags: &MessageFlagsUpdate,
) -> StoreResult<MessageSummary> {
    let existing = get_message_summary(conn, message_id)?;
    let sibling_mid = existing
        .message_id_header
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty());

    if let Some(read) = flags.read {
        conn.execute(
            "UPDATE messages SET is_read = ?2 WHERE id = ?1",
            params![message_id.as_str(), i32::from(read)],
        )?;
        if let Some(hdr) = sibling_mid {
            conn.execute(
                "UPDATE messages SET is_read = ?3 WHERE account_id = ?1 AND message_id_header = ?2",
                params![existing.account_id.as_str(), hdr, i32::from(read)],
            )?;
        }
    }
    if let Some(starred) = flags.starred {
        conn.execute(
            "UPDATE messages SET is_starred = ?2 WHERE id = ?1",
            params![message_id.as_str(), i32::from(starred)],
        )?;
        if let Some(hdr) = sibling_mid {
            conn.execute(
                "UPDATE messages SET is_starred = ?3 WHERE account_id = ?1 AND message_id_header = ?2",
                params![existing.account_id.as_str(), hdr, i32::from(starred)],
            )?;
        }
        // If unstarring, also remove any stale copy sitting in a Gmail \Flagged virtual folder
        if !starred && let Some(hdr) = sibling_mid {
            conn.execute(
                "DELETE FROM messages WHERE account_id = ?1 AND message_id_header = ?2 AND EXISTS (
                     SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'flagged'
                 )",
                params![existing.account_id.as_str(), hdr],
            )?;
        }
    }
    if let Some(needs_reply) = flags.needs_reply {
        conn.execute(
            "UPDATE messages SET needs_reply = ?2 WHERE id = ?1",
            params![message_id.as_str(), i32::from(needs_reply)],
        )?;
        if let Some(hdr) = sibling_mid {
            conn.execute(
                "UPDATE messages SET needs_reply = ?3 WHERE account_id = ?1 AND message_id_header = ?2",
                params![existing.account_id.as_str(), hdr, i32::from(needs_reply)],
            )?;
        }
    }
    if let Some(pinned) = flags.pinned {
        conn.execute(
            "UPDATE messages SET is_pinned = ?2 WHERE id = ?1",
            params![message_id.as_str(), i32::from(pinned)],
        )?;
        if let Some(hdr) = sibling_mid {
            conn.execute(
                "UPDATE messages SET is_pinned = ?3 WHERE account_id = ?1 AND message_id_header = ?2",
                params![existing.account_id.as_str(), hdr, i32::from(pinned)],
            )?;
        }
    }
    get_message_summary(conn, message_id).or_else(|_| {
        let mut updated = existing;
        if let Some(r) = flags.read {
            updated.is_read = r;
        }
        if let Some(s) = flags.starred {
            updated.is_starred = s;
        }
        if let Some(nr) = flags.needs_reply {
            updated.needs_reply = nr;
        }
        if let Some(p) = flags.pinned {
            updated.is_pinned = p;
        }
        Ok(updated)
    })
}

pub fn set_message_category(
    conn: &mut Connection,
    message_id: &MessageId,
    category: MailCategory,
    source: &str,
    apply_to_sender: bool,
    now_ts: i64,
) -> StoreResult<MessageSummary> {
    let existing = get_message_summary(conn, message_id)?;
    let normalized_source = {
        let trimmed = source.trim();
        if trimmed.is_empty() {
            "manual"
        } else {
            trimmed
        }
    };
    let cat_str = category.as_str();

    let tx = conn.transaction()?;
    tx.execute(
        "UPDATE messages SET mail_category = ?2, category_source = ?3 WHERE id = ?1",
        params![message_id.as_str(), cat_str, normalized_source],
    )?;

    if apply_to_sender {
        let normalized_sender = normalize_sender_addr(&existing.from.address);
        if !normalized_sender.is_empty() {
            let existing_pref: Option<SenderPreference> = tx
                .query_row(
                    "SELECT sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, is_vip, unsubscribed_at_ts, updated_at_ts
                     FROM sender_preferences
                     WHERE sender_addr = ?1",
                    params![&normalized_sender],
                    map_sender_preference,
                )
                .optional()?;

            let (
                auto_translate,
                display_mode,
                engine,
                force_light_paper,
                is_vip,
                unsubscribed_at_ts,
            ) = match existing_pref {
                Some(p) => (
                    p.auto_translate.map(i64::from),
                    p.display_mode,
                    p.engine,
                    p.force_light_paper.map(i64::from),
                    p.is_vip.map(i64::from),
                    p.unsubscribed_at_ts,
                ),
                None => (None, None, None, None, None, None),
            };

            tx.execute(
                "INSERT OR REPLACE INTO sender_preferences
                 (sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, is_vip, unsubscribed_at_ts, updated_at_ts)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)",
                params![
                    &normalized_sender,
                    auto_translate,
                    &display_mode,
                    &engine,
                    force_light_paper,
                    cat_str,
                    is_vip,
                    unsubscribed_at_ts,
                    now_ts,
                ],
            )?;

            tx.execute(
                "UPDATE messages
                 SET mail_category = ?3, category_source = 'sender_pref'
                 WHERE lower(trim(from_addr)) = ?1
                   AND id != ?2
                   AND (category_source IS NULL OR category_source != 'manual')",
                params![&normalized_sender, message_id.as_str(), cat_str],
            )?;
        }
    }

    tx.commit()?;
    get_message_summary(conn, message_id)
}

/// Clears `needs_reply` on messages in the same account that match the sent reply's
/// `in_reply_to` or `references` headers (either by `message_id_header` or `thread_id`).
pub fn clear_needs_reply_for_reply(
    conn: &mut Connection,
    account_id: &AccountId,
    in_reply_to: Option<&str>,
    references: &[String],
) -> StoreResult<Vec<MessageId>> {
    let mut keys: Vec<String> = Vec::new();
    if let Some(irt) = in_reply_to.map(str::trim).filter(|s| !s.is_empty()) {
        keys.push(irt.to_owned());
    }
    for r in references {
        let trimmed = r.trim();
        if !trimmed.is_empty() && !keys.iter().any(|k| k == trimmed) {
            keys.push(trimmed.to_owned());
        }
    }
    if keys.is_empty() {
        return Ok(Vec::new());
    }

    let mut cleared_ids: Vec<MessageId> = Vec::new();
    for key in &keys {
        let mut stmt = conn.prepare(
            "SELECT id FROM messages
             WHERE account_id = ?1
               AND needs_reply = 1
               AND (message_id_header = ?2 OR thread_id = ?2)",
        )?;
        let ids: Vec<String> = stmt
            .query_map(params![account_id.as_str(), key], |r| r.get(0))?
            .collect::<Result<Vec<_>, _>>()?;
        drop(stmt);

        if !ids.is_empty() {
            conn.execute(
                "UPDATE messages SET needs_reply = 0
                 WHERE account_id = ?1
                   AND needs_reply = 1
                   AND (message_id_header = ?2 OR thread_id = ?2)",
                params![account_id.as_str(), key],
            )?;
            for id in ids {
                let mid = MessageId::new(id);
                if !cleared_ids.contains(&mid) {
                    cleared_ids.push(mid);
                }
            }
        }
    }
    Ok(cleared_ids)
}

/// Clears `follow_up_at_ts` on previously sent/tracked messages in the same account when
/// an incoming reply from another sender arrives in the same thread or references the message.
#[allow(clippy::too_many_arguments)]
pub fn clear_follow_up_on_incoming_reply(
    conn: &mut Connection,
    account_id: &AccountId,
    thread_id: &str,
    in_reply_to: Option<&str>,
    references: &[String],
    from_addr: &str,
    own_account_addr: Option<&str>,
    incoming_date_ts: i64,
) -> StoreResult<Vec<MessageId>> {
    let norm_from = from_addr.trim().to_ascii_lowercase();
    if norm_from.is_empty() {
        return Ok(Vec::new());
    }
    if let Some(own) = own_account_addr.map(str::trim).filter(|s| !s.is_empty())
        && norm_from == own.to_ascii_lowercase()
    {
        return Ok(Vec::new());
    }

    let mut keys: Vec<String> = Vec::new();
    let tid = thread_id.trim();
    if !tid.is_empty() {
        keys.push(tid.to_owned());
    }
    if let Some(irt) = in_reply_to.map(str::trim).filter(|s| !s.is_empty())
        && !keys.iter().any(|k| k == irt)
    {
        keys.push(irt.to_owned());
    }
    for r in references {
        let trimmed = r.trim();
        if !trimmed.is_empty() && !keys.iter().any(|k| k == trimmed) {
            keys.push(trimmed.to_owned());
        }
    }
    if keys.is_empty() {
        return Ok(Vec::new());
    }

    let mut cleared_ids: Vec<MessageId> = Vec::new();
    for key in &keys {
        let mut stmt = conn.prepare(
            "SELECT id FROM messages
             WHERE account_id = ?1
               AND follow_up_at_ts IS NOT NULL
               AND date_ts <= ?2
               AND (message_id_header = ?3 OR thread_id = ?3)",
        )?;
        let ids: Vec<String> = stmt
            .query_map(params![account_id.as_str(), incoming_date_ts, key], |r| {
                r.get(0)
            })?
            .collect::<Result<Vec<_>, _>>()?;
        drop(stmt);

        if !ids.is_empty() {
            conn.execute(
                "UPDATE messages SET follow_up_at_ts = NULL
                 WHERE account_id = ?1
                   AND follow_up_at_ts IS NOT NULL
                   AND date_ts <= ?2
                   AND (message_id_header = ?3 OR thread_id = ?3)",
                params![account_id.as_str(), incoming_date_ts, key],
            )?;
            for id in ids {
                let mid = MessageId::new(id);
                if !cleared_ids.contains(&mid) {
                    cleared_ids.push(mid);
                }
            }
        }
    }
    Ok(cleared_ids)
}

/// Re-evaluates historical `needs_reply = 1` rows against the precision classifier and
/// sent-folder reply history, clearing promotional/automated/already-replied false positives.
pub fn reclassify_historical_needs_reply(conn: &mut Connection) -> StoreResult<usize> {
    let mut own_addrs: std::collections::HashMap<String, String> = std::collections::HashMap::new();
    {
        let mut acct_stmt = conn.prepare("SELECT id, config_json FROM accounts")?;
        let acct_rows =
            acct_stmt.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?)))?;
        for row in acct_rows.flatten() {
            if let Ok(cfg) = serde_json::from_str::<AccountConfig>(&row.1) {
                own_addrs.insert(row.0, cfg.email.address);
            }
        }
    }

    struct Candidate {
        id: String,
        account_id: String,
        folder_path: String,
        message_id_header: Option<String>,
        thread_id: String,
        in_reply_to: Option<String>,
        subject: String,
        from_name: Option<String>,
        from_addr: String,
        to_json: String,
        date_ts: i64,
        snippet: String,
        otp_code: Option<String>,
        is_automated: bool,
        list_unsubscribe_url: Option<String>,
        list_unsubscribe_mailto: Option<String>,
    }

    let candidates: Vec<Candidate> = {
        let mut stmt = conn.prepare(
            "SELECT id, account_id, folder_path, message_id_header, thread_id, in_reply_to,
                    subject, from_name, from_addr, to_json, date_ts, snippet, otp_code,
                    is_automated, list_unsubscribe_url, list_unsubscribe_mailto
             FROM messages
             WHERE needs_reply = 1",
        )?;
        stmt.query_map([], |r| {
            Ok(Candidate {
                id: r.get(0)?,
                account_id: r.get(1)?,
                folder_path: r.get(2)?,
                message_id_header: r.get(3)?,
                thread_id: r.get(4)?,
                in_reply_to: r.get(5)?,
                subject: r.get(6)?,
                from_name: r.get(7)?,
                from_addr: r.get(8)?,
                to_json: r.get(9)?,
                date_ts: r.get(10)?,
                snippet: r.get(11)?,
                otp_code: r.get(12)?,
                is_automated: r.get::<_, i32>(13)? != 0,
                list_unsubscribe_url: r.get(14)?,
                list_unsubscribe_mailto: r.get(15)?,
            })
        })?
        .collect::<Result<Vec<_>, _>>()?
    };

    let mut to_clear: Vec<String> = Vec::new();
    for c in candidates {
        let is_inbox = c.folder_path.eq_ignore_ascii_case("inbox");
        if !is_inbox {
            to_clear.push(c.id);
            continue;
        }

        // Check if user already sent a reply in Sent folder matching this message or thread
        let already_replied: bool = conn
            .query_row(
                "SELECT EXISTS(
                    SELECT 1 FROM messages s
                    LEFT JOIN folders f
                      ON f.account_id = s.account_id AND f.path = s.folder_path
                    WHERE s.account_id = ?1
                      AND s.id != ?2
                      AND s.date_ts >= ?3
                      AND (f.special_use = 'sent' OR lower(s.folder_path) LIKE '%sent%')
                      AND (
                          (?4 IS NOT NULL AND s.in_reply_to = ?4)
                          OR (s.thread_id = ?5 AND s.thread_id != '')
                      )
                )",
                params![
                    &c.account_id,
                    &c.id,
                    c.date_ts,
                    c.message_id_header.as_deref(),
                    &c.thread_id,
                ],
                |r| r.get::<_, i32>(0),
            )
            .unwrap_or(0)
            != 0;
        if already_replied {
            to_clear.push(c.id);
            continue;
        }

        let body_key = body_cache_key(
            c.message_id_header.as_deref(),
            &MessageId::new(c.id.clone()),
        );
        let body_row: Option<(String, Option<String>)> = conn
            .query_row(
                "SELECT text_body, html_body FROM message_bodies WHERE account_id = ?1 AND message_id_key = ?2",
                params![&c.account_id, &body_key],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )
            .optional()?;
        let (text_body, html_body) = match body_row {
            Some((t, h)) if !t.trim().is_empty() || h.is_some() => (t, h),
            _ => (c.snippet.clone(), None),
        };
        let to_count = serde_json::from_str::<Vec<EmailAddress>>(&c.to_json)
            .map(|v| v.len())
            .unwrap_or(1);

        let keep = plume_core::should_mark_needs_reply(&plume_core::NeedsReplyInput {
            is_inbox: true,
            is_read: false,
            has_otp: c.otp_code.is_some(),
            is_automated_header: c.is_automated
                || c.list_unsubscribe_url.is_some()
                || c.list_unsubscribe_mailto.is_some(),
            from_addr: &c.from_addr,
            from_name: c.from_name.as_deref(),
            own_account_addr: own_addrs.get(&c.account_id).map(String::as_str),
            subject: &c.subject,
            text_body: &text_body,
            html_body: html_body.as_deref(),
            in_reply_to: c.in_reply_to.as_deref(),
            to_count,
        });
        if !keep {
            to_clear.push(c.id);
        }
    }

    if !to_clear.is_empty() {
        let tx = conn.transaction()?;
        for id in &to_clear {
            tx.execute(
                "UPDATE messages SET needs_reply = 0 WHERE id = ?1",
                params![id],
            )?;
        }
        tx.commit()?;
    }

    Ok(to_clear.len())
}
