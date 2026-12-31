use super::{body_cache_key, normalize_sender_addr};
use crate::StoreResult;
use plume_core::{
    AccountConfig, EmailAddress, MailCategory, MessageId, TriageInput, classify_message,
};
use rusqlite::{Connection, OptionalExtension, params};

const MAIL_CATEGORY_BACKFILL_KEY: &str = "mail_category_backfill_v1";

/// Runs `backfill_mail_categories` at most once per database (tracked in `kv_settings`).
/// Subsequent startups skip the full-table scan in O(1) time.
pub fn backfill_mail_categories_if_needed(conn: &mut Connection) -> StoreResult<usize> {
    let already_done: Option<String> = conn
        .query_row(
            "SELECT value_json FROM kv_settings WHERE key = ?1",
            params![MAIL_CATEGORY_BACKFILL_KEY],
            |r| r.get(0),
        )
        .optional()?;
    if already_done.is_some() {
        return Ok(0);
    }
    backfill_mail_categories(conn)
}

/// Idempotently classifies existing non-manual/non-AI messages using sender preferences
/// and the deterministic local classifier. Safe to run on startup after schema migration.
pub fn backfill_mail_categories(conn: &mut Connection) -> StoreResult<usize> {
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

    let mut sender_cats: std::collections::HashMap<String, MailCategory> =
        std::collections::HashMap::new();
    {
        let mut pref_stmt = conn.prepare(
            "SELECT sender_addr, default_category FROM sender_preferences WHERE default_category IS NOT NULL",
        )?;
        let pref_rows =
            pref_stmt.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?)))?;
        for row in pref_rows.flatten() {
            if let Some(cat) = MailCategory::parse_loose(&row.1) {
                sender_cats.insert(normalize_sender_addr(&row.0), cat);
            }
        }
    }

    struct RowCandidate {
        id: String,
        account_id: String,
        message_id_header: Option<String>,
        in_reply_to: Option<String>,
        subject: String,
        from_name: Option<String>,
        from_addr: String,
        to_json: String,
        snippet: String,
        otp_code: Option<String>,
        is_automated: bool,
        has_list_unsubscribe: bool,
        current_category: String,
        current_source: String,
    }

    let candidates: Vec<RowCandidate> = {
        let mut stmt = conn.prepare(
            "SELECT id, account_id, message_id_header, in_reply_to, subject, from_name, from_addr,
                    to_json, snippet, otp_code, is_automated, list_unsubscribe_url,
                    list_unsubscribe_mailto, mail_category, category_source
             FROM messages
             WHERE category_source IS NULL OR category_source NOT IN ('manual', 'ai', 'user_rule')",
        )?;
        stmt.query_map([], |r| {
            let unsub_url: Option<String> = r.get(11)?;
            let unsub_mailto: Option<String> = r.get(12)?;
            Ok(RowCandidate {
                id: r.get(0)?,
                account_id: r.get(1)?,
                message_id_header: r.get(2)?,
                in_reply_to: r.get(3)?,
                subject: r.get(4)?,
                from_name: r.get(5)?,
                from_addr: r.get(6)?,
                to_json: r.get(7)?,
                snippet: r.get(8)?,
                otp_code: r.get(9)?,
                is_automated: r.get::<_, i32>(10).unwrap_or(0) != 0,
                has_list_unsubscribe: unsub_url.is_some() || unsub_mailto.is_some(),
                current_category: r.get::<_, Option<String>>(13)?.unwrap_or_default(),
                current_source: r.get::<_, Option<String>>(14)?.unwrap_or_default(),
            })
        })?
        .collect::<Result<Vec<_>, _>>()?
    };

    let mut updates: Vec<(String, &'static str, &'static str)> = Vec::new();
    for c in candidates {
        let sender_norm = normalize_sender_addr(&c.from_addr);
        let (target_cat, target_src) = if let Some(pref_cat) = sender_cats.get(&sender_norm) {
            (pref_cat.as_str(), "sender_pref")
        } else {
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
            let triage = classify_message(&TriageInput {
                has_otp: c.otp_code.is_some(),
                is_automated_header: c.is_automated || c.has_list_unsubscribe,
                has_list_unsubscribe: c.has_list_unsubscribe,
                from_addr: &c.from_addr,
                from_name: c.from_name.as_deref(),
                own_account_addr: own_addrs.get(&c.account_id).map(String::as_str),
                subject: &c.subject,
                text_body: &text_body,
                html_body: html_body.as_deref(),
                in_reply_to: c.in_reply_to.as_deref(),
                to_count,
            });
            (triage.category.as_str(), "rule")
        };

        if c.current_category != target_cat || c.current_source != target_src {
            updates.push((c.id, target_cat, target_src));
        }
    }

    if !updates.is_empty() {
        let tx = conn.transaction()?;
        for (id, cat, src) in &updates {
            tx.execute(
                "UPDATE messages SET mail_category = ?2, category_source = ?3 WHERE id = ?1",
                params![id, cat, src],
            )?;
        }
        tx.execute(
            "INSERT OR REPLACE INTO kv_settings (key, value_json) VALUES (?1, '1')",
            params![MAIL_CATEGORY_BACKFILL_KEY],
        )?;
        tx.commit()?;
    } else {
        conn.execute(
            "INSERT OR REPLACE INTO kv_settings (key, value_json) VALUES (?1, '1')",
            params![MAIL_CATEGORY_BACKFILL_KEY],
        )?;
    }

    Ok(updates.len())
}

