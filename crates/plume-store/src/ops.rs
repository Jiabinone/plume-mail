use crate::{ListMessagesQuery, StoreError, StoreResult, UpsertMessageInput};
use plume_core::{
    AccountConfig, AccountId, AccountInfo, AccountSyncState, AliasId, AppSettings, AttachmentMeta,
    EmailAddress, FolderInfo, FolderPath, MessageDetail, MessageFlagsUpdate, MessageId,
    MessageSummary, MessageUid, OtpRecord, OutboxId, OutboxItem, OutboxStatus, SendRequest,
    SenderPreference, SmartFolder, SmartFolderCounts, SpecialUse, TempAlias, TempMessage,
    sanitize_email_html,
};
use rusqlite::{Connection, OptionalExtension, Row, params};

fn now_unix() -> i64 {
    time::OffsetDateTime::now_utc().unix_timestamp()
}

pub fn upsert_account(conn: &mut Connection, config: &AccountConfig) -> StoreResult<()> {
    let now = now_unix();
    let json = serde_json::to_string(config)?;
    conn.execute(
        "INSERT INTO accounts (id, config_json, state, created_at_ts, updated_at_ts)
         VALUES (?1, ?2, 'idle', ?3, ?3)
         ON CONFLICT(id) DO UPDATE SET config_json = excluded.config_json, updated_at_ts = excluded.updated_at_ts",
        params![config.id.as_str(), json, now],
    )?;
    Ok(())
}

pub fn delete_account(conn: &mut Connection, account_id: &AccountId) -> StoreResult<()> {
    conn.execute(
        "DELETE FROM messages_fts WHERE account_id = ?1",
        params![account_id.as_str()],
    )?;
    conn.execute(
        "DELETE FROM message_bodies WHERE account_id = ?1",
        params![account_id.as_str()],
    )?;
    conn.execute(
        "DELETE FROM outbox WHERE account_id = ?1",
        params![account_id.as_str()],
    )?;
    conn.execute(
        "DELETE FROM accounts WHERE id = ?1",
        params![account_id.as_str()],
    )?;
    Ok(())
}

pub fn list_account_configs(conn: &mut Connection) -> StoreResult<Vec<AccountConfig>> {
    let mut stmt = conn.prepare("SELECT config_json FROM accounts ORDER BY created_at_ts ASC")?;
    let rows = stmt.query_map([], |row| row.get::<_, String>(0))?;
    let mut out = Vec::new();
    for row in rows {
        out.push(serde_json::from_str(&row?)?);
    }
    Ok(out)
}

pub fn get_account_config(
    conn: &mut Connection,
    account_id: &AccountId,
) -> StoreResult<AccountConfig> {
    let json: Option<String> = conn
        .query_row(
            "SELECT config_json FROM accounts WHERE id = ?1",
            params![account_id.as_str()],
            |r| r.get(0),
        )
        .optional()?;
    let json = json.ok_or_else(|| StoreError::NotFound(format!("account '{account_id}'")))?;
    Ok(serde_json::from_str(&json)?)
}

pub fn list_account_infos(conn: &mut Connection) -> StoreResult<Vec<AccountInfo>> {
    let mut stmt = conn.prepare(
        "SELECT a.config_json, a.state, a.last_sync_ts, a.last_error,
                COALESCE((SELECT COUNT(*) FROM messages m WHERE m.account_id = a.id AND m.is_read = 0 AND m.snooze_until_ts IS NULL AND lower(m.folder_path) = 'inbox'), 0)
         FROM accounts a
         ORDER BY a.created_at_ts ASC",
    )?;
    let rows = stmt.query_map([], |r| {
        Ok((
            r.get::<_, String>(0)?,
            r.get::<_, String>(1)?,
            r.get::<_, Option<i64>>(2)?,
            r.get::<_, Option<String>>(3)?,
            r.get::<_, u64>(4)?,
        ))
    })?;
    let mut out = Vec::new();
    for row in rows {
        let (cfg_json, state_str, last_sync_ts, last_error, unread_count) = row?;
        let cfg: AccountConfig = serde_json::from_str(&cfg_json)?;
        let state = parse_sync_state(&state_str);
        out.push(AccountInfo {
            id: cfg.id,
            display_name: cfg.display_name,
            email: cfg.email,
            color: cfg.color,
            protocol: cfg.protocol,
            enabled: cfg.enabled,
            proxy: cfg.proxy,
            state: if cfg.enabled {
                state
            } else {
                AccountSyncState::Disabled
            },
            unread_count,
            last_sync_ts,
            last_error,
        });
    }
    Ok(out)
}

pub fn set_account_state(
    conn: &mut Connection,
    account_id: &AccountId,
    state: AccountSyncState,
    last_sync_ts: Option<i64>,
    last_error: Option<&str>,
) -> StoreResult<()> {
    let state_str = serde_json::to_value(state)?
        .as_str()
        .unwrap_or("idle")
        .to_owned();
    conn.execute(
        "UPDATE accounts
         SET state = ?2,
             last_sync_ts = COALESCE(?3, last_sync_ts),
             last_error = ?4,
             updated_at_ts = ?5
         WHERE id = ?1",
        params![
            account_id.as_str(),
            state_str,
            last_sync_ts,
            last_error,
            now_unix()
        ],
    )?;
    Ok(())
}

pub fn upsert_folders(
    conn: &mut Connection,
    account_id: &AccountId,
    folders: &[FolderInfo],
) -> StoreResult<()> {
    let tx = conn.transaction()?;
    for f in folders {
        let su = serde_json::to_value(f.special_use)?
            .as_str()
            .unwrap_or("custom")
            .to_owned();
        tx.execute(
            "INSERT INTO folders (account_id, path, display_name, special_use, unread_count, total_count)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6)
             ON CONFLICT(account_id, path) DO UPDATE SET
                 display_name = excluded.display_name,
                 special_use = excluded.special_use,
                 unread_count = excluded.unread_count,
                 total_count = excluded.total_count",
            params![
                account_id.as_str(),
                f.path.as_str(),
                &f.display_name,
                su,
                f.unread_count,
                f.total_count
            ],
        )?;
    }
    if !folders.is_empty() {
        let mut placeholders = Vec::with_capacity(folders.len());
        let mut del_params: Vec<rusqlite::types::Value> =
            vec![rusqlite::types::Value::Text(account_id.as_str().to_owned())];
        for f in folders {
            del_params.push(rusqlite::types::Value::Text(f.path.as_str().to_owned()));
            placeholders.push(format!("?{}", del_params.len()));
        }
        let sql = format!(
            "DELETE FROM folders WHERE account_id = ?1 AND path NOT IN ({})",
            placeholders.join(", ")
        );
        tx.execute(&sql, rusqlite::params_from_iter(del_params))?;

        // Migrate any legacy orphan 'Archive' rows to the account's real archive/all folder
        if !folders.iter().any(|f| f.path.as_str() == "Archive")
            && let Some(real_archive) = folders
                .iter()
                .find(|f| f.special_use == SpecialUse::Archive)
                .or_else(|| folders.iter().find(|f| f.special_use == SpecialUse::All))
        {
            tx.execute(
                "UPDATE messages SET folder_path = ?2 WHERE account_id = ?1 AND folder_path = 'Archive'",
                params![account_id.as_str(), real_archive.path.as_str()],
            )?;
        }
    }
    tx.commit()?;
    Ok(())
}

pub fn list_folders(
    conn: &mut Connection,
    account_id: Option<&AccountId>,
) -> StoreResult<Vec<FolderInfo>> {
    let total_expr = "CASE WHEN f.special_use = 'flagged' THEN \
        (SELECT COUNT(DISTINCT COALESCE(NULLIF(m.message_id_header, ''), m.id)) \
         FROM messages m \
         WHERE m.account_id = f.account_id \
           AND (m.folder_path = f.path OR m.is_starred = 1) \
           AND lower(m.folder_path) NOT LIKE '%trash%' \
           AND NOT EXISTS (SELECT 1 FROM folders tf WHERE tf.account_id = m.account_id AND tf.path = m.folder_path AND tf.special_use = 'trash')) \
        ELSE COALESCE((SELECT COUNT(*) FROM messages m WHERE m.account_id = f.account_id AND m.folder_path = f.path), f.total_count) END";
    let sql = if account_id.is_some() {
        format!(
            "SELECT f.account_id, f.path, f.display_name, f.special_use,
                    COALESCE((SELECT COUNT(*) FROM messages m WHERE m.account_id = f.account_id AND m.folder_path = f.path AND m.is_read = 0 AND m.snooze_until_ts IS NULL), f.unread_count),
                    {total_expr}
             FROM folders f WHERE f.account_id = ?1 ORDER BY f.path ASC"
        )
    } else {
        format!(
            "SELECT f.account_id, f.path, f.display_name, f.special_use,
                    COALESCE((SELECT COUNT(*) FROM messages m WHERE m.account_id = f.account_id AND m.folder_path = f.path AND m.is_read = 0 AND m.snooze_until_ts IS NULL), f.unread_count),
                    {total_expr}
             FROM folders f ORDER BY f.account_id ASC, f.path ASC"
        )
    };
    let mut stmt = conn.prepare(&sql)?;
    let mut out = Vec::new();
    let mut collect = |r: &Row<'_>| -> rusqlite::Result<FolderInfo> {
        let su_str: String = r.get(3)?;
        let special_use: SpecialUse =
            serde_json::from_value(serde_json::Value::String(su_str)).unwrap_or(SpecialUse::Custom);
        Ok(FolderInfo {
            account_id: AccountId::new(r.get::<_, String>(0)?),
            path: FolderPath::new(r.get::<_, String>(1)?),
            display_name: r.get(2)?,
            special_use,
            unread_count: r.get(4)?,
            total_count: r.get(5)?,
        })
    };
    if let Some(aid) = account_id {
        let rows = stmt.query_map(params![aid.as_str()], &mut collect)?;
        for r in rows {
            out.push(r?);
        }
    } else {
        let rows = stmt.query_map([], &mut collect)?;
        for r in rows {
            out.push(r?);
        }
    }
    Ok(out)
}

