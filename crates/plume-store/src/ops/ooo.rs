#![forbid(unsafe_code)]

use super::{normalize_sender_addr, now_unix};
use crate::{StoreError, StoreResult};
use plume_core::{
    AccountConfig, AccountId, OutOfOfficeConfig, OutOfOfficeEvalInput, OutOfOfficePreviewItem,
    OutOfOfficePreviewReport, OutOfOfficeReplyLogEntry, evaluate_ooo_eligibility,
};
use rusqlite::{Connection, OptionalExtension, params};

const DEFAULT_PREVIEW_LIMIT: usize = 20;
const MAX_PREVIEW_LIMIT: usize = 50;
const DEFAULT_LOG_LIMIT: usize = 50;
const MAX_LOG_LIMIT: usize = 200;

pub fn get_ooo_config(conn: &Connection, account_id: &AccountId) -> StoreResult<OutOfOfficeConfig> {
    let raw: Option<String> = conn
        .query_row(
            "SELECT config_json FROM account_out_of_office WHERE account_id = ?1",
            params![account_id.as_str()],
            |row| row.get(0),
        )
        .optional()?;

    match raw {
        Some(json) => {
            let mut cfg: OutOfOfficeConfig = serde_json::from_str(&json)?;
            if cfg.account_id.trim().is_empty() {
                cfg.account_id = account_id.as_str().to_owned();
            }
            Ok(cfg)
        }
        None => Ok(OutOfOfficeConfig::default_for_account(account_id.as_str())),
    }
}

pub fn list_ooo_configs(conn: &Connection) -> StoreResult<Vec<OutOfOfficeConfig>> {
    let mut stmt = conn.prepare(
        "SELECT config_json FROM account_out_of_office ORDER BY updated_at_ts DESC, account_id ASC",
    )?;
    let rows = stmt.query_map([], |row| row.get::<_, String>(0))?;
    let mut out = Vec::new();
    for row in rows {
        out.push(serde_json::from_str(&row?)?);
    }
    Ok(out)
}

pub fn set_ooo_config(
    conn: &mut Connection,
    config: &OutOfOfficeConfig,
) -> StoreResult<OutOfOfficeConfig> {
    let mut normalized = config.clone();
    normalized
        .validate_and_normalize()
        .map_err(StoreError::InvalidState)?;
    let now = now_unix();
    normalized.updated_at_ts = now;
    let json = serde_json::to_string(&normalized)?;
    conn.execute(
        "INSERT INTO account_out_of_office (account_id, config_json, updated_at_ts)
         VALUES (?1, ?2, ?3)
         ON CONFLICT(account_id) DO UPDATE SET
             config_json = excluded.config_json,
             updated_at_ts = excluded.updated_at_ts",
        params![normalized.account_id, json, now],
    )?;
    Ok(normalized)
}

pub fn record_ooo_reply(
    conn: &mut Connection,
    account_id: &AccountId,
    sender_addr: &str,
    replied_ts: i64,
) -> StoreResult<()> {
    let normalized_sender = normalize_sender_addr(sender_addr);
    if normalized_sender.is_empty() {
        return Err(StoreError::InvalidState(
            "sender_addr must not be empty".to_owned(),
        ));
    }
    conn.execute(
        "INSERT INTO ooo_reply_log (account_id, sender_addr, last_replied_ts)
         VALUES (?1, ?2, ?3)
         ON CONFLICT(account_id, sender_addr) DO UPDATE SET
             last_replied_ts = excluded.last_replied_ts",
        params![account_id.as_str(), normalized_sender, replied_ts],
    )?;
    Ok(())
}