const OTP_BACKFILL_KEY: &str = "otp_extraction_backfill_v2";

/// Updates an existing message's `otp_code` and `otp_service` when `otp_code IS NULL`.
/// Also clears `needs_reply` and promotes rule/default category to `primary`.
pub fn update_message_otp(
    conn: &mut Connection,
    message_id: &MessageId,
    otp_code: &str,
    otp_service: Option<&str>,
) -> StoreResult<bool> {
    let changed = conn.execute(
        "UPDATE messages
         SET otp_code = ?2,
             otp_service = COALESCE(?3, otp_service),
             needs_reply = 0,
             mail_category = CASE
                 WHEN category_source IS NULL OR category_source IN ('', 'rule') THEN 'primary'
                 ELSE mail_category
             END
         WHERE id = ?1 AND otp_code IS NULL",
        params![&message_id.0, otp_code, otp_service],
    )?;
    Ok(changed > 0)
}

/// Runs `backfill_verification_codes` at most once per database (tracked in `kv_settings`).
pub fn backfill_verification_codes_if_needed(conn: &mut Connection) -> StoreResult<usize> {
    let already_done: Option<String> = conn
        .query_row(
            "SELECT value_json FROM kv_settings WHERE key = ?1",
            params![OTP_BACKFILL_KEY],
            |r| r.get(0),
        )
        .optional()?;
    if already_done.is_some() {
        return Ok(0);
    }
    backfill_verification_codes(conn)
}

/// Scans up to the 2000 most recent inbox messages without an extracted OTP and runs the
/// multi-signal local OTP extractor over their subject, text body, and HTML body.
pub fn backfill_verification_codes(conn: &mut Connection) -> StoreResult<usize> {
    struct RowCandidate {
        id: String,
        account_id: String,
        message_id_header: Option<String>,
        subject: String,
        from_name: Option<String>,
        from_addr: String,
        snippet: String,
    }

    let candidates: Vec<RowCandidate> = {
        let mut stmt = conn.prepare(
            "SELECT id, account_id, message_id_header, subject, from_name, from_addr, snippet
             FROM messages
             WHERE lower(folder_path) = 'inbox'
               AND otp_code IS NULL
               AND is_draft = 0
             ORDER BY date_ts DESC
             LIMIT 2000",
        )?;
        stmt.query_map([], |r| {
            Ok(RowCandidate {
                id: r.get(0)?,
                account_id: r.get(1)?,
                message_id_header: r.get(2)?,
                subject: r.get(3)?,
                from_name: r.get(4)?,
                from_addr: r.get(5)?,
                snippet: r.get(6)?,
            })
        })?
        .collect::<Result<Vec<_>, _>>()?
    };

    let mut updates: Vec<(String, String, Option<String>)> = Vec::new();
    for c in candidates {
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

        let outcome = plume_core::extract_verification_code_rich(&plume_core::OtpExtractionInput {
            from_addr: &c.from_addr,
            from_name: c.from_name.as_deref(),
            subject: &c.subject,
            text_body: &text_body,
            html_body: html_body.as_deref(),
        });
        if let Some(otp) = outcome.extracted {
            updates.push((c.id, otp.code, otp.service));
        }
    }

    if !updates.is_empty() {
        let tx = conn.transaction()?;
        for (id, code, service) in &updates {
            tx.execute(
                "UPDATE messages
                 SET otp_code = ?2,
                     otp_service = COALESCE(?3, otp_service),
                     needs_reply = 0,
                     mail_category = CASE
                         WHEN category_source IS NULL OR category_source IN ('', 'rule') THEN 'primary'
                         ELSE mail_category
                     END
                 WHERE id = ?1 AND otp_code IS NULL",
                params![id, code, service.as_deref()],
            )?;
        }
        tx.execute(
            "INSERT OR REPLACE INTO kv_settings (key, value_json) VALUES (?1, '1')",
            params![OTP_BACKFILL_KEY],
        )?;
        tx.commit()?;
    } else {
        conn.execute(
            "INSERT OR REPLACE INTO kv_settings (key, value_json) VALUES (?1, '1')",
            params![OTP_BACKFILL_KEY],
        )?;
    }

    Ok(updates.len())
}