pub fn get_folder_sync_cursor(
    conn: &mut Connection,
    account_id: &AccountId,
    folder: &FolderPath,
) -> StoreResult<(Option<u32>, u32)> {
    let row: Option<(Option<u32>, u32)> = conn
        .query_row(
            "SELECT uid_validity, highest_uid FROM folders WHERE account_id = ?1 AND path = ?2",
            params![account_id.as_str(), folder.as_str()],
            |r| Ok((r.get(0)?, r.get(1)?)),
        )
        .optional()?;
    Ok(row.unwrap_or((None, 0)))
}

pub fn update_folder_sync_cursor(
    conn: &mut Connection,
    account_id: &AccountId,
    folder: &FolderPath,
    uid_validity: Option<u32>,
    highest_uid: u32,
) -> StoreResult<()> {
    conn.execute(
        "UPDATE folders SET uid_validity = ?3, highest_uid = ?4 WHERE account_id = ?1 AND path = ?2",
        params![account_id.as_str(), folder.as_str(), uid_validity, highest_uid],
    )?;
    Ok(())
}

pub fn upsert_message(conn: &mut Connection, input: &UpsertMessageInput) -> StoreResult<()> {
    let tx = conn.transaction()?;
    let to_json = serde_json::to_string(&input.to)?;
    let cc_json = serde_json::to_string(&input.cc)?;
    let refs_json = serde_json::to_string(&input.references)?;
    let att_json = serde_json::to_string(&input.attachments)?;

    tx.execute(
        "INSERT INTO messages (
            id, account_id, folder_path, uid, message_id_header, thread_id, in_reply_to,
            references_json, subject, from_name, from_addr, to_json, cc_json, date_ts,
            snippet, is_read, is_starred, is_draft, has_attachments, needs_reply,
            snooze_until_ts, follow_up_at_ts, otp_code, otp_service, raw_size
         ) VALUES (
            ?1, ?2, ?3, ?4, ?5, ?6, ?7,
            ?8, ?9, ?10, ?11, ?12, ?13, ?14,
            ?15, ?16, ?17, ?18, ?19, ?20,
            ?21, ?22, ?23, ?24, ?25
         )
         ON CONFLICT(account_id, folder_path, uid) DO UPDATE SET
            subject = excluded.subject,
            snippet = excluded.snippet,
            is_read = excluded.is_read,
            is_starred = excluded.is_starred,
            is_draft = excluded.is_draft,
            has_attachments = excluded.has_attachments,
            otp_code = COALESCE(excluded.otp_code, messages.otp_code),
            otp_service = COALESCE(excluded.otp_service, messages.otp_service)",
        params![
            input.id.as_str(),
            input.account_id.as_str(),
            input.folder_path.as_str(),
            input.uid.0,
            input.message_id_header.as_deref(),
            &input.thread_id,
            input.in_reply_to.as_deref(),
            refs_json,
            &input.subject,
            input.from_name.as_deref(),
            &input.from_addr,
            to_json,
            cc_json,
            input.date_ts,
            &input.snippet,
            i32::from(input.is_read),
            i32::from(input.is_starred),
            i32::from(input.is_draft),
            i32::from(!input.attachments.is_empty()),
            i32::from(input.needs_reply),
            input.snooze_until_ts,
            input.follow_up_at_ts,
            input.otp_code.as_deref(),
            input.otp_service.as_deref(),
            input.raw_size
        ],
    )?;

    let body_key = body_cache_key(input.message_id_header.as_deref(), &input.id);
    if !input.text_body.is_empty() || input.html_body.is_some() {
        tx.execute(
            "INSERT INTO message_bodies (account_id, message_id_key, text_body, html_body, attachments_json, cached_at_ts)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6)
             ON CONFLICT(account_id, message_id_key) DO UPDATE SET
                 text_body = excluded.text_body,
                 html_body = COALESCE(excluded.html_body, message_bodies.html_body),
                 attachments_json = excluded.attachments_json,
                 cached_at_ts = excluded.cached_at_ts",
            params![
                input.account_id.as_str(),
                body_key,
                &input.text_body,
                input.html_body.as_deref(),
                att_json,
                now_unix()
            ],
        )?;
    }

    // Keep FTS5 index synchronized
    tx.execute(
        "DELETE FROM messages_fts WHERE message_id = ?1",
        params![input.id.as_str()],
    )?;
    tx.execute(
        "INSERT INTO messages_fts (message_id, account_id, subject, from_name, from_addr, snippet, text_body)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
        params![
            input.id.as_str(),
            input.account_id.as_str(),
            &input.subject,
            input.from_name.as_deref().unwrap_or(""),
            &input.from_addr,
            &input.snippet,
            &input.text_body
        ],
    )?;

    tx.commit()?;
    Ok(())
}