pub fn get_ooo_reply_ts(
    conn: &Connection,
    account_id: &AccountId,
    sender_addr: &str,
) -> StoreResult<Option<i64>> {
    let normalized_sender = normalize_sender_addr(sender_addr);
    if normalized_sender.is_empty() {
        return Ok(None);
    }
    let ts: Option<i64> = conn
        .query_row(
            "SELECT last_replied_ts FROM ooo_reply_log
             WHERE account_id = ?1 AND sender_addr = ?2",
            params![account_id.as_str(), normalized_sender],
            |row| row.get(0),
        )
        .optional()?;
    Ok(ts)
}

pub fn list_ooo_reply_log(
    conn: &Connection,
    account_id: &AccountId,
    limit: usize,
) -> StoreResult<Vec<OutOfOfficeReplyLogEntry>> {
    let effective_limit = if limit == 0 {
        DEFAULT_LOG_LIMIT
    } else {
        limit.min(MAX_LOG_LIMIT)
    };
    let mut stmt = conn.prepare(
        "SELECT account_id, sender_addr, last_replied_ts
         FROM ooo_reply_log
         WHERE account_id = ?1
         ORDER BY last_replied_ts DESC, sender_addr ASC
         LIMIT ?2",
    )?;
    let rows = stmt.query_map(params![account_id.as_str(), effective_limit as i64], |r| {
        Ok(OutOfOfficeReplyLogEntry {
            account_id: r.get(0)?,
            sender_addr: r.get(1)?,
            last_replied_ts: r.get(2)?,
        })
    })?;
    let mut out = Vec::new();
    for row in rows {
        out.push(row?);
    }
    Ok(out)
}

pub fn clear_ooo_reply_log(
    conn: &mut Connection,
    account_id: &AccountId,
    sender_addr: Option<&str>,
) -> StoreResult<usize> {
    let removed = match sender_addr {
        Some(raw) => {
            let normalized = normalize_sender_addr(raw);
            if normalized.is_empty() {
                return Err(StoreError::InvalidState(
                    "sender_addr must not be empty".to_owned(),
                ));
            }
            conn.execute(
                "DELETE FROM ooo_reply_log WHERE account_id = ?1 AND sender_addr = ?2",
                params![account_id.as_str(), normalized],
            )?
        }
        None => conn.execute(
            "DELETE FROM ooo_reply_log WHERE account_id = ?1",
            params![account_id.as_str()],
        )?,
    };
    Ok(removed)
}

pub fn is_ooo_known_sender(conn: &Connection, sender_addr: &str) -> StoreResult<bool> {
    let normalized = normalize_sender_addr(sender_addr);
    if normalized.is_empty() {
        return Ok(false);
    }
    let known: i32 = conn.query_row(
        "SELECT EXISTS(
            SELECT 1 FROM trusted_senders ts
            WHERE lower(ts.sender_addr) = ?1
        ) OR EXISTS(
            SELECT 1 FROM sender_preferences sp
            WHERE lower(sp.sender_addr) = ?1 AND sp.is_vip = 1
        )",
        params![normalized],
        |r| r.get(0),
    )?;
    Ok(known != 0)
}

