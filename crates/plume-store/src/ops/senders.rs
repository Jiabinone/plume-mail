use super::{hydrate_message_labels, hydrate_muted_threads};
use super::{map_message_summary, map_sender_preference, normalize_sender_addr, now_unix};
use crate::{StoreError, StoreResult};
use plume_core::{MailCategory, SenderColleague, SenderPreference, SenderProfile};
use rusqlite::{Connection, OptionalExtension, params};

pub fn trust_sender(conn: &mut Connection, sender: &str) -> StoreResult<()> {
    conn.execute(
        "INSERT OR REPLACE INTO trusted_senders (sender_addr, added_at_ts) VALUES (?1, ?2)",
        params![sender.trim().to_ascii_lowercase(), now_unix()],
    )?;
    Ok(())
}

pub fn untrust_sender(conn: &mut Connection, sender: &str) -> StoreResult<()> {
    conn.execute(
        "DELETE FROM trusted_senders WHERE sender_addr = ?1",
        params![sender.trim().to_ascii_lowercase()],
    )?;
    Ok(())
}

pub fn list_trusted_senders(conn: &mut Connection) -> StoreResult<Vec<String>> {
    let mut stmt =
        conn.prepare("SELECT sender_addr FROM trusted_senders ORDER BY added_at_ts DESC")?;
    let rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn get_sender_preference(
    conn: &mut Connection,
    sender_addr: &str,
) -> StoreResult<Option<SenderPreference>> {
    let normalized = normalize_sender_addr(sender_addr);
    if normalized.is_empty() {
        return Ok(None);
    }
    let res = conn
        .query_row(
            "SELECT sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, is_vip, unsubscribed_at_ts, updated_at_ts
             FROM sender_preferences
             WHERE sender_addr = ?1",
            params![normalized],
            map_sender_preference,
        )
        .optional()?;
    Ok(res)
}

pub fn list_sender_preferences(conn: &mut Connection) -> StoreResult<Vec<SenderPreference>> {
    let mut stmt = conn.prepare(
        "SELECT sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, is_vip, unsubscribed_at_ts, updated_at_ts
         FROM sender_preferences
         ORDER BY COALESCE(is_vip, 0) DESC, updated_at_ts DESC, sender_addr ASC",
    )?;
    let rows = stmt.query_map([], map_sender_preference)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn upsert_sender_preference(
    conn: &mut Connection,
    pref: &SenderPreference,
) -> StoreResult<Option<SenderPreference>> {
    let normalized = normalize_sender_addr(&pref.sender_addr);
    if normalized.is_empty() {
        return Err(StoreError::InvalidState(
            "sender_addr must not be empty".to_owned(),
        ));
    }
    let display_mode = pref
        .display_mode
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(ToOwned::to_owned);
    let engine = pref
        .engine
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(ToOwned::to_owned);

    let normalized_pref = SenderPreference {
        sender_addr: normalized.clone(),
        auto_translate: pref.auto_translate,
        display_mode,
        engine,
        force_light_paper: pref.force_light_paper,
        default_category: pref.default_category,
        is_vip: pref.is_vip.filter(|v| *v),
        unsubscribed_at_ts: pref.unsubscribed_at_ts,
        updated_at_ts: now_unix(),
    };

    if normalized_pref.is_empty() {
        conn.execute(
            "DELETE FROM sender_preferences WHERE sender_addr = ?1",
            params![normalized],
        )?;
        return Ok(None);
    }

    conn.execute(
        "INSERT OR REPLACE INTO sender_preferences
         (sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, is_vip, unsubscribed_at_ts, updated_at_ts)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)",
        params![
            &normalized_pref.sender_addr,
            normalized_pref.auto_translate.map(i64::from),
            &normalized_pref.display_mode,
            &normalized_pref.engine,
            normalized_pref.force_light_paper.map(i64::from),
            normalized_pref.default_category.map(MailCategory::as_str),
            normalized_pref.is_vip.map(i64::from),
            normalized_pref.unsubscribed_at_ts,
            normalized_pref.updated_at_ts,
        ],
    )?;
    Ok(Some(normalized_pref))
}

pub fn set_sender_vip(
    conn: &mut Connection,
    sender_addr: &str,
    is_vip: bool,
    now_ts: i64,
) -> StoreResult<Option<SenderPreference>> {
    let normalized = normalize_sender_addr(sender_addr);
    if normalized.is_empty() {
        return Err(StoreError::InvalidState(
            "sender_addr must not be empty".to_owned(),
        ));
    }

    let tx = conn.transaction()?;
    let existing: Option<SenderPreference> = tx
        .query_row(
            "SELECT sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, is_vip, unsubscribed_at_ts, updated_at_ts
             FROM sender_preferences
             WHERE sender_addr = ?1",
            params![&normalized],
            map_sender_preference,
        )
        .optional()?;

    let mut updated = match existing {
        Some(p) => p,
        None => SenderPreference {
            sender_addr: normalized.clone(),
            auto_translate: None,
            display_mode: None,
            engine: None,
            force_light_paper: None,
            default_category: None,
            is_vip: None,
            unsubscribed_at_ts: None,
            updated_at_ts: now_ts,
        },
    };

    updated.is_vip = is_vip.then_some(true);
    updated.updated_at_ts = now_ts;

    if is_vip {
        if matches!(
            updated.default_category,
            Some(MailCategory::Promotions | MailCategory::Newsletters)
        ) {
            updated.default_category = Some(MailCategory::Primary);
        }
        tx.execute(
            "UPDATE messages
             SET mail_category = 'primary', category_source = 'sender_pref'
             WHERE lower(trim(from_addr)) = ?1
               AND mail_category IN ('promotions', 'newsletters')
               AND (category_source IS NULL OR category_source != 'manual')",
            params![&normalized],
        )?;
    }

    let result = if updated.is_empty() {
        tx.execute(
            "DELETE FROM sender_preferences WHERE sender_addr = ?1",
            params![&normalized],
        )?;
        None
    } else {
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
        Some(updated)
    };

    tx.commit()?;
    Ok(result)
}

pub fn delete_sender_preference(conn: &mut Connection, sender_addr: &str) -> StoreResult<bool> {
    let normalized = normalize_sender_addr(sender_addr);
    if normalized.is_empty() {
        return Ok(false);
    }
    let changed = conn.execute(
        "DELETE FROM sender_preferences WHERE sender_addr = ?1",
        params![normalized],
    )?;
    Ok(changed > 0)
}

const MAX_DOMAIN_COLLEAGUES: usize = 12;

const CONSUMER_EMAIL_DOMAINS: &[&str] = &[
    "gmail.com",
    "googlemail.com",
    "outlook.com",
    "hotmail.com",
    "live.com",
    "msn.com",
    "icloud.com",
    "me.com",
    "mac.com",
    "yahoo.com",
    "yahoo.co.jp",
    "ymail.com",
    "proton.me",
    "protonmail.com",
    "qq.com",
    "163.com",
    "126.com",
    "sina.com",
    "sina.cn",
    "foxmail.com",
    "yeah.net",
    "sohu.com",
    "aliyun.com",
    "fastmail.com",
    "aol.com",
    "zoho.com",
    "gmx.com",
    "mail.com",
    "hey.com",
    "yandex.com",
    "pm.me",
];

const VISIBLE_MESSAGE_WHERE: &str = "m.is_draft = 0
    AND lower(m.folder_path) NOT LIKE '%trash%'
    AND lower(m.folder_path) NOT LIKE '%deleted%'
    AND lower(m.folder_path) != 'bin'
    AND lower(m.folder_path) NOT LIKE '%/bin'
    AND lower(m.folder_path) NOT LIKE '%.bin'
    AND lower(m.folder_path) NOT LIKE '%junk%'
    AND lower(m.folder_path) NOT LIKE '%spam%'
    AND lower(m.folder_path) NOT LIKE '%draft%'
    AND m.folder_path NOT LIKE '%草稿%'
    AND m.folder_path NOT LIKE '%已删除%'
    AND m.folder_path NOT LIKE '%废纸篓%'
    AND m.folder_path NOT LIKE '%垃圾%'
    AND NOT EXISTS (
        SELECT 1 FROM folders f
        WHERE f.account_id = m.account_id
          AND f.path = m.folder_path
          AND f.special_use IN ('trash', 'drafts', 'junk')
    )
    AND NOT (
        m.message_id_header IS NOT NULL
        AND trim(m.message_id_header) != ''
        AND EXISTS (
            SELECT 1 FROM messages mt
            WHERE mt.account_id = m.account_id
              AND mt.message_id_header = m.message_id_header
              AND (
                  lower(mt.folder_path) LIKE '%trash%'
                  OR lower(mt.folder_path) LIKE '%deleted%'
                  OR lower(mt.folder_path) = 'bin'
                  OR lower(mt.folder_path) LIKE '%/bin'
                  OR lower(mt.folder_path) LIKE '%.bin'
                  OR mt.folder_path LIKE '%已删除%'
                  OR mt.folder_path LIKE '%废纸篓%'
                  OR EXISTS (
                      SELECT 1 FROM folders ft
                      WHERE ft.account_id = mt.account_id
                        AND ft.path = mt.folder_path
                        AND ft.special_use = 'trash'
                  )
              )
        )
    )";

fn extract_organization_domain(normalized_sender: &str) -> Option<&str> {
    let trimmed = normalized_sender.trim();
    let (local_part, domain) = trimmed.rsplit_once('@')?;
    let local_part = local_part.trim();
    let domain = domain.trim();
    if local_part.is_empty()
        || domain.is_empty()
        || !domain.contains('.')
        || domain.starts_with('.')
        || domain.ends_with('.')
        || domain.contains(char::is_whitespace)
    {
        return None;
    }
    let domain_lower = domain.to_ascii_lowercase();
    if CONSUMER_EMAIL_DOMAINS.contains(&domain_lower.as_str()) {
        return None;
    }
    Some(domain)
}

fn is_automated_local_part(local_part: &str) -> bool {
    let lower = local_part.trim().to_ascii_lowercase();
    if lower.is_empty() {
        return true;
    }
    const EXACT: &[&str] = &[
        "noreply",
        "no-reply",
        "no_reply",
        "donotreply",
        "do-not-reply",
        "do_not_reply",
        "mailer-daemon",
        "postmaster",
        "bounce",
        "bounces",
        "notifications",
        "notification",
        "alerts",
        "alert",
        "newsletter",
        "newsletters",
        "updates",
        "billing",
        "invoices",
        "receipts",
        "support",
        "help",
        "info",
        "hello",
        "team",
        "admin",
        "security",
        "system",
        "automated",
        "auto",
        "bot",
        "robot",
        "daemon",
        "calendar-notification",
        "autoreply",
        "auto-reply",
    ];
    const PREFIXES: &[&str] = &[
        "noreply",
        "no-reply",
        "no_reply",
        "donotreply",
        "do-not-reply",
        "do_not_reply",
        "mailer-daemon",
        "bounce+",
        "notifications+",
        "auto-",
    ];
    EXACT.contains(&lower.as_str()) || PREFIXES.iter().any(|p| lower.starts_with(p))
}

fn escape_like_literal(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    for ch in input.chars() {
        if matches!(ch, '\\' | '%' | '_') {
            out.push('\\');
        }
        out.push(ch);
    }
    out
}

fn query_domain_colleagues(
    conn: &Connection,
    normalized_sender: &str,
    domain: &str,
    max_colleagues: usize,
) -> StoreResult<Vec<SenderColleague>> {
    if max_colleagues == 0 {
        return Ok(Vec::new());
    }
    let domain_lower = domain.to_ascii_lowercase();
    let like_pattern = format!("%@{}", escape_like_literal(&domain_lower));

    let sql = format!(
        "WITH deduped AS (
             SELECT lower(trim(m.from_addr)) AS colleague_email,
                    NULLIF(trim(m.from_name), '') AS clean_name,
                    m.date_ts,
                    m.id,
                    ROW_NUMBER() OVER (
                        PARTITION BY m.account_id, COALESCE(NULLIF(trim(m.message_id_header), ''), m.id)
                        ORDER BY CASE WHEN lower(m.folder_path) = 'inbox' THEN 0 ELSE 1 END, m.date_ts DESC, m.id DESC
                    ) AS rn
             FROM messages m
             WHERE lower(trim(m.from_addr)) LIKE ?1 ESCAPE '\\'
               AND lower(trim(m.from_addr)) != ?2
               AND {VISIBLE_MESSAGE_WHERE}
         ),
         ranked AS (
             SELECT colleague_email,
                    clean_name,
                    COUNT(*) OVER (PARTITION BY colleague_email) AS msg_count,
                    ROW_NUMBER() OVER (
                        PARTITION BY colleague_email
                        ORDER BY CASE WHEN clean_name IS NOT NULL THEN 0 ELSE 1 END,
                                 date_ts DESC,
                                 id DESC
                    ) AS name_rn
             FROM deduped
             WHERE rn = 1
         )
         SELECT colleague_email, clean_name, msg_count
         FROM ranked
         WHERE name_rn = 1"
    );

    let mut stmt = conn.prepare(&sql)?;
    let rows = stmt.query_map(params![like_pattern, normalized_sender], |r| {
        Ok((
            r.get::<_, String>(0)?,
            r.get::<_, Option<String>>(1)?,
            r.get::<_, i64>(2)?,
        ))
    })?;

    let mut colleagues = Vec::new();
    for row in rows {
        let (email, display_name, count_raw) = row?;
        if email == normalized_sender {
            continue;
        }
        let Some((local_part, addr_domain)) = email.rsplit_once('@') else {
            continue;
        };
        if local_part.is_empty()
            || local_part.contains(char::is_whitespace)
            || local_part.contains('<')
            || local_part.contains('>')
            || addr_domain != domain_lower
            || is_automated_local_part(local_part)
        {
            continue;
        }
        let display_name = display_name.filter(|name| !name.eq_ignore_ascii_case(&email));
        colleagues.push(SenderColleague {
            email,
            display_name,
            message_count: count_raw.max(1) as u64,
        });
    }

    colleagues.sort_by(|a, b| {
        b.message_count
            .cmp(&a.message_count)
            .then_with(|| a.email.cmp(&b.email))
    });
    colleagues.truncate(max_colleagues);
    Ok(colleagues)
}