pub fn list_messages(
    conn: &mut Connection,
    query: &ListMessagesQuery,
) -> StoreResult<Vec<MessageSummary>> {
    let mut clauses = vec!["1=1".to_owned()];
    let mut bind_vals: Vec<rusqlite::types::Value> = Vec::new();

    if let Some(sf) = query.smart_folder {
        match sf {
            SmartFolder::UnifiedInbox => {
                clauses.push("lower(folder_path) = 'inbox'".to_owned());
                clauses.push("snooze_until_ts IS NULL".to_owned());
            }
            SmartFolder::NeedsReply => {
                clauses.push("needs_reply = 1".to_owned());
                clauses.push("snooze_until_ts IS NULL".to_owned());
                clauses.push("lower(folder_path) = 'inbox'".to_owned());
            }
            SmartFolder::FollowUp => {
                clauses.push("follow_up_at_ts IS NOT NULL".to_owned());
            }
            SmartFolder::Snoozed => {
                clauses.push("snooze_until_ts IS NOT NULL".to_owned());
            }
            SmartFolder::VerificationCodes => {
                clauses.push("otp_code IS NOT NULL".to_owned());
            }
            SmartFolder::Starred => {
                clauses.push("is_starred = 1".to_owned());
                clauses.push(
                    "lower(folder_path) NOT LIKE '%trash%' \
                     AND NOT EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'trash')"
                        .to_owned(),
                );
            }
            SmartFolder::Drafts => {
                clauses.push(
                    "(is_draft = 1 \
                      OR lower(folder_path) LIKE '%draft%' \
                      OR EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'drafts'))"
                        .to_owned(),
                );
                clauses.push(
                    "lower(folder_path) NOT LIKE '%trash%' \
                     AND lower(folder_path) NOT LIKE '%deleted%' \
                     AND lower(folder_path) NOT LIKE '%bin%' \
                     AND folder_path NOT LIKE '%已删除%' \
                     AND folder_path NOT LIKE '%废纸篓%' \
                     AND NOT EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'trash')"
                        .to_owned(),
                );
            }
            SmartFolder::Sent => {
                clauses.push(
                    "(lower(folder_path) LIKE '%sent%' \
                      OR EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'sent'))"
                        .to_owned(),
                );
            }
            SmartFolder::Archive => {
                clauses.push(
                    "(lower(folder_path) LIKE '%archive%' \
                      OR lower(folder_path) LIKE '%all mail%' \
                      OR EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use IN ('archive', 'all')))"
                        .to_owned(),
                );
            }
            SmartFolder::Trash => {
                clauses.push(
                    "(lower(folder_path) LIKE '%trash%' \
                      OR lower(folder_path) LIKE '%deleted%' \
                      OR lower(folder_path) LIKE '%bin%' \
                      OR EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'trash'))"
                        .to_owned(),
                );
            }
            SmartFolder::Scheduled | SmartFolder::TempMail => {
                // Handled via dedicated endpoints (outbox.list / tempmail.list)
                return Ok(Vec::new());
            }
        }
    }

    let is_flagged_folder = if query.smart_folder.is_none()
        && let (Some(aid), Some(folder)) = (&query.account_id, &query.folder)
    {
        let su: Option<String> = conn
            .query_row(
                "SELECT special_use FROM folders WHERE account_id = ?1 AND path = ?2",
                params![aid.as_str(), folder.as_str()],
                |r| r.get(0),
            )
            .optional()?;
        su.as_deref() == Some("flagged")
    } else {
        false
    };

    if let Some(aid) = &query.account_id {
        bind_vals.push(rusqlite::types::Value::Text(aid.0.clone()));
        clauses.push(format!("account_id = ?{}", bind_vals.len()));
    }
    if let Some(folder) = &query.folder {
        bind_vals.push(rusqlite::types::Value::Text(folder.0.clone()));
        if is_flagged_folder {
            clauses.push(format!(
                "(folder_path = ?{} OR is_starred = 1) \
                 AND lower(folder_path) NOT LIKE '%trash%' \
                 AND NOT EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'trash')",
                bind_vals.len()
            ));
        } else {
            clauses.push(format!("folder_path = ?{}", bind_vals.len()));
        }
    }
    if query.unread_only {
        clauses.push("is_read = 0".to_owned());
    }
    if let Some(sender) = &query.sender {
        bind_vals.push(rusqlite::types::Value::Text(sender.to_ascii_lowercase()));
        clauses.push(format!("lower(from_addr) = ?{}", bind_vals.len()));
    }

    let dedup_starred = is_flagged_folder || matches!(query.smart_folder, Some(SmartFolder::Starred));

    bind_vals.push(rusqlite::types::Value::Integer(query.limit as i64));
    let limit_idx = bind_vals.len();
    bind_vals.push(rusqlite::types::Value::Integer(query.offset as i64));
    let offset_idx = bind_vals.len();

    let sql = if dedup_starred {
        format!(
            "SELECT id, account_id, folder_path, uid, message_id_header, thread_id, subject,
                    from_name, from_addr, to_json, date_ts, snippet, is_read, is_starred, is_draft,
                    has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service
             FROM (
                 SELECT id, account_id, folder_path, uid, message_id_header, thread_id, subject,
                        from_name, from_addr, to_json, date_ts, snippet, is_read, is_starred, is_draft,
                        has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service,
                        ROW_NUMBER() OVER (
                            PARTITION BY account_id, COALESCE(NULLIF(message_id_header, ''), id)
                            ORDER BY CASE WHEN lower(folder_path) = 'inbox' THEN 0 ELSE 1 END, date_ts DESC
                        ) AS rn
                 FROM messages
                 WHERE {}
             )
             WHERE rn = 1
             ORDER BY date_ts DESC
             LIMIT ?{limit_idx} OFFSET ?{offset_idx}",
            clauses.join(" AND ")
        )
    } else {
        format!(
            "SELECT id, account_id, folder_path, uid, message_id_header, thread_id, subject,
                    from_name, from_addr, to_json, date_ts, snippet, is_read, is_starred, is_draft,
                    has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service
             FROM messages
             WHERE {}
             ORDER BY date_ts DESC
             LIMIT ?{limit_idx} OFFSET ?{offset_idx}",
            clauses.join(" AND ")
        )
    };

    let mut stmt = conn.prepare(&sql)?;
    let rows = stmt.query_map(rusqlite::params_from_iter(bind_vals), map_message_summary)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn get_message_detail(
    conn: &mut Connection,
    message_id: &MessageId,
    allow_remote: bool,
    block_remote_default: bool,
) -> StoreResult<MessageDetail> {
    let row = conn
        .query_row(
            "SELECT id, account_id, folder_path, uid, message_id_header, thread_id, subject,
                    from_name, from_addr, to_json, date_ts, snippet, is_read, is_starred, is_draft,
                    has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service,
                    cc_json, in_reply_to, references_json
             FROM messages WHERE id = ?1",
            params![message_id.as_str()],
            |r| {
                let summary = map_message_summary(r)?;
                let cc_json: String = r.get(21)?;
                let in_reply_to: Option<String> = r.get(22)?;
                let refs_json: String = r.get(23)?;
                Ok((summary, cc_json, in_reply_to, refs_json))
            },
        )
        .optional()?;

    let (summary, cc_json, in_reply_to, refs_json) =
        row.ok_or_else(|| StoreError::NotFound(format!("message '{message_id}'")))?;

    let cc: Vec<EmailAddress> = serde_json::from_str(&cc_json).unwrap_or_default();
    let references: Vec<String> = serde_json::from_str(&refs_json).unwrap_or_default();

    // Cross-folder body lookup by (account_id, message_id_header) first, falling back to message id
    let body_key = body_cache_key(summary.message_id_header.as_deref(), &summary.id);
    let body_row: Option<(String, Option<String>, String)> = conn
        .query_row(
            "SELECT text_body, html_body, attachments_json FROM message_bodies
             WHERE account_id = ?1 AND message_id_key = ?2",
            params![summary.account_id.as_str(), body_key],
            |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)),
        )
        .optional()?;

    let (text_body, html_body, attachments) = match body_row {
        Some((t, h, att_json)) => (
            t,
            h,
            serde_json::from_str::<Vec<AttachmentMeta>>(&att_json).unwrap_or_default(),
        ),
        None => (summary.snippet.clone(), None, Vec::new()),
    };

    let sender_trusted: bool = conn
        .query_row(
            "SELECT 1 FROM trusted_senders WHERE sender_addr = ?1",
            params![summary.from.address.to_ascii_lowercase()],
            |_| Ok(true),
        )
        .optional()?
        .unwrap_or(false);

    let effective_allow_remote = allow_remote || sender_trusted || !block_remote_default;
    let (sanitized_html, blocked_remote_count) = match &html_body {
        Some(raw) => {
            let s = sanitize_email_html(raw, effective_allow_remote);
            (Some(s.html), s.blocked_remote_count)
        }
        None => (None, 0),
    };

    Ok(MessageDetail {
        summary,
        cc,
        in_reply_to,
        references,
        text_body,
        html_body,
        sanitized_html,
        blocked_remote_count,
        remote_allowed: effective_allow_remote,
        sender_trusted,
        attachments,
    })
}