pub fn preview_ooo_for_account(
    conn: &Connection,
    account_id: &AccountId,
    config_override: Option<OutOfOfficeConfig>,
    now_ts: i64,
    limit: usize,
) -> StoreResult<OutOfOfficePreviewReport> {
    let account_json: Option<String> = conn
        .query_row(
            "SELECT config_json FROM accounts WHERE id = ?1",
            params![account_id.as_str()],
            |row| row.get(0),
        )
        .optional()?;

    let account_email = match account_json {
        Some(json) => {
            let acct: AccountConfig = serde_json::from_str(&json)?;
            acct.email.address
        }
        None => {
            return Err(StoreError::NotFound(format!(
                "account not found: {}",
                account_id.as_str()
            )));
        }
    };

    let effective_config = match config_override {
        Some(mut cfg) => {
            if cfg.account_id.trim().is_empty() {
                cfg.account_id = account_id.as_str().to_owned();
            }
            cfg.validate_and_normalize()
                .map_err(StoreError::InvalidState)?;
            cfg
        }
        None => get_ooo_config(conn, account_id)?,
    };

    let effective_limit = if limit == 0 {
        DEFAULT_PREVIEW_LIMIT
    } else {
        limit.min(MAX_PREVIEW_LIMIT)
    };

    let mut stmt = conn.prepare(
        "SELECT m.id,
                m.from_name,
                m.from_addr,
                m.subject,
                m.date_ts,
                m.is_automated,
                m.list_unsubscribe_url,
                m.list_unsubscribe_mailto,
                (
                    EXISTS(
                        SELECT 1 FROM trusted_senders ts
                        WHERE lower(ts.sender_addr) = lower(trim(m.from_addr))
                    )
                    OR EXISTS(
                        SELECT 1 FROM sender_preferences sp
                        WHERE lower(sp.sender_addr) = lower(trim(m.from_addr))
                          AND sp.is_vip = 1
                    )
                ) AS is_known_sender,
                (
                    SELECT r.last_replied_ts FROM ooo_reply_log r
                    WHERE r.account_id = m.account_id
                      AND r.sender_addr = lower(trim(m.from_addr))
                ) AS last_replied_ts
         FROM messages m
         LEFT JOIN folders f
           ON f.account_id = m.account_id AND f.path = m.folder_path
         WHERE m.account_id = ?1
           AND m.is_draft = 0
           AND COALESCE(f.special_use, '') NOT IN ('trash', 'junk', 'sent', 'drafts')
           AND lower(m.folder_path) NOT LIKE '%trash%'
           AND lower(m.folder_path) NOT LIKE '%sent%'
           AND lower(m.folder_path) NOT LIKE '%draft%'
           AND lower(m.folder_path) NOT LIKE '%junk%'
           AND lower(m.folder_path) NOT LIKE '%spam%'
         ORDER BY m.date_ts DESC
         LIMIT ?2",
    )?;

    struct CandidateRow {
        id: String,
        from_name: Option<String>,
        from_addr: String,
        subject: String,
        date_ts: i64,
        is_automated: bool,
        list_unsubscribe_url: Option<String>,
        list_unsubscribe_mailto: Option<String>,
        is_known_sender: bool,
        last_replied_ts: Option<i64>,
    }

    let rows = stmt
        .query_map(params![account_id.as_str(), effective_limit as i64], |r| {
            Ok(CandidateRow {
                id: r.get(0)?,
                from_name: r.get(1)?,
                from_addr: r.get(2)?,
                subject: r.get(3)?,
                date_ts: r.get(4)?,
                is_automated: r.get::<_, i32>(5)? != 0,
                list_unsubscribe_url: r.get(6)?,
                list_unsubscribe_mailto: r.get(7)?,
                is_known_sender: r.get::<_, i32>(8)? != 0,
                last_replied_ts: r.get(9)?,
            })
        })?
        .collect::<rusqlite::Result<Vec<_>>>()?;

    let mut eligible_count = 0usize;
    let mut skipped_count = 0usize;
    let mut items = Vec::with_capacity(rows.len());

    for row in rows {
        let eval_input = OutOfOfficeEvalInput {
            account_email: &account_email,
            sender_addr: &row.from_addr,
            is_automated: row.is_automated,
            list_unsubscribe_url: row.list_unsubscribe_url.as_deref(),
            list_unsubscribe_mailto: row.list_unsubscribe_mailto.as_deref(),
            is_known_sender: row.is_known_sender,
            last_replied_ts: row.last_replied_ts,
            now_ts,
        };
        let decision = evaluate_ooo_eligibility(&effective_config, &eval_input);
        if decision.is_eligible() {
            eligible_count += 1;
        } else {
            skipped_count += 1;
        }
        items.push(OutOfOfficePreviewItem {
            message_id: row.id,
            sender_name: row.from_name,
            sender_addr: row.from_addr,
            subject: row.subject,
            date_ts: row.date_ts,
            eligible: decision.is_eligible(),
            skip_reason: decision.skip_reason(),
        });
    }

    Ok(OutOfOfficePreviewReport {
        account_id: account_id.as_str().to_owned(),
        evaluated_at_ts: now_ts,
        eligible_count,
        skipped_count,
        items,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{UpsertMessageInput, ops, schema};
    use plume_core::{
        AccountColor, AccountProtocol, EmailAddress, FolderPath, MessageId, MessageUid,
        OutOfOfficeSkipReason,
    };

    fn setup_conn() -> Connection {
        let mut conn = Connection::open_in_memory().unwrap();
        schema::initialize_schema(&conn).unwrap();
        ops::upsert_account(
            &mut conn,
            &AccountConfig {
                id: AccountId::new("acct-work"),
                display_name: "Work".to_owned(),
                email: EmailAddress::new(Some("Alex".to_owned()), "alex@studio.dev"),
                color: AccountColor::Blue,
                protocol: AccountProtocol::ImapSmtp,
                imap: None,
                smtp: None,
                oauth: None,
                proxy: None,
                signature: None,
                enabled: true,
                sync_on_start: true,
                jmap_session_url: None,
                secret: None,
            },
        )
        .unwrap();
        conn
    }

    #[test]
    fn ooo_config_round_trip_and_cooldown_log() {
        let mut conn = setup_conn();
        let acct = AccountId::new("acct-work");

        // Default when not configured
        let initial = get_ooo_config(&conn, &acct).unwrap();
        assert!(!initial.enabled);
        assert_eq!(initial.account_id, "acct-work");
        assert_eq!(initial.reply_once_per_sender_days, 7);

        // Save config with normalization
        let saved = set_ooo_config(
            &mut conn,
            &OutOfOfficeConfig {
                account_id: "acct-work".to_owned(),
                enabled: true,
                start_ts: Some(1_700_000_000),
                end_ts: Some(1_700_500_000),
                subject_prefix: "PTO:".to_owned(),
                body_template: "On annual leave.".to_owned(),
                only_known_senders: false,
                reply_once_per_sender_days: 99,
                excluded_domains: vec!["@Alerts.Example.COM".to_owned()],
                updated_at_ts: 0,
            },
        )
        .unwrap();
        assert_eq!(saved.reply_once_per_sender_days, 30);
        assert_eq!(
            saved.excluded_domains,
            vec!["alerts.example.com".to_owned()]
        );
        assert!(saved.updated_at_ts > 0);

        let fetched = get_ooo_config(&conn, &acct).unwrap();
        assert_eq!(fetched, saved);
        assert_eq!(list_ooo_configs(&conn).unwrap().len(), 1);

        // Cooldown log record, lookup, and clear
        assert_eq!(
            get_ooo_reply_ts(&conn, &acct, "Alice@Partner.IO").unwrap(),
            None
        );
        record_ooo_reply(&mut conn, &acct, "Alice@Partner.IO", 1_700_100_000).unwrap();
        assert_eq!(
            get_ooo_reply_ts(&conn, &acct, "alice@partner.io").unwrap(),
            Some(1_700_100_000)
        );
        assert_eq!(clear_ooo_reply_log(&mut conn, &acct, None).unwrap(), 1);
        assert_eq!(
            get_ooo_reply_ts(&conn, &acct, "alice@partner.io").unwrap(),
            None
        );
    }

    #[test]
    fn list_and_clear_ooo_reply_log_supports_ordering_and_single_sender_reset() {
        let mut conn = setup_conn();
        let acct = AccountId::new("acct-work");

        record_ooo_reply(&mut conn, &acct, "old@partner.io", 1_700_000_000).unwrap();
        record_ooo_reply(&mut conn, &acct, "Middle@Partner.io", 1_700_050_000).unwrap();
        record_ooo_reply(&mut conn, &acct, "newest@partner.io", 1_700_100_000).unwrap();

        let listed = list_ooo_reply_log(&conn, &acct, 2).unwrap();
        assert_eq!(listed.len(), 2);
        assert_eq!(listed[0].sender_addr, "newest@partner.io");
        assert_eq!(listed[1].sender_addr, "middle@partner.io");

        assert_eq!(
            clear_ooo_reply_log(&mut conn, &acct, Some("  MIDDLE@partner.io ")).unwrap(),
            1
        );
        let after_single = list_ooo_reply_log(&conn, &acct, 10).unwrap();
        assert_eq!(after_single.len(), 2);
        assert_eq!(after_single[0].sender_addr, "newest@partner.io");
        assert_eq!(after_single[1].sender_addr, "old@partner.io");

        assert_eq!(clear_ooo_reply_log(&mut conn, &acct, None).unwrap(), 2);
        assert!(list_ooo_reply_log(&conn, &acct, 10).unwrap().is_empty());

        // Known sender check
        assert!(!is_ooo_known_sender(&conn, "vip@acme.io").unwrap());
        conn.execute(
            "INSERT INTO trusted_senders (sender_addr, added_at_ts) VALUES (?1, ?2)",
            params!["vip@acme.io", 1_700_000_000i64],
        )
        .unwrap();
        assert!(is_ooo_known_sender(&conn, "VIP@acme.io").unwrap());
    }

    #[test]
    fn preview_ooo_evaluates_recent_inbox_messages_against_guardrails() {
        let mut conn = setup_conn();
        let acct = AccountId::new("acct-work");
        let now = 1_700_200_000i64;

        let make_msg =
            |id: &str, uid: u32, from: &str, subject: &str, auto: bool| UpsertMessageInput {
                id: MessageId::new(id),
                account_id: acct.clone(),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(uid),
                message_id_header: None,
                thread_id: format!("thr-{id}"),
                in_reply_to: None,
                references: Vec::new(),
                subject: subject.to_owned(),
                from_name: None,
                from_addr: from.to_owned(),
                to: vec![EmailAddress::new(None, "alex@studio.dev")],
                cc: Vec::new(),
                date_ts: now - i64::from(uid) * 60,
                snippet: "Hello".to_owned(),
                text_body: "Hello".to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: auto,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 256,
            };

        ops::upsert_message(
            &mut conn,
            &make_msg("m1", 1, "colleague@acme.io", "Sync", false),
        )
        .unwrap();
        ops::upsert_message(
            &mut conn,
            &make_msg("m2", 2, "no-reply@github.com", "PR merged", true),
        )
        .unwrap();
        ops::upsert_message(
            &mut conn,
            &make_msg("m3", 3, "recent@client.io", "Follow up", false),
        )
        .unwrap();
        record_ooo_reply(&mut conn, &acct, "recent@client.io", now - 3600).unwrap();

        let draft = OutOfOfficeConfig {
            account_id: "acct-work".to_owned(),
            enabled: true,
            start_ts: Some(now - 86_400),
            end_ts: Some(now + 86_400),
            subject_prefix: "Out of Office:".to_owned(),
            body_template: "Away on PTO.".to_owned(),
            only_known_senders: false,
            reply_once_per_sender_days: 7,
            excluded_domains: Vec::new(),
            updated_at_ts: 0,
        };

        let report = preview_ooo_for_account(&conn, &acct, Some(draft), now, 20).unwrap();
        assert_eq!(report.eligible_count, 1);
        assert_eq!(report.skipped_count, 2);
        assert_eq!(report.items.len(), 3);
        assert!(report.items[0].eligible);
        assert_eq!(
            report.items[1].skip_reason,
            Some(OutOfOfficeSkipReason::AutomatedOrList)
        );
        assert_eq!(
            report.items[2].skip_reason,
            Some(OutOfOfficeSkipReason::CooldownActive)
        );
    }
}