pub fn get_sender_profile(
    conn: &mut Connection,
    sender_addr: &str,
    recent_limit: usize,
) -> StoreResult<SenderProfile> {
    let normalized = normalize_sender_addr(sender_addr);
    if normalized.is_empty() {
        return Err(StoreError::InvalidState(
            "sender_addr cannot be empty".to_owned(),
        ));
    }
    let limit = recent_limit.clamp(1, 20);

    let dedup_cte = format!(
        "WITH deduped AS (
             SELECT m.*,
                    ROW_NUMBER() OVER (
                        PARTITION BY m.account_id, COALESCE(NULLIF(trim(m.message_id_header), ''), m.id)
                        ORDER BY CASE WHEN lower(m.folder_path) = 'inbox' THEN 0 ELSE 1 END, m.date_ts DESC, m.id DESC
                    ) AS rn
             FROM messages m
             WHERE lower(trim(m.from_addr)) = ?1
               AND {VISIBLE_MESSAGE_WHERE}
         )"
    );

    let stats_sql = format!(
        "{dedup_cte}
         SELECT COUNT(*),
                COALESCE(SUM(CASE WHEN is_read = 0 THEN 1 ELSE 0 END), 0),
                MIN(date_ts),
                MAX(date_ts)
         FROM deduped
         WHERE rn = 1"
    );
    let (total_messages, unread_messages, first_seen_ts, last_seen_ts): (
        u64,
        u64,
        Option<i64>,
        Option<i64>,
    ) = conn.query_row(&stats_sql, params![&normalized], |r| {
        Ok((
            r.get::<_, i64>(0)?.max(0) as u64,
            r.get::<_, i64>(1)?.max(0) as u64,
            r.get(2)?,
            r.get(3)?,
        ))
    })?;

    let name_sql = format!(
        "{dedup_cte}
         SELECT trim(from_name)
         FROM deduped
         WHERE rn = 1
           AND from_name IS NOT NULL
           AND trim(from_name) != ''
         ORDER BY date_ts DESC, id DESC
         LIMIT 1"
    );
    let sender_name: Option<String> = conn
        .query_row(&name_sql, params![&normalized], |r| r.get(0))
        .optional()?;

    let att_sql = format!(
        "{dedup_cte}
         SELECT COUNT(*)
         FROM message_attachments ma
         INNER JOIN deduped d ON d.id = ma.message_id AND d.rn = 1
         WHERE ma.is_inline = 0"
    );
    let attachment_count: u64 = conn.query_row(&att_sql, params![&normalized], |r| {
        Ok(r.get::<_, i64>(0)?.max(0) as u64)
    })?;

    let preference = get_sender_preference(conn, &normalized)?;
    let is_vip = preference.as_ref().and_then(|p| p.is_vip).unwrap_or(false);

    let is_trusted_remote: bool = conn.query_row(
        "SELECT EXISTS (SELECT 1 FROM trusted_senders WHERE sender_addr = ?1)",
        params![&normalized],
        |r| Ok(r.get::<_, i32>(0)? != 0),
    )?;

    let recent_sql = format!(
        "{dedup_cte}
         SELECT d.id, d.account_id, d.folder_path, d.uid, d.message_id_header, d.thread_id, d.subject,
                d.from_name, d.from_addr, d.to_json, d.date_ts, d.snippet, d.is_read, d.is_starred, d.is_draft,
                d.has_attachments, d.needs_reply, d.snooze_until_ts, d.follow_up_at_ts, d.otp_code, d.otp_service,
                d.mail_category, d.category_source, d.list_unsubscribe_url, d.list_unsubscribe_mailto, d.list_unsubscribe_post,
                EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(d.from_addr)) AND sp.is_vip = 1) AS is_vip,
                d.is_pinned
         FROM deduped d
         WHERE d.rn = 1
         ORDER BY d.date_ts DESC, d.id DESC
         LIMIT ?2"
    );
    let mut stmt = conn.prepare(&recent_sql)?;
    let rows = stmt.query_map(params![&normalized, limit as i64], map_message_summary)?;
    let mut recent_messages = Vec::new();
    for r in rows {
        recent_messages.push(r?);
    }
    drop(stmt);
    hydrate_message_labels(conn, &mut recent_messages)?;
    hydrate_muted_threads(conn, &mut recent_messages)?;

    let colleagues = match extract_organization_domain(&normalized) {
        Some(domain) => query_domain_colleagues(conn, &normalized, domain, MAX_DOMAIN_COLLEAGUES)?,
        None => Vec::new(),
    };

    Ok(SenderProfile {
        sender_addr: normalized,
        sender_name,
        total_messages,
        unread_messages,
        attachment_count,
        first_seen_ts,
        last_seen_ts,
        is_vip,
        is_trusted_remote,
        preference,
        recent_messages,
        colleagues,
    })
}