pub fn get_thread(
    conn: &mut Connection,
    message_id: &MessageId,
) -> StoreResult<Vec<MessageSummary>> {
    let thread_id: Option<String> = conn
        .query_row(
            "SELECT thread_id FROM messages WHERE id = ?1",
            params![message_id.as_str()],
            |r| r.get(0),
        )
        .optional()?;
    let thread_id =
        thread_id.ok_or_else(|| StoreError::NotFound(format!("message '{message_id}'")))?;
    let mut stmt = conn.prepare(
        "SELECT id, account_id, folder_path, uid, message_id_header, thread_id, subject,
                from_name, from_addr, to_json, date_ts, snippet, is_read, is_starred, is_draft,
                has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service
         FROM messages WHERE thread_id = ?1 ORDER BY date_ts ASC",
    )?;
    let rows = stmt.query_map(params![thread_id], map_message_summary)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn search_messages(
    conn: &mut Connection,
    query: &str,
    account_id: Option<&AccountId>,
    limit: usize,
) -> StoreResult<Vec<MessageSummary>> {
    let trimmed = query.trim();
    if trimmed.is_empty() {
        return Ok(Vec::new());
    }

    // FTS5 trigram requires >= 3 chars; fall back to LIKE for 1-2 char queries.
    if trimmed.chars().count() < 3 {
        let like = format!("%{trimmed}%");
        let sql = if account_id.is_some() {
            "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
                    m.from_name, m.from_addr, m.to_json, m.date_ts, m.snippet, m.is_read, m.is_starred, m.is_draft,
                    m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service
             FROM messages m
             WHERE m.account_id = ?2 AND (m.subject LIKE ?1 OR m.from_name LIKE ?1 OR m.from_addr LIKE ?1 OR m.snippet LIKE ?1)
             ORDER BY m.date_ts DESC LIMIT ?3"
        } else {
            "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
                    m.from_name, m.from_addr, m.to_json, m.date_ts, m.snippet, m.is_read, m.is_starred, m.is_draft,
                    m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service
             FROM messages m
             WHERE m.subject LIKE ?1 OR m.from_name LIKE ?1 OR m.from_addr LIKE ?1 OR m.snippet LIKE ?1
             ORDER BY m.date_ts DESC LIMIT ?2"
        };
        let mut stmt = conn.prepare(sql)?;
        let mut out = Vec::new();
        if let Some(aid) = account_id {
            let rows = stmt.query_map(
                params![like, aid.as_str(), limit as i64],
                map_message_summary,
            )?;
            for r in rows {
                out.push(r?);
            }
        } else {
            let rows = stmt.query_map(params![like, limit as i64], map_message_summary)?;
            for r in rows {
                out.push(r?);
            }
        }
        return Ok(out);
    }

    let escaped = trimmed.replace('"', "\"\"");
    let fts_query = format!("\"{escaped}\"");
    let sql = if account_id.is_some() {
        "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
                m.from_name, m.from_addr, m.to_json, m.date_ts, m.snippet, m.is_read, m.is_starred, m.is_draft,
                m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service
         FROM messages_fts f
         JOIN messages m ON m.id = f.message_id
         WHERE messages_fts MATCH ?1 AND m.account_id = ?2
         ORDER BY m.date_ts DESC LIMIT ?3"
    } else {
        "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
                m.from_name, m.from_addr, m.to_json, m.date_ts, m.snippet, m.is_read, m.is_starred, m.is_draft,
                m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service
         FROM messages_fts f
         JOIN messages m ON m.id = f.message_id
         WHERE messages_fts MATCH ?1
         ORDER BY m.date_ts DESC LIMIT ?2"
    };
    let mut stmt = conn.prepare(sql)?;
    let mut out = Vec::new();
    if let Some(aid) = account_id {
        let rows = stmt.query_map(
            params![fts_query, aid.as_str(), limit as i64],
            map_message_summary,
        )?;
        for r in rows {
            out.push(r?);
        }
    } else {
        let rows = stmt.query_map(params![fts_query, limit as i64], map_message_summary)?;
        for r in rows {
            out.push(r?);
        }
    }
    Ok(out)
}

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
        Ok(updated)
    })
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
    if let Some(own) = own_account_addr
        .map(str::trim)
        .filter(|s| !s.is_empty())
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
        let acct_rows = acct_stmt.query_map([], |r| {
            Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?))
        })?;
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
    }

    let candidates: Vec<Candidate> = {
        let mut stmt = conn.prepare(
            "SELECT id, account_id, folder_path, message_id_header, thread_id, in_reply_to,
                    subject, from_name, from_addr, to_json, date_ts, snippet, otp_code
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

        let body_key = body_cache_key(c.message_id_header.as_deref(), &MessageId::new(c.id.clone()));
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
            is_automated_header: false,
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
            tx.execute("UPDATE messages SET needs_reply = 0 WHERE id = ?1", params![id])?;
        }
        tx.commit()?;
    }

    Ok(to_clear.len())
}

pub fn move_message(
    conn: &mut Connection,
    message_id: &MessageId,
    to_folder: &FolderPath,
) -> StoreResult<MessageSummary> {
    let target_lower = to_folder.as_str().to_ascii_lowercase();
    let is_draft_target = target_lower.contains("draft") || to_folder.as_str().contains("草稿");
    let changed = if target_lower == "inbox" {
        conn.execute(
            "UPDATE messages SET folder_path = ?2, snooze_until_ts = NULL, is_draft = 0 WHERE id = ?1",
            params![message_id.as_str(), to_folder.as_str()],
        )?
    } else if is_draft_target {
        conn.execute(
            "UPDATE messages SET folder_path = ?2, snooze_until_ts = NULL, needs_reply = 0 WHERE id = ?1",
            params![message_id.as_str(), to_folder.as_str()],
        )?
    } else {
        conn.execute(
            "UPDATE messages SET folder_path = ?2, snooze_until_ts = NULL, needs_reply = 0, is_draft = 0 WHERE id = ?1",
            params![message_id.as_str(), to_folder.as_str()],
        )?
    };
    if changed == 0 {
        return Err(StoreError::NotFound(format!("message '{message_id}'")));
    }
    get_message_summary(conn, message_id)
}

pub fn delete_message(
    conn: &mut Connection,
    message_id: &MessageId,
) -> StoreResult<MessageSummary> {
    let summary = get_message_summary(conn, message_id)?;
    conn.execute(
        "DELETE FROM messages_fts WHERE message_id = ?1",
        params![message_id.as_str()],
    )?;
    conn.execute(
        "DELETE FROM messages WHERE id = ?1",
        params![message_id.as_str()],
    )?;
    Ok(summary)
}

pub fn set_snooze(
    conn: &mut Connection,
    message_id: &MessageId,
    until_ts: Option<i64>,
) -> StoreResult<MessageSummary> {
    let changed = conn.execute(
        "UPDATE messages SET snooze_until_ts = ?2 WHERE id = ?1",
        params![message_id.as_str(), until_ts],
    )?;
    if changed == 0 {
        return Err(StoreError::NotFound(format!("message '{message_id}'")));
    }
    get_message_summary(conn, message_id)
}

pub fn wake_expired_snoozes(
    conn: &mut Connection,
    now_ts: i64,
) -> StoreResult<Vec<(MessageId, AccountId, String)>> {
    let mut stmt = conn.prepare(
        "SELECT id, account_id, subject FROM messages WHERE snooze_until_ts IS NOT NULL AND snooze_until_ts <= ?1",
    )?;
    let expired: Vec<(MessageId, AccountId, String)> = stmt
        .query_map(params![now_ts], |r| {
            Ok((
                MessageId::new(r.get::<_, String>(0)?),
                AccountId::new(r.get::<_, String>(1)?),
                r.get::<_, String>(2)?,
            ))
        })?
        .collect::<rusqlite::Result<_>>()?;
    for (mid, _, _) in &expired {
        conn.execute(
            "UPDATE messages SET snooze_until_ts = NULL, is_read = 0 WHERE id = ?1",
            params![mid.as_str()],
        )?;
    }
    Ok(expired)
}

pub fn set_follow_up(
    conn: &mut Connection,
    message_id: &MessageId,
    remind_at_ts: Option<i64>,
) -> StoreResult<MessageSummary> {
    let changed = conn.execute(
        "UPDATE messages SET follow_up_at_ts = ?2 WHERE id = ?1",
        params![message_id.as_str(), remind_at_ts],
    )?;
    if changed == 0 {
        return Err(StoreError::NotFound(format!("message '{message_id}'")));
    }
    get_message_summary(conn, message_id)
}

pub fn pop_due_follow_ups(
    conn: &mut Connection,
    now_ts: i64,
) -> StoreResult<Vec<(MessageId, AccountId, String)>> {
    let mut stmt = conn.prepare(
        "SELECT id, account_id, subject FROM messages WHERE follow_up_at_ts IS NOT NULL AND follow_up_at_ts <= ?1",
    )?;
    let due: Vec<(MessageId, AccountId, String)> = stmt
        .query_map(params![now_ts], |r| {
            Ok((
                MessageId::new(r.get::<_, String>(0)?),
                AccountId::new(r.get::<_, String>(1)?),
                r.get::<_, String>(2)?,
            ))
        })?
        .collect::<rusqlite::Result<_>>()?;
    for (mid, _, _) in &due {
        conn.execute(
            "UPDATE messages SET follow_up_at_ts = NULL, needs_reply = 1 WHERE id = ?1",
            params![mid.as_str()],
        )?;
    }
    Ok(due)
}

pub fn list_otps(conn: &mut Connection, limit: usize) -> StoreResult<Vec<OtpRecord>> {
    let mut stmt = conn.prepare(
        "SELECT id, account_id, otp_code, otp_service, from_name, from_addr, subject, date_ts
         FROM messages
         WHERE otp_code IS NOT NULL
         ORDER BY date_ts DESC
         LIMIT ?1",
    )?;
    let rows = stmt.query_map(params![limit as i64], |r| {
        Ok(OtpRecord {
            message_id: MessageId::new(r.get::<_, String>(0)?),
            account_id: AccountId::new(r.get::<_, String>(1)?),
            code: r.get(2)?,
            service: r.get(3)?,
            from: EmailAddress {
                name: r.get(4)?,
                address: r.get(5)?,
            },
            subject: r.get(6)?,
            date_ts: r.get(7)?,
        })
    })?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn enqueue_outbox(
    conn: &mut Connection,
    req: &SendRequest,
    now_ts: i64,
    default_undo_secs: u64,
) -> StoreResult<OutboxItem> {
    // Idempotency: if idempotency_key already exists, return the existing item.
    if let Some(existing) = get_outbox_by_key(conn, &req.idempotency_key)? {
        return Ok(existing);
    }

    let id = OutboxId::new(uuid::Uuid::new_v4().to_string());
    let payload_json = serde_json::to_string(req)?;
    let (status, undo_until_ts, send_at_ts) = if let Some(send_at) = req.send_at_ts {
        if send_at > now_ts {
            (OutboxStatus::Scheduled, None, Some(send_at))
        } else {
            (OutboxStatus::Queued, None, None)
        }
    } else {
        let undo_secs = req.undo_window_secs.unwrap_or(default_undo_secs);
        if undo_secs > 0 {
            (
                OutboxStatus::UndoWindow,
                Some(now_ts + undo_secs as i64),
                None,
            )
        } else {
            (OutboxStatus::Queued, None, None)
        }
    };

    let status_str = outbox_status_str(status);
    conn.execute(
        "INSERT INTO outbox (id, idempotency_key, account_id, payload_json, status, undo_until_ts, send_at_ts, attempts, created_at_ts, updated_at_ts)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, 0, ?8, ?8)",
        params![
            id.as_str(),
            &req.idempotency_key,
            req.account_id.as_str(),
            payload_json,
            status_str,
            undo_until_ts,
            send_at_ts,
            now_ts
        ],
    )?;

    get_outbox_by_id(conn, &id)
}

pub fn cancel_outbox(
    conn: &mut Connection,
    outbox_id: &OutboxId,
    now_ts: i64,
) -> StoreResult<OutboxItem> {
    let item = get_outbox_by_id(conn, outbox_id)?;
    match item.status {
        OutboxStatus::UndoWindow | OutboxStatus::Scheduled | OutboxStatus::Queued => {
            conn.execute(
                "UPDATE outbox SET status = 'canceled', updated_at_ts = ?2 WHERE id = ?1",
                params![outbox_id.as_str(), now_ts],
            )?;
            get_outbox_by_id(conn, outbox_id)
        }
        other => Err(StoreError::InvalidState(format!(
            "cannot cancel outbox item in state '{other:?}'"
        ))),
    }
}

pub fn promote_due_outbox(conn: &mut Connection, now_ts: i64) -> StoreResult<Vec<OutboxItem>> {
    let ids: Vec<OutboxId> = {
        let mut stmt = conn.prepare(
            "SELECT id FROM outbox
             WHERE (status = 'undo_window' AND undo_until_ts <= ?1)
                OR (status = 'scheduled' AND send_at_ts <= ?1)",
        )?;
        let rows = stmt
            .query_map(params![now_ts], |r| {
                Ok(OutboxId::new(r.get::<_, String>(0)?))
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        drop(stmt);
        rows
    };
    let mut promoted = Vec::new();
    for id in ids {
        conn.execute(
            "UPDATE outbox SET status = 'queued', updated_at_ts = ?2 WHERE id = ?1",
            params![id.as_str(), now_ts],
        )?;
        promoted.push(get_outbox_by_id(conn, &id)?);
    }
    Ok(promoted)
}

pub fn claim_next_queued_outbox(
    conn: &mut Connection,
    now_ts: i64,
) -> StoreResult<Option<(OutboxItem, SendRequest)>> {
    let row: Option<(String, String)> = conn
        .query_row(
            "SELECT id, payload_json FROM outbox WHERE status = 'queued' ORDER BY created_at_ts ASC LIMIT 1",
            [],
            |r| Ok((r.get(0)?, r.get(1)?)),
        )
        .optional()?;
    let Some((id_str, payload_json)) = row else {
        return Ok(None);
    };
    let id = OutboxId::new(id_str);
    conn.execute(
        "UPDATE outbox SET status = 'sending', attempts = attempts + 1, updated_at_ts = ?2 WHERE id = ?1",
        params![id.as_str(), now_ts],
    )?;
    let item = get_outbox_by_id(conn, &id)?;
    let req: SendRequest = serde_json::from_str(&payload_json)?;
    Ok(Some((item, req)))
}

pub fn update_outbox_status(
    conn: &mut Connection,
    outbox_id: &OutboxId,
    status: OutboxStatus,
    last_error: Option<&str>,
    now_ts: i64,
) -> StoreResult<OutboxItem> {
    conn.execute(
        "UPDATE outbox SET status = ?2, last_error = ?3, updated_at_ts = ?4 WHERE id = ?1",
        params![
            outbox_id.as_str(),
            outbox_status_str(status),
            last_error,
            now_ts
        ],
    )?;
    get_outbox_by_id(conn, outbox_id)
}

pub fn list_outbox(conn: &mut Connection, pending_only: bool) -> StoreResult<Vec<OutboxItem>> {
    let sql = if pending_only {
        "SELECT id, idempotency_key, account_id, payload_json, status, undo_until_ts, send_at_ts, attempts, last_error, created_at_ts, updated_at_ts
         FROM outbox
         WHERE status IN ('undo_window', 'scheduled', 'queued', 'sending', 'sent')
         ORDER BY created_at_ts DESC"
    } else {
        "SELECT id, idempotency_key, account_id, payload_json, status, undo_until_ts, send_at_ts, attempts, last_error, created_at_ts, updated_at_ts
         FROM outbox ORDER BY created_at_ts DESC LIMIT 100"
    };
    let mut stmt = conn.prepare(sql)?;
    let rows = stmt.query_map([], map_outbox_item)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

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

fn normalize_sender_addr(sender_addr: &str) -> String {
    sender_addr.trim().to_ascii_lowercase()
}

fn map_sender_preference(r: &Row<'_>) -> rusqlite::Result<SenderPreference> {
    let auto_translate: Option<i64> = r.get(1)?;
    let force_light_paper: Option<i64> = r.get(4)?;
    Ok(SenderPreference {
        sender_addr: r.get(0)?,
        auto_translate: auto_translate.map(|v| v != 0),
        display_mode: r.get(2)?,
        engine: r.get(3)?,
        force_light_paper: force_light_paper.map(|v| v != 0),
        updated_at_ts: r.get(5)?,
    })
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
            "SELECT sender_addr, auto_translate, display_mode, engine, force_light_paper, updated_at_ts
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
        "SELECT sender_addr, auto_translate, display_mode, engine, force_light_paper, updated_at_ts
         FROM sender_preferences
         ORDER BY updated_at_ts DESC, sender_addr ASC",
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
         (sender_addr, auto_translate, display_mode, engine, force_light_paper, updated_at_ts)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6)",
        params![
            &normalized_pref.sender_addr,
            normalized_pref.auto_translate.map(i64::from),
            &normalized_pref.display_mode,
            &normalized_pref.engine,
            normalized_pref.force_light_paper.map(i64::from),
            normalized_pref.updated_at_ts,
        ],
    )?;
    Ok(Some(normalized_pref))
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

pub fn create_temp_alias(
    conn: &mut Connection,
    address: &str,
    domain: &str,
    note: Option<&str>,
    expires_at_ts: i64,
    now_ts: i64,
) -> StoreResult<TempAlias> {
    let id = AliasId::new(uuid::Uuid::new_v4().to_string());
    let addr_lower = address.trim().to_ascii_lowercase();
    conn.execute(
        "INSERT INTO temp_aliases (id, address, domain, note, expires_at_ts, created_at_ts)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6)",
        params![
            id.as_str(),
            &addr_lower,
            domain,
            note,
            expires_at_ts,
            now_ts
        ],
    )?;
    Ok(TempAlias {
        id,
        address: addr_lower,
        domain: domain.to_owned(),
        note: note.map(ToOwned::to_owned),
        expires_at_ts,
        created_at_ts: now_ts,
        message_count: 0,
    })
}

pub fn list_temp_aliases(conn: &mut Connection) -> StoreResult<Vec<TempAlias>> {
    let mut stmt = conn.prepare(
        "SELECT a.id, a.address, a.domain, a.note, a.expires_at_ts, a.created_at_ts,
                (SELECT COUNT(*) FROM temp_messages m WHERE m.alias_id = a.id)
         FROM temp_aliases a
         ORDER BY a.created_at_ts DESC",
    )?;
    let rows = stmt.query_map([], |r| {
        Ok(TempAlias {
            id: AliasId::new(r.get::<_, String>(0)?),
            address: r.get(1)?,
            domain: r.get(2)?,
            note: r.get(3)?,
            expires_at_ts: r.get(4)?,
            created_at_ts: r.get(5)?,
            message_count: r.get(6)?,
        })
    })?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn delete_temp_alias(conn: &mut Connection, alias_id: &AliasId) -> StoreResult<()> {
    conn.execute(
        "DELETE FROM temp_aliases WHERE id = ?1",
        params![alias_id.as_str()],
    )?;
    Ok(())
}

#[allow(clippy::too_many_arguments)]
pub fn insert_temp_message(
    conn: &mut Connection,
    to_address: &str,
    from_addr: &str,
    subject: &str,
    text_body: &str,
    html_body: Option<&str>,
    otp_code: Option<&str>,
    received_at_ts: i64,
) -> StoreResult<TempMessage> {
    let alias_id: Option<String> = conn
        .query_row(
            "SELECT id FROM temp_aliases WHERE address = ?1",
            params![to_address.trim().to_ascii_lowercase()],
            |r| r.get(0),
        )
        .optional()?;
    let alias_id = alias_id
        .ok_or_else(|| StoreError::NotFound(format!("temp alias for address '{to_address}'")))?;
    let id = uuid::Uuid::new_v4().to_string();
    conn.execute(
        "INSERT INTO temp_messages (id, alias_id, from_addr, subject, text_body, html_body, otp_code, received_at_ts)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)",
        params![
            &id,
            &alias_id,
            from_addr,
            subject,
            text_body,
            html_body,
            otp_code,
            received_at_ts
        ],
    )?;
    Ok(TempMessage {
        id,
        alias_id: AliasId::new(alias_id),
        from_addr: from_addr.to_owned(),
        subject: subject.to_owned(),
        text_body: text_body.to_owned(),
        html_body: html_body.map(ToOwned::to_owned),
        otp_code: otp_code.map(ToOwned::to_owned),
        received_at_ts,
    })
}

pub fn list_temp_messages(
    conn: &mut Connection,
    alias_id: &AliasId,
) -> StoreResult<Vec<TempMessage>> {
    let mut stmt = conn.prepare(
        "SELECT id, alias_id, from_addr, subject, text_body, html_body, otp_code, received_at_ts
         FROM temp_messages WHERE alias_id = ?1 ORDER BY received_at_ts DESC",
    )?;
    let rows = stmt.query_map(params![alias_id.as_str()], |r| {
        Ok(TempMessage {
            id: r.get(0)?,
            alias_id: AliasId::new(r.get::<_, String>(1)?),
            from_addr: r.get(2)?,
            subject: r.get(3)?,
            text_body: r.get(4)?,
            html_body: r.get(5)?,
            otp_code: r.get(6)?,
            received_at_ts: r.get(7)?,
        })
    })?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn purge_expired_temp_aliases(conn: &mut Connection, now_ts: i64) -> StoreResult<usize> {
    let n = conn.execute(
        "DELETE FROM temp_aliases WHERE expires_at_ts <= ?1",
        params![now_ts],
    )?;
    Ok(n)
}

pub fn get_ai_cache(conn: &mut Connection, key: &str) -> StoreResult<Option<String>> {
    let res = conn
        .query_row(
            "SELECT content_json FROM ai_cache WHERE cache_key = ?1",
            params![key],
            |r| r.get(0),
        )
        .optional()?;
    Ok(res)
}

pub fn set_ai_cache(
    conn: &mut Connection,
    key: &str,
    kind: &str,
    content_json: &str,
) -> StoreResult<()> {
    conn.execute(
        "INSERT OR REPLACE INTO ai_cache (cache_key, kind, content_json, created_at_ts)
         VALUES (?1, ?2, ?3, ?4)",
        params![key, kind, content_json, now_unix()],
    )?;
    Ok(())
}

pub fn get_settings(conn: &mut Connection) -> StoreResult<AppSettings> {
    let json: Option<String> = conn
        .query_row(
            "SELECT value_json FROM kv_settings WHERE key = 'app_settings'",
            [],
            |r| r.get(0),
        )
        .optional()?;
    match json {
        Some(s) => Ok(serde_json::from_str(&s)?),
        None => Ok(AppSettings::default()),
    }
}

pub fn save_settings(conn: &mut Connection, settings: &AppSettings) -> StoreResult<()> {
    let json = serde_json::to_string(settings)?;
    conn.execute(
        "INSERT OR REPLACE INTO kv_settings (key, value_json) VALUES ('app_settings', ?1)",
        params![json],
    )?;
    Ok(())
}

pub fn smart_folder_counts(conn: &mut Connection) -> StoreResult<(u64, SmartFolderCounts)> {
    let q =
        |sql: &str| -> StoreResult<u64> { Ok(conn.query_row(sql, [], |r| r.get::<_, u64>(0))?) };
    let unified_inbox = q(
        "SELECT COUNT(*) FROM messages WHERE lower(folder_path) = 'inbox' AND is_read = 0 AND snooze_until_ts IS NULL",
    )?;
    let needs_reply = q(
        "SELECT COUNT(*) FROM messages WHERE needs_reply = 1 AND snooze_until_ts IS NULL AND lower(folder_path) = 'inbox'",
    )?;
    let follow_up = q("SELECT COUNT(*) FROM messages WHERE follow_up_at_ts IS NOT NULL")?;
    let snoozed = q("SELECT COUNT(*) FROM messages WHERE snooze_until_ts IS NOT NULL")?;
    let verification_codes = q("SELECT COUNT(*) FROM messages WHERE otp_code IS NOT NULL")?;
    let starred = q(
        "SELECT COUNT(DISTINCT account_id || ':' || COALESCE(NULLIF(message_id_header, ''), id))
         FROM messages
         WHERE is_starred = 1
           AND lower(folder_path) NOT LIKE '%trash%'
           AND NOT EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'trash')",
    )?;
    let scheduled = q("SELECT COUNT(*) FROM outbox WHERE status IN ('scheduled', 'undo_window')")?;
    let drafts = q(
        "SELECT COUNT(*) FROM messages WHERE (is_draft = 1 \
         OR lower(folder_path) LIKE '%draft%' \
         OR EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'drafts')) \
         AND lower(folder_path) NOT LIKE '%trash%' \
         AND lower(folder_path) NOT LIKE '%deleted%' \
         AND lower(folder_path) NOT LIKE '%bin%' \
         AND folder_path NOT LIKE '%已删除%' \
         AND folder_path NOT LIKE '%废纸篓%' \
         AND NOT EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'trash')",
    )?;
    let temp_mail = q("SELECT COUNT(*) FROM temp_aliases")?;

    Ok((
        unified_inbox,
        SmartFolderCounts {
            unified_inbox,
            needs_reply,
            follow_up,
            snoozed,
            verification_codes,
            starred,
            scheduled,
            drafts,
            temp_mail,
        },
    ))
}

pub fn get_message_summary(
    conn: &mut Connection,
    message_id: &MessageId,
) -> StoreResult<MessageSummary> {
    conn.query_row(
        "SELECT id, account_id, folder_path, uid, message_id_header, thread_id, subject,
                from_name, from_addr, to_json, date_ts, snippet, is_read, is_starred, is_draft,
                has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service
         FROM messages WHERE id = ?1",
        params![message_id.as_str()],
        map_message_summary,
    )
    .optional()?
    .ok_or_else(|| StoreError::NotFound(format!("message '{message_id}'")))
}

fn get_outbox_by_id(conn: &mut Connection, id: &OutboxId) -> StoreResult<OutboxItem> {
    conn.query_row(
        "SELECT id, idempotency_key, account_id, payload_json, status, undo_until_ts, send_at_ts, attempts, last_error, created_at_ts, updated_at_ts
         FROM outbox WHERE id = ?1",
        params![id.as_str()],
        map_outbox_item,
    )
    .optional()?
    .ok_or_else(|| StoreError::NotFound(format!("outbox '{id}'")))
}

fn get_outbox_by_key(conn: &mut Connection, key: &str) -> StoreResult<Option<OutboxItem>> {
    conn.query_row(
        "SELECT id, idempotency_key, account_id, payload_json, status, undo_until_ts, send_at_ts, attempts, last_error, created_at_ts, updated_at_ts
         FROM outbox WHERE idempotency_key = ?1",
        params![key],
        map_outbox_item,
    )
    .optional()
    .map_err(StoreError::from)
}

fn map_message_summary(r: &Row<'_>) -> rusqlite::Result<MessageSummary> {
    let to_json: String = r.get(9)?;
    let to: Vec<EmailAddress> = serde_json::from_str(&to_json).unwrap_or_default();
    Ok(MessageSummary {
        id: MessageId::new(r.get::<_, String>(0)?),
        account_id: AccountId::new(r.get::<_, String>(1)?),
        folder_path: FolderPath::new(r.get::<_, String>(2)?),
        uid: MessageUid(r.get::<_, u32>(3)?),
        message_id_header: r.get(4)?,
        thread_id: r.get(5)?,
        subject: r.get(6)?,
        from: EmailAddress {
            name: r.get(7)?,
            address: r.get(8)?,
        },
        to,
        date_ts: r.get(10)?,
        snippet: r.get(11)?,
        is_read: r.get::<_, i32>(12)? != 0,
        is_starred: r.get::<_, i32>(13)? != 0,
        is_draft: r.get::<_, i32>(14)? != 0,
        has_attachments: r.get::<_, i32>(15)? != 0,
        needs_reply: r.get::<_, i32>(16)? != 0,
        snooze_until_ts: r.get(17)?,
        follow_up_at_ts: r.get(18)?,
        otp_code: r.get(19)?,
        otp_service: r.get(20)?,
    })
}

fn map_outbox_item(r: &Row<'_>) -> rusqlite::Result<OutboxItem> {
    let payload_json: String = r.get(3)?;
    let payload: SendRequest = serde_json::from_str(&payload_json).unwrap_or(SendRequest {
        account_id: AccountId::new(""),
        idempotency_key: String::new(),
        to: Vec::new(),
        cc: Vec::new(),
        bcc: Vec::new(),
        subject: String::new(),
        text_body: String::new(),
        html_body: None,
        in_reply_to: None,
        references: Vec::new(),
        attachments: Vec::new(),
        undo_window_secs: None,
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
    });
    let status_str: String = r.get(4)?;
    let status = parse_outbox_status(&status_str);
    Ok(OutboxItem {
        id: OutboxId::new(r.get::<_, String>(0)?),
        idempotency_key: r.get(1)?,
        account_id: AccountId::new(r.get::<_, String>(2)?),
        subject: payload.subject,
        to: payload.to,
        status,
        undo_until_ts: r.get(5)?,
        send_at_ts: r.get(6)?,
        attempts: r.get(7)?,
        last_error: r.get(8)?,
        created_at_ts: r.get(9)?,
        updated_at_ts: r.get(10)?,
    })
}

fn body_cache_key(message_id_header: Option<&str>, fallback_id: &MessageId) -> String {
    message_id_header
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(ToOwned::to_owned)
        .unwrap_or_else(|| fallback_id.0.clone())
}

fn parse_sync_state(s: &str) -> AccountSyncState {
    serde_json::from_value(serde_json::Value::String(s.to_owned()))
        .unwrap_or(AccountSyncState::Idle)
}

fn outbox_status_str(status: OutboxStatus) -> &'static str {
    match status {
        OutboxStatus::UndoWindow => "undo_window",
        OutboxStatus::Scheduled => "scheduled",
        OutboxStatus::Queued => "queued",
        OutboxStatus::Sending => "sending",
        OutboxStatus::Sent => "sent",
        OutboxStatus::ArchivedInSent => "archived_in_sent",
        OutboxStatus::Canceled => "canceled",
        OutboxStatus::Failed => "failed",
    }
}

fn parse_outbox_status(s: &str) -> OutboxStatus {
    match s {
        "undo_window" => OutboxStatus::UndoWindow,
        "scheduled" => OutboxStatus::Scheduled,
        "queued" => OutboxStatus::Queued,
        "sending" => OutboxStatus::Sending,
        "sent" => OutboxStatus::Sent,
        "archived_in_sent" => OutboxStatus::ArchivedInSent,
        "canceled" => OutboxStatus::Canceled,
        "failed" => OutboxStatus::Failed,
        _ => OutboxStatus::Queued,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Store;
    use plume_core::{AccountColor, AccountProtocol};

    fn sample_account() -> AccountConfig {
        AccountConfig {
            id: AccountId::new("work"),
            display_name: "Work".to_owned(),
            email: EmailAddress::new(Some("Alice".to_owned()), "alice@example.com"),
            color: AccountColor::Indigo,
            protocol: AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
        }
    }

    #[tokio::test]
    async fn fts5_chinese_trigram_and_cross_folder_body_cache() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let msg_a = UpsertMessageInput {
            id: MessageId::new("work:INBOX:1"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(1),
            message_id_header: Some("<shared-mid@example.com>".to_owned()),
            thread_id: "thread-1".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "【阿里云】登录验证码通知".to_owned(),
            from_name: Some("阿里云".to_owned()),
            from_addr: "noreply@aliyun.com".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_735_276_800,
            snippet: "您的验证码为 739204".to_owned(),
            text_body: "尊敬的用户，您的登录验证码为：739204，5分钟内有效。".to_owned(),
            html_body: Some(
                "<p>验证码 739204</p><img src=\"https://track.example.com/p.gif\"/>".to_owned(),
            ),
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: Some("739204".to_owned()),
            otp_service: Some("阿里云".to_owned()),
            raw_size: 1024,
        };
        store.upsert_message(msg_a).await.unwrap();

        // Same message_id_header in another folder without body reuses cached body!
        let msg_b = UpsertMessageInput {
            id: MessageId::new("work:All:99"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("All"),
            uid: MessageUid(99),
            message_id_header: Some("<shared-mid@example.com>".to_owned()),
            thread_id: "thread-1".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "【阿里云】登录验证码通知".to_owned(),
            from_name: Some("阿里云".to_owned()),
            from_addr: "noreply@aliyun.com".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_735_276_800,
            snippet: "您的验证码为 739204".to_owned(),
            text_body: String::new(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: Some("739204".to_owned()),
            otp_service: Some("阿里云".to_owned()),
            raw_size: 1024,
        };
        store.upsert_message(msg_b).await.unwrap();

        // Cross-folder body cache hit
        let detail = store
            .get_message_detail(MessageId::new("work:All:99"), false, true)
            .await
            .unwrap();
        assert!(detail.text_body.contains("739204"));
        assert_eq!(detail.blocked_remote_count, 1);

        // Trust sender unblocks remote images automatically
        store
            .trust_sender("noreply@aliyun.com".to_owned())
            .await
            .unwrap();
        let detail2 = store
            .get_message_detail(MessageId::new("work:All:99"), false, true)
            .await
            .unwrap();
        assert!(detail2.sender_trusted);
        assert_eq!(detail2.blocked_remote_count, 0);

        // FTS5 trigram Chinese substring search (>= 3 chars)
        let hits = store
            .search_messages("验证码".to_owned(), None, 10)
            .await
            .unwrap();
        assert!(!hits.is_empty());

        // 2-char LIKE fallback
        let short_hits = store
            .search_messages("阿里".to_owned(), None, 10)
            .await
            .unwrap();
        assert!(!short_hits.is_empty());
    }

    #[tokio::test]
    async fn outbox_idempotency_undo_and_snooze_expiry() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let req = SendRequest {
            account_id: AccountId::new("work"),
            idempotency_key: "idem-001".to_owned(),
            to: vec![EmailAddress::new(None, "bob@example.com")],
            cc: vec![],
            bcc: vec![],
            subject: "Hi Bob".to_owned(),
            text_body: "Hello".to_owned(),
            html_body: None,
            in_reply_to: None,
            references: vec![],
            attachments: vec![],
            undo_window_secs: Some(5),
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
        };
        let a = store.enqueue_outbox(req.clone(), 1000, 5).await.unwrap();
        let b = store.enqueue_outbox(req, 1001, 5).await.unwrap();
        assert_eq!(a.id, b.id);
        assert_eq!(a.status, OutboxStatus::UndoWindow);
        assert_eq!(a.undo_until_ts, Some(1005));

        let canceled = store.cancel_outbox(a.id, 1002).await.unwrap();
        assert_eq!(canceled.status, OutboxStatus::Canceled);

        // Scheduled send promotes at send_at_ts
        let req2 = SendRequest {
            account_id: AccountId::new("work"),
            idempotency_key: "idem-002".to_owned(),
            to: vec![EmailAddress::new(None, "bob@example.com")],
            cc: vec![],
            bcc: vec![],
            subject: "Scheduled".to_owned(),
            text_body: "Later".to_owned(),
            html_body: None,
            in_reply_to: None,
            references: vec![],
            attachments: vec![],
            undo_window_secs: None,
            send_at_ts: Some(2000),
            follow_up_after_secs: None,
            draft_uid: None,
        };
        let s = store.enqueue_outbox(req2, 1000, 5).await.unwrap();
        assert_eq!(s.status, OutboxStatus::Scheduled);
        assert!(store.promote_due_outbox(1500).await.unwrap().is_empty());
        let promoted = store.promote_due_outbox(2000).await.unwrap();
        assert_eq!(promoted.len(), 1);
        assert_eq!(promoted[0].status, OutboxStatus::Queued);
    }

    #[tokio::test]
    async fn upsert_folders_prunes_removed_and_starred_deduplicates_gmail_copies() {
        let store = Store::open_in_memory().unwrap();
        let acct = AccountId::new("gmail");
        store
            .upsert_account(AccountConfig {
                id: acct.clone(),
                display_name: "Gmail".to_owned(),
                email: EmailAddress::new(Some("Gmail".to_owned()), "u@gmail.com"),
                color: AccountColor::Blue,
                protocol: AccountProtocol::ImapSmtp,
                enabled: true,
                proxy: None,
                sync_on_start: true,
                imap: None,
                smtp: None,
                jmap_session_url: None,
                oauth: None,
                secret: None,
            })
            .await
            .unwrap();

        // Initial folders include non-selectable [Gmail]
        store
            .upsert_folders(
                acct.clone(),
                vec![
                    FolderInfo {
                        account_id: acct.clone(),
                        path: FolderPath::new("INBOX"),
                        display_name: "INBOX".to_owned(),
                        special_use: SpecialUse::Inbox,
                        unread_count: 0,
                        total_count: 0,
                    },
                    FolderInfo {
                        account_id: acct.clone(),
                        path: FolderPath::new("[Gmail]"),
                        display_name: "[Gmail]".to_owned(),
                        special_use: SpecialUse::Custom,
                        unread_count: 0,
                        total_count: 0,
                    },
                    FolderInfo {
                        account_id: acct.clone(),
                        path: FolderPath::new("[Gmail]/Starred"),
                        display_name: "Starred".to_owned(),
                        special_use: SpecialUse::Flagged,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        // Second sync omits [Gmail] -> pruned automatically
        store
            .upsert_folders(
                acct.clone(),
                vec![
                    FolderInfo {
                        account_id: acct.clone(),
                        path: FolderPath::new("INBOX"),
                        display_name: "INBOX".to_owned(),
                        special_use: SpecialUse::Inbox,
                        unread_count: 0,
                        total_count: 0,
                    },
                    FolderInfo {
                        account_id: acct.clone(),
                        path: FolderPath::new("[Gmail]/Starred"),
                        display_name: "Starred".to_owned(),
                        special_use: SpecialUse::Flagged,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();
        let folders = store.list_folders(Some(acct.clone())).await.unwrap();
        assert!(!folders.iter().any(|f| f.path.as_str() == "[Gmail]"));

        // Same message present in both INBOX and [Gmail]/Starred
        for (folder, uid, starred) in [("INBOX", 10u32, false), ("[Gmail]/Starred", 20u32, true)] {
            store
                .upsert_message(UpsertMessageInput {
                    id: MessageId::new(format!("gmail:{folder}:{uid}")),
                    account_id: acct.clone(),
                    folder_path: FolderPath::new(folder),
                    uid: MessageUid(uid),
                    message_id_header: Some("<msg-1@example.com>".to_owned()),
                    thread_id: "t1".to_owned(),
                    in_reply_to: None,
                    references: vec![],
                    subject: "Star test".to_owned(),
                    from_name: Some("Bob".to_owned()),
                    from_addr: "bob@example.com".to_owned(),
                    to: vec![],
                    cc: vec![],
                    date_ts: 1700,
                    snippet: "hi".to_owned(),
                    text_body: "hi".to_owned(),
                    html_body: None,
                    attachments: vec![],
                    is_read: false,
                    is_starred: starred,
                    is_draft: false,
                    needs_reply: false,
                    snooze_until_ts: None,
                    follow_up_at_ts: None,
                    otp_code: None,
                    otp_service: None,
                    raw_size: 64,
                })
                .await
                .unwrap();
        }

        // Star INBOX copy -> both SmartFolder::Starred and [Gmail]/Starred return 1 deduplicated item
        store
            .set_message_flags(
                MessageId::new("gmail:INBOX:10"),
                MessageFlagsUpdate {
                    read: None,
                    starred: Some(true),
                    needs_reply: None,
                },
            )
            .await
            .unwrap();

        let smart_starred = store
            .list_messages(ListMessagesQuery {
                smart_folder: Some(SmartFolder::Starred),
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();
        assert_eq!(smart_starred.len(), 1);

        let folder_starred = store
            .list_messages(ListMessagesQuery {
                smart_folder: None,
                account_id: Some(acct.clone()),
                folder: Some(FolderPath::new("[Gmail]/Starred")),
                unread_only: false,
                sender: None,
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();
        assert_eq!(folder_starred.len(), 1);

        // Unstar INBOX copy -> removes from both SmartFolder::Starred and [Gmail]/Starred
        store
            .set_message_flags(
                MessageId::new("gmail:INBOX:10"),
                MessageFlagsUpdate {
                    read: None,
                    starred: Some(false),
                    needs_reply: None,
                },
            )
            .await
            .unwrap();
        let after_unstar = store
            .list_messages(ListMessagesQuery {
                smart_folder: Some(SmartFolder::Starred),
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();
        assert_eq!(after_unstar.len(), 0);
    }

    #[tokio::test]
    async fn needs_reply_manual_flag_reply_auto_clear_and_backfill() {
        let store = Store::open_in_memory().unwrap();
        let acct = AccountId::new("gmail");
        let cfg = AccountConfig {
            id: acct.clone(),
            display_name: "Personal".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "me@gmail.com"),
            protocol: plume_core::AccountProtocol::ImapSmtp,
            color: plume_core::AccountColor::Blue,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            proxy: None,
            enabled: true,
            sync_on_start: true,
        };
        store.upsert_account(cfg).await.unwrap();
        store
            .upsert_folders(
                acct.clone(),
                vec![
                    FolderInfo {
                        account_id: acct.clone(),
                        path: FolderPath::new("INBOX"),
                        display_name: "Inbox".to_owned(),
                        special_use: SpecialUse::Inbox,
                        unread_count: 3,
                        total_count: 3,
                    },
                    FolderInfo {
                        account_id: acct.clone(),
                        path: FolderPath::new("Sent"),
                        display_name: "Sent".to_owned(),
                        special_use: SpecialUse::Sent,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        let now = 1_735_300_000i64;
        let make_msg = |uid: u32, mid_hdr: &str, thread: &str, from_name: &str, from_addr: &str, subj: &str, body: &str| UpsertMessageInput {
            id: MessageId::new(format!("gmail:INBOX:{uid}")),
            account_id: acct.clone(),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(uid),
            message_id_header: Some(mid_hdr.to_owned()),
            thread_id: thread.to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: subj.to_owned(),
            from_name: Some(from_name.to_owned()),
            from_addr: from_addr.to_owned(),
            to: vec![EmailAddress::new(None, "me@gmail.com")],
            cc: vec![],
            date_ts: now,
            snippet: body.to_owned(),
            text_body: body.to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: true,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            raw_size: 100,
        };

        // Historical false positive: Amazon promo
        store
            .upsert_message(make_msg(
                1,
                "<ad-1@amazon.com>",
                "<ad-1@amazon.com>",
                "Amazon.com",
                "store-news@amazon.com",
                "Your go-to brands are on Amazon",
                "Find everything you're looking for on Amazon!",
            ))
            .await
            .unwrap();
        // Historical false positive: GitHub CI failure
        store
            .upsert_message(make_msg(
                2,
                "<ci-2@github.com>",
                "<ci-2@github.com>",
                "Liz Nelly",
                "notifications@github.com",
                "[Jiabinone/AppCycle] Run failed: CI - main",
                "CI workflow run failed. View workflow run.",
            ))
            .await
            .unwrap();
        // Genuine unanswered human question
        store
            .upsert_message(make_msg(
                3,
                "<human-3@studio.io>",
                "<human-3@studio.io>",
                "Alex Chen",
                "alex@studio.io",
                "周末徒步确认",
                "周六上午 9 点出发来得及吗？",
            ))
            .await
            .unwrap();

        // 1. Historical backfill clears Amazon & GitHub CI, keeps Alex
        let cleared = store.reclassify_historical_needs_reply().await.unwrap();
        assert_eq!(cleared, 2);
        assert!(!store.get_message_summary(MessageId::new("gmail:INBOX:1")).await.unwrap().needs_reply);
        assert!(!store.get_message_summary(MessageId::new("gmail:INBOX:2")).await.unwrap().needs_reply);
        assert!(store.get_message_summary(MessageId::new("gmail:INBOX:3")).await.unwrap().needs_reply);

        // 2. Sending a reply clears Alex's needs_reply automatically
        let cleared_ids = store
            .clear_needs_reply_for_reply(
                acct.clone(),
                Some("<human-3@studio.io>".to_owned()),
                vec![],
            )
            .await
            .unwrap();
        assert_eq!(cleared_ids, vec![MessageId::new("gmail:INBOX:3")]);
        assert!(!store.get_message_summary(MessageId::new("gmail:INBOX:3")).await.unwrap().needs_reply);

        // 3. Manual toggle via set_message_flags works cleanly
        let toggled_on = store
            .set_message_flags(
                MessageId::new("gmail:INBOX:3"),
                MessageFlagsUpdate {
                    read: None,
                    starred: None,
                    needs_reply: Some(true),
                },
            )
            .await
            .unwrap();
        assert!(toggled_on.needs_reply);

        let toggled_off = store
            .set_message_flags(
                MessageId::new("gmail:INBOX:3"),
                MessageFlagsUpdate {
                    read: None,
                    starred: None,
                    needs_reply: Some(false),
                },
            )
            .await
            .unwrap();
        assert!(!toggled_off.needs_reply);
    }
}
