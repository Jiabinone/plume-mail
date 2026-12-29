use crate::{ListMessagesQuery, StoreError, StoreResult, UpsertMessageInput};
use plume_core::{
    AccountConfig, AccountId, AccountInfo, AccountSyncState, AliasId, AppSettings, AttachmentMeta,
    EmailAddress, FolderInfo, FolderPath, MailCategory, MessageDetail, MessageFlagsUpdate,
    MessageId, MessageSummary, MessageUid, OtpRecord, OutboxId, OutboxItem, OutboxStatus,
    SendRequest, SenderPreference, SmartFolder, SmartFolderCounts, SpecialUse,
    SubscriptionSenderSummary, TempAlias, TempMessage, TriageInput, classify_message,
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
            signature: cfg.signature,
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

    // Resolve category with precedence: manual/ai (preserved on conflict) > sender_pref > rule
    let sender_norm = normalize_sender_addr(&input.from_addr);
    let sender_pref_cat: Option<String> = if sender_norm.is_empty() {
        None
    } else {
        tx.query_row(
            "SELECT default_category FROM sender_preferences WHERE sender_addr = ?1",
            params![sender_norm],
            |r| r.get::<_, Option<String>>(0),
        )
        .optional()?
        .flatten()
        .filter(|s| MailCategory::parse_loose(s).is_some())
    };

    let (resolved_category, resolved_source) = if let Some(pref_cat) = sender_pref_cat {
        let cat = MailCategory::parse_loose(&pref_cat).unwrap_or(MailCategory::Primary);
        (cat.as_str(), "sender_pref")
    } else {
        let own_addr: Option<String> = tx
            .query_row(
                "SELECT config_json FROM accounts WHERE id = ?1",
                params![input.account_id.as_str()],
                |r| r.get::<_, String>(0),
            )
            .optional()?
            .and_then(|json| serde_json::from_str::<AccountConfig>(&json).ok())
            .map(|cfg| cfg.email.address);

        let body_for_triage = if !input.text_body.trim().is_empty() {
            input.text_body.as_str()
        } else {
            input.snippet.as_str()
        };
        let has_list_unsubscribe =
            input.list_unsubscribe_url.is_some() || input.list_unsubscribe_mailto.is_some();
        let triage = classify_message(&TriageInput {
            has_otp: input.otp_code.is_some(),
            is_automated_header: input.is_automated || has_list_unsubscribe,
            has_list_unsubscribe,
            from_addr: &input.from_addr,
            from_name: input.from_name.as_deref(),
            own_account_addr: own_addr.as_deref(),
            subject: &input.subject,
            text_body: body_for_triage,
            html_body: input.html_body.as_deref(),
            in_reply_to: input.in_reply_to.as_deref(),
            to_count: input.to.len(),
        });
        (triage.category.as_str(), "rule")
    };

    tx.execute(
        "INSERT INTO messages (
            id, account_id, folder_path, uid, message_id_header, thread_id, in_reply_to,
            references_json, subject, from_name, from_addr, to_json, cc_json, date_ts,
            snippet, is_read, is_starred, is_draft, has_attachments, needs_reply,
            snooze_until_ts, follow_up_at_ts, otp_code, otp_service, mail_category,
            category_source, is_automated, list_unsubscribe_url, list_unsubscribe_mailto,
            list_unsubscribe_post, raw_size
         ) VALUES (
            ?1, ?2, ?3, ?4, ?5, ?6, ?7,
            ?8, ?9, ?10, ?11, ?12, ?13, ?14,
            ?15, ?16, ?17, ?18, ?19, ?20,
            ?21, ?22, ?23, ?24, ?25,
            ?26, ?27, ?28, ?29,
            ?30, ?31
         )
         ON CONFLICT(account_id, folder_path, uid) DO UPDATE SET
            subject = excluded.subject,
            snippet = excluded.snippet,
            is_read = excluded.is_read,
            is_starred = excluded.is_starred,
            is_draft = excluded.is_draft,
            has_attachments = excluded.has_attachments,
            otp_code = COALESCE(excluded.otp_code, messages.otp_code),
            otp_service = COALESCE(excluded.otp_service, messages.otp_service),
            is_automated = MAX(messages.is_automated, excluded.is_automated),
            list_unsubscribe_url = COALESCE(excluded.list_unsubscribe_url, messages.list_unsubscribe_url),
            list_unsubscribe_mailto = COALESCE(excluded.list_unsubscribe_mailto, messages.list_unsubscribe_mailto),
            list_unsubscribe_post = MAX(messages.list_unsubscribe_post, excluded.list_unsubscribe_post),
            mail_category = CASE
                WHEN messages.category_source IN ('manual', 'ai') THEN messages.mail_category
                ELSE excluded.mail_category
            END,
            category_source = CASE
                WHEN messages.category_source IN ('manual', 'ai') THEN messages.category_source
                ELSE excluded.category_source
            END",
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
            resolved_category,
            resolved_source,
            i32::from(input.is_automated),
            input.list_unsubscribe_url.as_deref(),
            input.list_unsubscribe_mailto.as_deref(),
            i32::from(input.list_unsubscribe_post),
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
            SmartFolder::Subscriptions => {
                clauses.push("is_draft = 0".to_owned());
                clauses.push(
                    "(list_unsubscribe_url IS NOT NULL \
                      OR list_unsubscribe_mailto IS NOT NULL \
                      OR mail_category IN ('newsletters', 'promotions'))"
                        .to_owned(),
                );
                clauses.push(
                    "lower(folder_path) NOT LIKE '%trash%' \
                     AND lower(folder_path) NOT LIKE '%deleted%' \
                     AND lower(folder_path) NOT LIKE '%bin%' \
                     AND NOT EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'trash')"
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
    if let Some(raw_filter) = &query.category_filter {
        let filter = raw_filter.trim().to_ascii_lowercase();
        match filter.as_str() {
            "" | "all" => {}
            "focused" => {
                clauses.push("mail_category IN ('primary', 'updates')".to_owned());
            }
            "noise" => {
                clauses.push("mail_category IN ('promotions', 'newsletters')".to_owned());
            }
            exact => {
                bind_vals.push(rusqlite::types::Value::Text(exact.to_owned()));
                clauses.push(format!("mail_category = ?{}", bind_vals.len()));
            }
        }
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
                    has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service,
                    mail_category, category_source, list_unsubscribe_url, list_unsubscribe_mailto, list_unsubscribe_post
             FROM (
                 SELECT id, account_id, folder_path, uid, message_id_header, thread_id, subject,
                        from_name, from_addr, to_json, date_ts, snippet, is_read, is_starred, is_draft,
                        has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service,
                        mail_category, category_source, list_unsubscribe_url, list_unsubscribe_mailto, list_unsubscribe_post,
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
                    has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service,
                    mail_category, category_source, list_unsubscribe_url, list_unsubscribe_mailto, list_unsubscribe_post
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
                    mail_category, category_source, list_unsubscribe_url, list_unsubscribe_mailto, list_unsubscribe_post,
                    cc_json, in_reply_to, references_json
             FROM messages WHERE id = ?1",
            params![message_id.as_str()],
            |r| {
                let summary = map_message_summary(r)?;
                let cc_json: String = r.get(26)?;
                let in_reply_to: Option<String> = r.get(27)?;
                let refs_json: String = r.get(28)?;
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
                has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service,
                mail_category, category_source, list_unsubscribe_url, list_unsubscribe_mailto, list_unsubscribe_post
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
                    m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service,
                    m.mail_category, m.category_source, m.list_unsubscribe_url, m.list_unsubscribe_mailto, m.list_unsubscribe_post
             FROM messages m
             WHERE m.account_id = ?2 AND (m.subject LIKE ?1 OR m.from_name LIKE ?1 OR m.from_addr LIKE ?1 OR m.snippet LIKE ?1)
             ORDER BY m.date_ts DESC LIMIT ?3"
        } else {
            "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
                    m.from_name, m.from_addr, m.to_json, m.date_ts, m.snippet, m.is_read, m.is_starred, m.is_draft,
                    m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service,
                    m.mail_category, m.category_source, m.list_unsubscribe_url, m.list_unsubscribe_mailto, m.list_unsubscribe_post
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
                m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service,
                m.mail_category, m.category_source, m.list_unsubscribe_url, m.list_unsubscribe_mailto, m.list_unsubscribe_post
         FROM messages_fts f
         JOIN messages m ON m.id = f.message_id
         WHERE messages_fts MATCH ?1 AND m.account_id = ?2
         ORDER BY m.date_ts DESC LIMIT ?3"
    } else {
        "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
                m.from_name, m.from_addr, m.to_json, m.date_ts, m.snippet, m.is_read, m.is_starred, m.is_draft,
                m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service,
                m.mail_category, m.category_source, m.list_unsubscribe_url, m.list_unsubscribe_mailto, m.list_unsubscribe_post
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
                    "SELECT sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, unsubscribed_at_ts, updated_at_ts
                     FROM sender_preferences
                     WHERE sender_addr = ?1",
                    params![&normalized_sender],
                    map_sender_preference,
                )
                .optional()?;

            let (auto_translate, display_mode, engine, force_light_paper, unsubscribed_at_ts) =
                match existing_pref {
                    Some(p) => (
                        p.auto_translate.map(i64::from),
                        p.display_mode,
                        p.engine,
                        p.force_light_paper.map(i64::from),
                        p.unsubscribed_at_ts,
                    ),
                    None => (None, None, None, None, None),
                };

            tx.execute(
                "INSERT OR REPLACE INTO sender_preferences
                 (sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, unsubscribed_at_ts, updated_at_ts)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)",
                params![
                    &normalized_sender,
                    auto_translate,
                    &display_mode,
                    &engine,
                    force_light_paper,
                    cat_str,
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
        let acct_rows = acct_stmt.query_map([], |r| {
            Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?))
        })?;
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
        let pref_rows = pref_stmt.query_map([], |r| {
            Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?))
        })?;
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
             WHERE category_source IS NULL OR category_source NOT IN ('manual', 'ai')",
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

pub fn list_pending_outbox_upload_ids(
    conn: &mut Connection,
) -> StoreResult<std::collections::HashSet<String>> {
    let mut stmt = conn.prepare(
        "SELECT payload_json
         FROM outbox
         WHERE status IN ('undo_window', 'scheduled', 'queued', 'sending')",
    )?;
    let rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
    let mut ids = std::collections::HashSet::new();
    for row in rows {
        let payload_json = row?;
        if let Ok(req) = serde_json::from_str::<SendRequest>(&payload_json) {
            for att in req.attachments {
                if !att.upload_id.is_empty() {
                    ids.insert(att.upload_id);
                }
            }
        }
    }
    Ok(ids)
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
    let default_category_str: Option<String> = r.get(5)?;
    let default_category = default_category_str
        .as_deref()
        .and_then(MailCategory::parse_loose);
    Ok(SenderPreference {
        sender_addr: r.get(0)?,
        auto_translate: auto_translate.map(|v| v != 0),
        display_mode: r.get(2)?,
        engine: r.get(3)?,
        force_light_paper: force_light_paper.map(|v| v != 0),
        default_category,
        unsubscribed_at_ts: r.get(6)?,
        updated_at_ts: r.get(7)?,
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
            "SELECT sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, unsubscribed_at_ts, updated_at_ts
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
        "SELECT sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, unsubscribed_at_ts, updated_at_ts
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
        default_category: pref.default_category,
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
         (sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, unsubscribed_at_ts, updated_at_ts)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)",
        params![
            &normalized_pref.sender_addr,
            normalized_pref.auto_translate.map(i64::from),
            &normalized_pref.display_mode,
            &normalized_pref.engine,
            normalized_pref.force_light_paper.map(i64::from),
            normalized_pref.default_category.map(MailCategory::as_str),
            normalized_pref.unsubscribed_at_ts,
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
    let subscriptions = q(
        "SELECT COUNT(DISTINCT lower(trim(m.from_addr)))
         FROM messages m
         LEFT JOIN sender_preferences sp ON sp.sender_addr = lower(trim(m.from_addr))
         WHERE m.is_draft = 0
           AND trim(m.from_addr) != ''
           AND (
               m.list_unsubscribe_url IS NOT NULL
               OR m.list_unsubscribe_mailto IS NOT NULL
               OR m.mail_category IN ('newsletters', 'promotions')
           )
           AND lower(m.folder_path) NOT LIKE '%trash%'
           AND lower(m.folder_path) NOT LIKE '%deleted%'
           AND lower(m.folder_path) NOT LIKE '%bin%'
           AND NOT EXISTS (
               SELECT 1 FROM folders f
               WHERE f.account_id = m.account_id
                 AND f.path = m.folder_path
                 AND f.special_use = 'trash'
           )
           AND sp.unsubscribed_at_ts IS NULL",
    )?;
    let inbox_promotions = q(
        "SELECT COUNT(*) FROM messages
         WHERE lower(folder_path) = 'inbox'
           AND snooze_until_ts IS NULL
           AND is_draft = 0
           AND mail_category = 'promotions'",
    )?;
    let inbox_newsletters = q(
        "SELECT COUNT(*) FROM messages
         WHERE lower(folder_path) = 'inbox'
           AND snooze_until_ts IS NULL
           AND is_draft = 0
           AND mail_category = 'newsletters'",
    )?;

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
            subscriptions,
            inbox_promotions,
            inbox_newsletters,
        },
    ))
}

pub fn list_subscriptions(
    conn: &mut Connection,
    now_ts: i64,
) -> StoreResult<Vec<SubscriptionSenderSummary>> {
    struct SubRow {
        id: String,
        account_id: String,
        from_name: Option<String>,
        from_addr: String,
        subject: String,
        date_ts: i64,
        is_read: bool,
        category: MailCategory,
        unsubscribe_url: Option<String>,
        unsubscribe_mailto: Option<String>,
        unsubscribe_one_click: bool,
        unsubscribed_at_ts: Option<i64>,
    }

    let rows: Vec<SubRow> = {
        let mut stmt = conn.prepare(
            "SELECT m.id, m.account_id, m.from_name, m.from_addr, m.subject, m.date_ts,
                    m.is_read, m.mail_category, m.list_unsubscribe_url, m.list_unsubscribe_mailto,
                    m.list_unsubscribe_post, sp.unsubscribed_at_ts
             FROM messages m
             LEFT JOIN sender_preferences sp ON sp.sender_addr = lower(trim(m.from_addr))
             WHERE m.is_draft = 0
               AND trim(m.from_addr) != ''
               AND (
                   m.list_unsubscribe_url IS NOT NULL
                   OR m.list_unsubscribe_mailto IS NOT NULL
                   OR m.mail_category IN ('newsletters', 'promotions')
               )
               AND lower(m.folder_path) NOT LIKE '%trash%'
               AND lower(m.folder_path) NOT LIKE '%deleted%'
               AND lower(m.folder_path) NOT LIKE '%bin%'
               AND NOT EXISTS (
                   SELECT 1 FROM folders f
                   WHERE f.account_id = m.account_id
                     AND f.path = m.folder_path
                     AND f.special_use = 'trash'
               )
             ORDER BY m.date_ts DESC, m.id DESC",
        )?;
        stmt.query_map([], |r| {
            let cat_str: Option<String> = r.get(7)?;
            let category = cat_str
                .as_deref()
                .and_then(MailCategory::parse_loose)
                .unwrap_or(MailCategory::Newsletters);
            Ok(SubRow {
                id: r.get(0)?,
                account_id: r.get(1)?,
                from_name: r.get(2)?,
                from_addr: r.get(3)?,
                subject: r.get(4)?,
                date_ts: r.get(5)?,
                is_read: r.get::<_, i32>(6)? != 0,
                category,
                unsubscribe_url: r.get(8)?,
                unsubscribe_mailto: r.get(9)?,
                unsubscribe_one_click: r.get::<_, i32>(10).unwrap_or(0) != 0,
                unsubscribed_at_ts: r.get(11)?,
            })
        })?
        .collect::<rusqlite::Result<Vec<_>>>()?
    };

    let cutoff_30d = now_ts.saturating_sub(30 * 86_400);
    let mut grouped: std::collections::HashMap<String, Vec<SubRow>> =
        std::collections::HashMap::new();
    for row in rows {
        let key = normalize_sender_addr(&row.from_addr);
        if key.is_empty() {
            continue;
        }
        grouped.entry(key).or_default().push(row);
    }

    let mut summaries = Vec::with_capacity(grouped.len());
    for (sender_addr, items) in grouped {
        // Items are already ordered by date_ts DESC, id DESC
        let latest = &items[0];
        let total_count = items.len() as u64;
        let recent_30d_count = items
            .iter()
            .filter(|m| m.date_ts >= cutoff_30d)
            .count() as u64;
        let unread_count = items.iter().filter(|m| !m.is_read).count() as u64;
        let read_count = total_count.saturating_sub(unread_count);
        let read_rate_pct = (read_count * 100)
            .checked_div(total_count)
            .unwrap_or(0)
            .min(100) as u8;
        let is_inactive =
            (recent_30d_count >= 2 && read_rate_pct <= 20) || (total_count >= 3 && read_rate_pct == 0);

        let sender_name = items
            .iter()
            .find_map(|m| {
                m.from_name
                    .as_deref()
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(ToOwned::to_owned)
            });

        let unsub_source = items
            .iter()
            .find(|m| m.unsubscribe_url.is_some() || m.unsubscribe_mailto.is_some());
        let (unsubscribe_url, unsubscribe_mailto, unsubscribe_one_click) = match unsub_source {
            Some(m) => (
                m.unsubscribe_url.clone(),
                m.unsubscribe_mailto.clone(),
                m.unsubscribe_one_click && m.unsubscribe_url.is_some(),
            ),
            None => (None, None, false),
        };

        summaries.push(SubscriptionSenderSummary {
            sender_addr,
            sender_name,
            account_id: AccountId::new(latest.account_id.clone()),
            category: latest.category,
            total_count,
            recent_30d_count,
            unread_count,
            read_rate_pct,
            is_inactive,
            latest_message_id: MessageId::new(latest.id.clone()),
            latest_subject: latest.subject.clone(),
            latest_date_ts: latest.date_ts,
            unsubscribe_url,
            unsubscribe_mailto,
            unsubscribe_one_click,
            unsubscribed_at_ts: latest.unsubscribed_at_ts,
        });
    }

    summaries.sort_by(|a, b| {
        a.unsubscribed_at_ts
            .is_some()
            .cmp(&b.unsubscribed_at_ts.is_some())
            .then_with(|| b.is_inactive.cmp(&a.is_inactive))
            .then_with(|| b.recent_30d_count.cmp(&a.recent_30d_count))
            .then_with(|| b.latest_date_ts.cmp(&a.latest_date_ts))
            .then_with(|| a.sender_addr.cmp(&b.sender_addr))
    });

    Ok(summaries)
}

pub fn mark_sender_unsubscribed(
    conn: &mut Connection,
    sender_addr: &str,
    now_ts: i64,
    also_route_promotions: bool,
) -> StoreResult<SenderPreference> {
    let normalized = normalize_sender_addr(sender_addr);
    if normalized.is_empty() {
        return Err(StoreError::InvalidState(
            "sender_addr must not be empty".to_owned(),
        ));
    }

    let tx = conn.transaction()?;
    let existing: Option<SenderPreference> = tx
        .query_row(
            "SELECT sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, unsubscribed_at_ts, updated_at_ts
             FROM sender_preferences
             WHERE sender_addr = ?1",
            params![&normalized],
            map_sender_preference,
        )
        .optional()?;

    let updated = match existing {
        Some(mut p) => {
            p.unsubscribed_at_ts = Some(now_ts);
            if also_route_promotions {
                p.default_category = Some(MailCategory::Promotions);
            }
            p.updated_at_ts = now_ts;
            p
        }
        None => SenderPreference {
            sender_addr: normalized.clone(),
            auto_translate: None,
            display_mode: None,
            engine: None,
            force_light_paper: None,
            default_category: also_route_promotions.then_some(MailCategory::Promotions),
            unsubscribed_at_ts: Some(now_ts),
            updated_at_ts: now_ts,
        },
    };

    tx.execute(
        "INSERT OR REPLACE INTO sender_preferences
         (sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, unsubscribed_at_ts, updated_at_ts)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)",
        params![
            &updated.sender_addr,
            updated.auto_translate.map(i64::from),
            &updated.display_mode,
            &updated.engine,
            updated.force_light_paper.map(i64::from),
            updated.default_category.map(MailCategory::as_str),
            updated.unsubscribed_at_ts,
            updated.updated_at_ts,
        ],
    )?;

    if also_route_promotions {
        tx.execute(
            "UPDATE messages
             SET mail_category = 'promotions', category_source = 'sender_pref'
             WHERE lower(trim(from_addr)) = ?1
               AND (category_source IS NULL OR category_source != 'manual')",
            params![&normalized],
        )?;
    }

    tx.commit()?;
    Ok(updated)
}

pub fn archive_sender_messages(
    conn: &mut Connection,
    sender_addr: &str,
) -> StoreResult<Vec<(MessageId, AccountId)>> {
    let normalized = normalize_sender_addr(sender_addr);
    if normalized.is_empty() {
        return Ok(Vec::new());
    }

    let tx = conn.transaction()?;
    let candidates: Vec<(String, String, u32, Option<String>)> = {
        let mut stmt = tx.prepare(
            "SELECT m.id, m.account_id, m.uid, m.message_id_header
             FROM messages m
             WHERE lower(trim(m.from_addr)) = ?1
               AND m.is_draft = 0
               AND lower(m.folder_path) NOT LIKE '%trash%'
               AND lower(m.folder_path) NOT LIKE '%deleted%'
               AND lower(m.folder_path) NOT LIKE '%bin%'
               AND lower(m.folder_path) NOT LIKE '%archive%'
               AND lower(m.folder_path) NOT LIKE '%all mail%'
               AND lower(m.folder_path) NOT LIKE '%draft%'
               AND lower(m.folder_path) NOT LIKE '%sent%'
               AND m.folder_path NOT LIKE '%已删除%'
               AND m.folder_path NOT LIKE '%废纸篓%'
               AND m.folder_path NOT LIKE '%草稿%'
               AND m.folder_path NOT LIKE '%归档%'
               AND NOT EXISTS (
                   SELECT 1 FROM folders f
                   WHERE f.account_id = m.account_id
                     AND f.path = m.folder_path
                     AND f.special_use IN ('trash', 'archive', 'all', 'drafts', 'sent')
               )",
        )?;
        stmt.query_map(params![&normalized], |r| {
            Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?))
        })?
        .collect::<rusqlite::Result<Vec<_>>>()?
    };

    let mut archive_folders: std::collections::HashMap<String, String> =
        std::collections::HashMap::new();
    let mut moved: Vec<(MessageId, AccountId)> = Vec::new();

    for (msg_id, account_id, uid, msg_id_header) in candidates {
        let archive_path = if let Some(cached) = archive_folders.get(&account_id) {
            cached.clone()
        } else {
            let resolved: Option<String> = tx
                .query_row(
                    "SELECT path FROM folders
                     WHERE account_id = ?1 AND special_use IN ('archive', 'all')
                     ORDER BY CASE WHEN special_use = 'archive' THEN 0 ELSE 1 END
                     LIMIT 1",
                    params![&account_id],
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
                        params![&account_id],
                        |r| r.get(0),
                    )
                    .optional()?,
            };
            let path = resolved.unwrap_or_else(|| "Archive".to_owned());
            archive_folders.insert(account_id.clone(), path.clone());
            path
        };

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
            tx.execute("DELETE FROM messages_fts WHERE message_id = ?1", params![&msg_id])?;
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
                     SET folder_path = ?2, uid = ?3, snooze_until_ts = NULL, needs_reply = 0
                     WHERE id = ?1",
                    params![&msg_id, &archive_path, new_uid],
                )?;
            } else {
                tx.execute(
                    "UPDATE messages
                     SET folder_path = ?2, snooze_until_ts = NULL, needs_reply = 0
                     WHERE id = ?1",
                    params![&msg_id, &archive_path],
                )?;
            }
        }
        moved.push((MessageId::new(msg_id), AccountId::new(account_id)));
    }

    tx.commit()?;
    Ok(moved)
}

pub fn get_message_summary(
    conn: &mut Connection,
    message_id: &MessageId,
) -> StoreResult<MessageSummary> {
    conn.query_row(
        "SELECT id, account_id, folder_path, uid, message_id_header, thread_id, subject,
                from_name, from_addr, to_json, date_ts, snippet, is_read, is_starred, is_draft,
                has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service,
                mail_category, category_source, list_unsubscribe_url, list_unsubscribe_mailto, list_unsubscribe_post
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
    let category_str: Option<String> = r.get(21)?;
    let category = category_str
        .as_deref()
        .and_then(MailCategory::parse_loose)
        .unwrap_or(MailCategory::Primary);
    let category_source: String = r
        .get::<_, Option<String>>(22)?
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| "rule".to_owned());
    let unsubscribe_url: Option<String> = r.get(23)?;
    let unsubscribe_mailto: Option<String> = r.get(24)?;
    let unsubscribe_one_click =
        unsubscribe_url.is_some() && r.get::<_, i32>(25).unwrap_or(0) != 0;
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
        category,
        category_source,
        unsubscribe_url,
        unsubscribe_mailto,
        unsubscribe_one_click,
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
            signature: None,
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
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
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
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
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
                signature: None,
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
                    is_automated: false,
                    list_unsubscribe_url: None,
                    list_unsubscribe_mailto: None,
                    list_unsubscribe_post: false,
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
                category_filter: None,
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
                category_filter: None,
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
                category_filter: None,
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
            signature: None,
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
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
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

    #[tokio::test]
    async fn legacy_schema_migration_adds_triage_columns_idempotently_and_backfills() {
        let dir = std::env::temp_dir().join(format!("plume-mig-{}", uuid::Uuid::new_v4().simple()));
        std::fs::create_dir_all(&dir).unwrap();
        let db_path = dir.join("legacy.db");

        // Create a legacy DB without mail_category, category_source, or default_category
        {
            let conn = Connection::open(&db_path).unwrap();
            conn.execute_batch(
                r#"
                CREATE TABLE schema_version (version INTEGER PRIMARY KEY);
                INSERT INTO schema_version(version) VALUES (1);
                CREATE TABLE accounts (
                    id TEXT PRIMARY KEY,
                    config_json TEXT NOT NULL,
                    state TEXT NOT NULL DEFAULT 'idle',
                    last_sync_ts INTEGER,
                    last_error TEXT,
                    created_at_ts INTEGER NOT NULL,
                    updated_at_ts INTEGER NOT NULL
                );
                CREATE TABLE messages (
                    id TEXT PRIMARY KEY,
                    account_id TEXT NOT NULL,
                    folder_path TEXT NOT NULL,
                    uid INTEGER NOT NULL,
                    message_id_header TEXT,
                    thread_id TEXT NOT NULL,
                    in_reply_to TEXT,
                    references_json TEXT NOT NULL DEFAULT '[]',
                    subject TEXT NOT NULL,
                    from_name TEXT,
                    from_addr TEXT NOT NULL,
                    to_json TEXT NOT NULL DEFAULT '[]',
                    cc_json TEXT NOT NULL DEFAULT '[]',
                    date_ts INTEGER NOT NULL,
                    snippet TEXT NOT NULL DEFAULT '',
                    is_read INTEGER NOT NULL DEFAULT 0,
                    is_starred INTEGER NOT NULL DEFAULT 0,
                    is_draft INTEGER NOT NULL DEFAULT 0,
                    has_attachments INTEGER NOT NULL DEFAULT 0,
                    needs_reply INTEGER NOT NULL DEFAULT 0,
                    snooze_until_ts INTEGER,
                    follow_up_at_ts INTEGER,
                    otp_code TEXT,
                    otp_service TEXT,
                    raw_size INTEGER NOT NULL DEFAULT 0,
                    UNIQUE(account_id, folder_path, uid)
                );
                CREATE TABLE sender_preferences (
                    sender_addr TEXT PRIMARY KEY,
                    auto_translate INTEGER,
                    display_mode TEXT,
                    engine TEXT,
                    force_light_paper INTEGER,
                    updated_at_ts INTEGER NOT NULL
                );
                "#,
            )
            .unwrap();
            let acct_json = serde_json::to_string(&sample_account()).unwrap();
            conn.execute(
                "INSERT INTO accounts (id, config_json, created_at_ts, updated_at_ts) VALUES ('work', ?1, 100, 100)",
                params![acct_json],
            )
            .unwrap();
            conn.execute(
                "INSERT INTO messages (id, account_id, folder_path, uid, thread_id, subject, from_name, from_addr, date_ts, snippet)
                 VALUES ('work:INBOX:1', 'work', 'INBOX', 1, 't1', 'Flash Sale: 50% OFF today', 'Brand Deals', 'promo@shop.example.com', 1000, 'Limited-time coupon! Unsubscribe anytime.')",
                [],
            )
            .unwrap();
            conn.execute(
                "INSERT INTO messages (id, account_id, folder_path, uid, thread_id, subject, from_name, from_addr, date_ts, snippet)
                 VALUES ('work:INBOX:2', 'work', 'INBOX', 2, 't2', 'Interface Craft #148 — Weekly', 'Interface Craft Weekly', 'digest@designweekly.io', 1001, 'This week in macOS design.')",
                [],
            )
            .unwrap();
            conn.execute(
                "INSERT INTO messages (id, account_id, folder_path, uid, thread_id, subject, from_name, from_addr, date_ts, snippet)
                 VALUES ('work:INBOX:3', 'work', 'INBOX', 3, 't3', 'Lunch tomorrow?', 'Bob', 'bob@example.com', 1002, 'Are you free at noon?')",
                [],
            )
            .unwrap();
        }

        // Opening Store runs idempotent ALTER TABLE migrations + automatic backfill
        let store = Store::open(&db_path).unwrap();
        let m1 = store
            .get_message_summary(MessageId::new("work:INBOX:1"))
            .await
            .unwrap();
        let m2 = store
            .get_message_summary(MessageId::new("work:INBOX:2"))
            .await
            .unwrap();
        let m3 = store
            .get_message_summary(MessageId::new("work:INBOX:3"))
            .await
            .unwrap();
        assert_eq!(m1.category, plume_core::MailCategory::Promotions);
        assert_eq!(m1.category_source, "rule");
        assert_eq!(m2.category, plume_core::MailCategory::Newsletters);
        assert_eq!(m3.category, plume_core::MailCategory::Primary);

        // Second open and explicit backfill are idempotent
        drop(store);
        let store2 = Store::open(&db_path).unwrap();
        let updated_again = store2.backfill_mail_categories().await.unwrap();
        assert_eq!(updated_again, 0);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn upsert_enforces_precedence_manual_over_sender_pref_over_rule() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let make_promo = |uid: u32| UpsertMessageInput {
            id: MessageId::new(format!("work:INBOX:{uid}")),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(uid),
            message_id_header: Some(format!("<promo-{uid}@shop.io>")),
            thread_id: format!("t-{uid}"),
            in_reply_to: None,
            references: vec![],
            subject: "Exclusive Offer: 40% OFF today".to_owned(),
            from_name: Some("Shop Deals".to_owned()),
            from_addr: "deals@shop.io".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1700000000 + i64::from(uid),
            snippet: "Use promo code SAVE40. Unsubscribe.".to_owned(),
            text_body: "Use promo code SAVE40. Unsubscribe.".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            raw_size: 100,
        };

        // 1. Default rule classifies as Promotions
        store.upsert_message(make_promo(1)).await.unwrap();
        let m1 = store
            .get_message_summary(MessageId::new("work:INBOX:1"))
            .await
            .unwrap();
        assert_eq!(m1.category, plume_core::MailCategory::Promotions);
        assert_eq!(m1.category_source, "rule");

        // 2. Sender preference overrides rule on subsequent upsert
        store
            .upsert_sender_preference(SenderPreference {
                sender_addr: "deals@shop.io".to_owned(),
                auto_translate: None,
                display_mode: None,
                engine: None,
                force_light_paper: None,
                default_category: Some(plume_core::MailCategory::Primary),
                unsubscribed_at_ts: None,
                updated_at_ts: 0,
            })
            .await
            .unwrap();
        store.upsert_message(make_promo(2)).await.unwrap();
        let m2 = store
            .get_message_summary(MessageId::new("work:INBOX:2"))
            .await
            .unwrap();
        assert_eq!(m2.category, plume_core::MailCategory::Primary);
        assert_eq!(m2.category_source, "sender_pref");

        // 3. Manual override beats both sender_pref and rule on re-upsert
        store
            .exec(|conn| {
                conn.execute(
                    "UPDATE messages SET mail_category = 'updates', category_source = 'manual' WHERE id = 'work:INBOX:2'",
                    [],
                )?;
                Ok(())
            })
            .await
            .unwrap();
        store.upsert_message(make_promo(2)).await.unwrap();
        let m2_after = store
            .get_message_summary(MessageId::new("work:INBOX:2"))
            .await
            .unwrap();
        assert_eq!(m2_after.category, plume_core::MailCategory::Updates);
        assert_eq!(m2_after.category_source, "manual");
    }

    #[tokio::test]
    async fn list_messages_category_filter_and_smart_folder_noise_counts() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let insert = |uid: u32,
                      from_addr: &str,
                      subject: &str,
                      body: &str,
                      snooze: Option<i64>,
                      is_draft: bool| UpsertMessageInput {
            id: MessageId::new(format!("work:INBOX:{uid}")),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(uid),
            message_id_header: Some(format!("<m-{uid}@ex.com>")),
            thread_id: format!("t-{uid}"),
            in_reply_to: None,
            references: vec![],
            subject: subject.to_owned(),
            from_name: None,
            from_addr: from_addr.to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1700000000 + i64::from(uid),
            snippet: body.to_owned(),
            text_body: body.to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft,
            needs_reply: false,
            snooze_until_ts: snooze,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            raw_size: 100,
        };

        // 1 primary, 1 updates, 1 promotions, 1 newsletters, 1 snoozed promo, 1 draft promo
        store
            .upsert_message(insert(1, "bob@example.com", "Dinner tonight?", "Free at 7?", None, false))
            .await
            .unwrap();
        store
            .upsert_message(insert(
                2,
                "notifications@github.com",
                "[repo] Run failed: CI - main",
                "CI workflow run failed",
                None,
                false,
            ))
            .await
            .unwrap();
        store
            .upsert_message(insert(
                3,
                "promo@shop.io",
                "Flash Sale: 50% OFF",
                "Shop now with coupon SAVE50. Unsubscribe.",
                None,
                false,
            ))
            .await
            .unwrap();
        store
            .upsert_message(insert(
                4,
                "digest@designweekly.io",
                "Interface Craft #148 — Weekly",
                "This week in design. Unsubscribe.",
                None,
                false,
            ))
            .await
            .unwrap();
        store
            .upsert_message(insert(
                5,
                "promo@shop.io",
                "Snoozed 40% OFF Deal",
                "Limited-time coupon.",
                Some(2_000_000_000),
                false,
            ))
            .await
            .unwrap();
        store
            .upsert_message(insert(
                6,
                "promo@shop.io",
                "Draft 30% OFF Deal",
                "Limited-time coupon.",
                None,
                true,
            ))
            .await
            .unwrap();

        let focused = store
            .list_messages(ListMessagesQuery {
                smart_folder: Some(SmartFolder::UnifiedInbox),
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: Some("focused".to_owned()),
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();
        let focused_ids: Vec<&str> = focused.iter().map(|m| m.id.as_str()).collect();
        assert_eq!(focused_ids, vec!["work:INBOX:2", "work:INBOX:1"]);

        let noise = store
            .list_messages(ListMessagesQuery {
                smart_folder: Some(SmartFolder::UnifiedInbox),
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: Some("noise".to_owned()),
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();
        // Note: draft in INBOX has snooze_until_ts IS NULL, so check non-draft or exact match
        assert!(noise.iter().any(|m| m.id.as_str() == "work:INBOX:3"));
        assert!(noise.iter().any(|m| m.id.as_str() == "work:INBOX:4"));
        assert!(!noise.iter().any(|m| m.id.as_str() == "work:INBOX:1"));
        assert!(!noise.iter().any(|m| m.id.as_str() == "work:INBOX:2"));

        let only_newsletters = store
            .list_messages(ListMessagesQuery {
                smart_folder: Some(SmartFolder::UnifiedInbox),
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: Some("newsletters".to_owned()),
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();
        assert_eq!(only_newsletters.len(), 1);
        assert_eq!(only_newsletters[0].id.as_str(), "work:INBOX:4");

        let (_unread, counts) = store.smart_folder_counts().await.unwrap();
        // Only uid 3 counts for inbox_promotions (uid 5 is snoozed, uid 6 is draft)
        assert_eq!(counts.inbox_promotions, 1);
        assert_eq!(counts.inbox_newsletters, 1);
    }

    #[tokio::test]
    async fn set_message_category_single_and_apply_to_sender_preserves_manual_and_prefs() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let mk = |uid: u32, from_addr: &str, subject: &str, body: &str| UpsertMessageInput {
            id: MessageId::new(format!("work:INBOX:{uid}")),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(uid),
            message_id_header: Some(format!("<cat-{uid}@ex.com>")),
            thread_id: format!("t-cat-{uid}"),
            in_reply_to: None,
            references: vec![],
            subject: subject.to_owned(),
            from_name: Some("Promo Sender".to_owned()),
            from_addr: from_addr.to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1700000100 + i64::from(uid),
            snippet: body.to_owned(),
            text_body: body.to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            raw_size: 100,
        };

        // Three messages from same sender (with mixed casing) + one from another sender
        store
            .upsert_message(mk(1, "  Offers@Brand.IO ", "Offer 1", "Hello there"))
            .await
            .unwrap();
        store
            .upsert_message(mk(2, "offers@brand.io", "Offer 2", "Second hello"))
            .await
            .unwrap();
        store
            .upsert_message(mk(3, "OFFERS@BRAND.IO", "Offer 3 (manual)", "Keep manual"))
            .await
            .unwrap();
        store
            .upsert_message(mk(4, "other@example.com", "Other sender", "Unrelated"))
            .await
            .unwrap();

        // Pre-seed sender preference with auto_translate & force_light_paper to verify preservation
        store
            .upsert_sender_preference(SenderPreference {
                sender_addr: "offers@brand.io".to_owned(),
                auto_translate: Some(true),
                display_mode: Some("bilingual".to_owned()),
                engine: Some("ai".to_owned()),
                force_light_paper: Some(true),
                default_category: None,
                unsubscribed_at_ts: None,
                updated_at_ts: 1000,
            })
            .await
            .unwrap();

        // 1. Single-message manual override on msg 3 (apply_to_sender = false)
        let m3 = store
            .set_message_category(
                MessageId::new("work:INBOX:3"),
                MailCategory::Updates,
                "manual".to_owned(),
                false,
                1_750_000_001,
            )
            .await
            .unwrap();
        assert_eq!(m3.category, MailCategory::Updates);
        assert_eq!(m3.category_source, "manual");
        let pref_before = store
            .get_sender_preference("offers@brand.io".to_owned())
            .await
            .unwrap()
            .unwrap();
        assert_eq!(pref_before.default_category, None);

        // 2. Set msg 1 to Promotions with apply_to_sender = true
        let m1 = store
            .set_message_category(
                MessageId::new("work:INBOX:1"),
                MailCategory::Promotions,
                "manual".to_owned(),
                true,
                1_750_000_002,
            )
            .await
            .unwrap();
        assert_eq!(m1.category, MailCategory::Promotions);
        assert_eq!(m1.category_source, "manual");

        // Sender preference updated with default_category while preserving other fields
        let pref_after = store
            .get_sender_preference("offers@brand.io".to_owned())
            .await
            .unwrap()
            .unwrap();
        assert_eq!(pref_after.default_category, Some(MailCategory::Promotions));
        assert_eq!(pref_after.auto_translate, Some(true));
        assert_eq!(pref_after.display_mode.as_deref(), Some("bilingual"));
        assert_eq!(pref_after.engine.as_deref(), Some("ai"));
        assert_eq!(pref_after.force_light_paper, Some(true));
        assert_eq!(pref_after.updated_at_ts, 1_750_000_002);

        // Msg 2 (same sender, non-manual) retroactively updated to Promotions with source = sender_pref
        let m2 = store
            .get_message_summary(MessageId::new("work:INBOX:2"))
            .await
            .unwrap();
        assert_eq!(m2.category, MailCategory::Promotions);
        assert_eq!(m2.category_source, "sender_pref");

        // Msg 3 (same sender, manual) MUST retain its manual override
        let m3_after = store
            .get_message_summary(MessageId::new("work:INBOX:3"))
            .await
            .unwrap();
        assert_eq!(m3_after.category, MailCategory::Updates);
        assert_eq!(m3_after.category_source, "manual");

        // Msg 4 (different sender) untouched
        let m4 = store
            .get_message_summary(MessageId::new("work:INBOX:4"))
            .await
            .unwrap();
        assert_eq!(m4.category, MailCategory::Primary);
        assert_eq!(m4.category_source, "rule");

        // 3. Missing message returns NotFound
        let err = store
            .set_message_category(
                MessageId::new("work:INBOX:9999"),
                MailCategory::Primary,
                "manual".to_owned(),
                false,
                1_750_000_003,
            )
            .await
            .unwrap_err();
        assert!(matches!(err, StoreError::NotFound(_)));
    }

    #[test]
    fn schema_migration_adds_unsubscribe_columns_idempotently() {
        let conn = Connection::open_in_memory().unwrap();
        // Simulate a legacy DB without the new unsubscribe/is_automated columns
        conn.execute_batch(
            "CREATE TABLE accounts (id TEXT PRIMARY KEY, config_json TEXT NOT NULL, state TEXT NOT NULL DEFAULT 'idle', last_sync_ts INTEGER, last_error TEXT, created_at_ts INTEGER NOT NULL, updated_at_ts INTEGER NOT NULL);
             CREATE TABLE messages (
                 id TEXT PRIMARY KEY, account_id TEXT NOT NULL, folder_path TEXT NOT NULL, uid INTEGER NOT NULL,
                 message_id_header TEXT, thread_id TEXT NOT NULL, in_reply_to TEXT, references_json TEXT NOT NULL DEFAULT '[]',
                 subject TEXT NOT NULL, from_name TEXT, from_addr TEXT NOT NULL, to_json TEXT NOT NULL DEFAULT '[]',
                 cc_json TEXT NOT NULL DEFAULT '[]', date_ts INTEGER NOT NULL, snippet TEXT NOT NULL DEFAULT '',
                 is_read INTEGER NOT NULL DEFAULT 0, is_starred INTEGER NOT NULL DEFAULT 0, is_draft INTEGER NOT NULL DEFAULT 0,
                 has_attachments INTEGER NOT NULL DEFAULT 0, needs_reply INTEGER NOT NULL DEFAULT 0,
                 snooze_until_ts INTEGER, follow_up_at_ts INTEGER, otp_code TEXT, otp_service TEXT,
                 raw_size INTEGER NOT NULL DEFAULT 0, UNIQUE(account_id, folder_path, uid)
             );
             CREATE TABLE sender_preferences (
                 sender_addr TEXT PRIMARY KEY, auto_translate INTEGER, display_mode TEXT,
                 engine TEXT, force_light_paper INTEGER, updated_at_ts INTEGER NOT NULL
             );",
        )
        .unwrap();

        // Running initialize_schema twice must succeed cleanly
        crate::schema::initialize_schema(&conn).unwrap();
        crate::schema::initialize_schema(&conn).unwrap();

        let msg_cols: Vec<String> = {
            let mut stmt = conn.prepare("PRAGMA table_info(messages)").unwrap();
            stmt.query_map([], |r| r.get::<_, String>(1))
                .unwrap()
                .collect::<Result<Vec<_>, _>>()
                .unwrap()
        };
        for expected in [
            "is_automated",
            "list_unsubscribe_url",
            "list_unsubscribe_mailto",
            "list_unsubscribe_post",
        ] {
            assert!(
                msg_cols.iter().any(|c| c == expected),
                "missing migrated column messages.{expected}"
            );
        }

        let pref_cols: Vec<String> = {
            let mut stmt = conn.prepare("PRAGMA table_info(sender_preferences)").unwrap();
            stmt.query_map([], |r| r.get::<_, String>(1))
                .unwrap()
                .collect::<Result<Vec<_>, _>>()
                .unwrap()
        };
        assert!(pref_cols.iter().any(|c| c == "unsubscribed_at_ts"));
    }

    #[tokio::test]
    async fn subscription_aggregation_triage_unsub_and_archive_work_end_to_end() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();
        store
            .upsert_folders(
                AccountId::new("work"),
                vec![
                    FolderInfo {
                        account_id: AccountId::new("work"),
                        path: FolderPath::new("INBOX"),
                        display_name: "INBOX".to_owned(),
                        special_use: SpecialUse::Inbox,
                        unread_count: 0,
                        total_count: 0,
                    },
                    FolderInfo {
                        account_id: AccountId::new("work"),
                        path: FolderPath::new("[Gmail]/All Mail"),
                        display_name: "All Mail".to_owned(),
                        special_use: SpecialUse::All,
                        unread_count: 0,
                        total_count: 0,
                    },
                    FolderInfo {
                        account_id: AccountId::new("work"),
                        path: FolderPath::new("Trash"),
                        display_name: "Trash".to_owned(),
                        special_use: SpecialUse::Trash,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        let now = 1_760_000_000_i64;
        let mk = |uid: u32,
                  folder: &str,
                  from_name: &str,
                  from_addr: &str,
                  subject: &str,
                  date_ts: i64,
                  is_read: bool,
                  is_draft: bool,
                  url: Option<&str>,
                  mailto: Option<&str>,
                  one_click: bool| UpsertMessageInput {
            id: MessageId::new(format!("work:{folder}:{uid}")),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new(folder),
            uid: MessageUid(uid),
            message_id_header: Some(format!("<sub-{uid}@example.com>")),
            thread_id: format!("thread-sub-{uid}"),
            in_reply_to: None,
            references: vec![],
            subject: subject.to_owned(),
            from_name: Some(from_name.to_owned()),
            from_addr: from_addr.to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts,
            snippet: "Subscription content".to_owned(),
            text_body: "Subscription content".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read,
            is_starred: false,
            is_draft,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: url.is_some() || mailto.is_some(),
            list_unsubscribe_url: url.map(ToOwned::to_owned),
            list_unsubscribe_mailto: mailto.map(ToOwned::to_owned),
            list_unsubscribe_post: one_click,
            raw_size: 256,
        };

        // 1. Zombie sender: 3 unread messages in last 14 days, RFC 8058 one-click
        // Even with neutral subject/address, List-Unsubscribe header should classify as Newsletters!
        for (i, days_ago) in [(1, 2), (2, 7), (3, 12)] {
            store
                .upsert_message(mk(
                    i,
                    "INBOX",
                    "Cloud Weekly",
                    "hello@cloudweekly.example",
                    &format!("Cloud Weekly #{i}"),
                    now - days_ago * 86_400,
                    false,
                    false,
                    Some("https://cloudweekly.example/unsub?id=1"),
                    Some("mailto:unsub@cloudweekly.example"),
                    true,
                ))
                .await
                .unwrap();
        }
        let m1 = store
            .get_message_summary(MessageId::new("work:INBOX:1"))
            .await
            .unwrap();
        assert_eq!(m1.category, MailCategory::Newsletters);
        assert!(m1.unsubscribe_one_click);
        assert_eq!(
            m1.unsubscribe_url.as_deref(),
            Some("https://cloudweekly.example/unsub?id=1")
        );

        // 2. Engaged sender: 2 read messages in last 10 days (100% read rate, NOT inactive)
        for (i, days_ago) in [(10, 1), (11, 8)] {
            store
                .upsert_message(mk(
                    i,
                    "INBOX",
                    "Craft Dispatch",
                    "editor@craft.example",
                    &format!("Craft Issue #{i}"),
                    now - days_ago * 86_400,
                    true,
                    false,
                    Some("https://craft.example/preferences"),
                    None,
                    false,
                ))
                .await
                .unwrap();
        }

        // 3. Trash & Draft messages from another sender must be excluded
        store
            .upsert_message(mk(
                20,
                "Trash",
                "Deleted List",
                "deleted@trash.example",
                "Old blast",
                now - 100,
                false,
                false,
                Some("https://trash.example/unsub"),
                None,
                true,
            ))
            .await
            .unwrap();
        store
            .upsert_message(mk(
                21,
                "INBOX",
                "Draft Promo",
                "draft@promo.example",
                "Draft blast",
                now - 100,
                false,
                true,
                Some("https://promo.example/unsub"),
                None,
                true,
            ))
            .await
            .unwrap();

        // Check smart_folder_counts().subscriptions == 2 active senders
        let (_, counts) = store.smart_folder_counts().await.unwrap();
        assert_eq!(counts.subscriptions, 2);

        // Check list_subscriptions ordering: zombie sender first, then engaged sender
        let subs = store.list_subscriptions(now).await.unwrap();
        assert_eq!(subs.len(), 2);
        assert_eq!(subs[0].sender_addr, "hello@cloudweekly.example");
        assert_eq!(subs[0].total_count, 3);
        assert_eq!(subs[0].recent_30d_count, 3);
        assert_eq!(subs[0].unread_count, 3);
        assert_eq!(subs[0].read_rate_pct, 0);
        assert!(subs[0].is_inactive);
        assert!(subs[0].unsubscribe_one_click);
        assert_eq!(subs[0].latest_message_id, MessageId::new("work:INBOX:1"));

        assert_eq!(subs[1].sender_addr, "editor@craft.example");
        assert_eq!(subs[1].total_count, 2);
        assert_eq!(subs[1].read_rate_pct, 100);
        assert!(!subs[1].is_inactive);
        assert!(!subs[1].unsubscribe_one_click);

        // Check SmartFolder::Subscriptions returns subscription messages
        let sub_msgs = store
            .list_messages(ListMessagesQuery {
                smart_folder: Some(SmartFolder::Subscriptions),
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: None,
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();
        assert_eq!(sub_msgs.len(), 5);

        // Pre-seed sender preference to confirm mark_sender_unsubscribed preserves existing fields
        store
            .upsert_sender_preference(SenderPreference {
                sender_addr: "hello@cloudweekly.example".to_owned(),
                auto_translate: Some(true),
                display_mode: Some("bilingual".to_owned()),
                engine: None,
                force_light_paper: Some(true),
                default_category: None,
                unsubscribed_at_ts: None,
                updated_at_ts: now - 500,
            })
            .await
            .unwrap();

        let unsub_pref = store
            .mark_sender_unsubscribed("HELLO@cloudweekly.example".to_owned(), now, true)
            .await
            .unwrap();
        assert_eq!(unsub_pref.unsubscribed_at_ts, Some(now));
        assert_eq!(unsub_pref.auto_translate, Some(true));
        assert_eq!(unsub_pref.force_light_paper, Some(true));
        assert_eq!(unsub_pref.default_category, Some(MailCategory::Promotions));

        // Active subscriptions count decrements from 2 -> 1
        let (_, counts_after) = store.smart_folder_counts().await.unwrap();
        assert_eq!(counts_after.subscriptions, 1);

        // Unsubscribed sender now sorts after active sender
        let subs_after = store.list_subscriptions(now).await.unwrap();
        assert_eq!(subs_after[0].sender_addr, "editor@craft.example");
        assert_eq!(subs_after[1].sender_addr, "hello@cloudweekly.example");
        assert_eq!(subs_after[1].unsubscribed_at_ts, Some(now));

        // Archive all messages from zombie sender -> moves to [Gmail]/All Mail
        let archived = store
            .archive_sender_messages("hello@cloudweekly.example".to_owned())
            .await
            .unwrap();
        assert_eq!(archived.len(), 3);
        let m1_archived = store
            .get_message_summary(MessageId::new("work:INBOX:1"))
            .await
            .unwrap();
        assert_eq!(m1_archived.folder_path, FolderPath::new("[Gmail]/All Mail"));

        // Second archive call is idempotent (already in archive/all folder)
        let archived_again = store
            .archive_sender_messages("hello@cloudweekly.example".to_owned())
            .await
            .unwrap();
        assert!(archived_again.is_empty());
    }

    #[tokio::test]
    async fn archive_sender_messages_preserves_unrelated_message_on_uid_collision_and_skips_sent_and_localized_folders() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();
        store
            .upsert_folders(
                AccountId::new("work"),
                vec![
                    FolderInfo {
                        account_id: AccountId::new("work"),
                        path: FolderPath::new("INBOX"),
                        display_name: "Inbox".to_owned(),
                        special_use: SpecialUse::Inbox,
                        unread_count: 0,
                        total_count: 0,
                    },
                    // Archive folder with Custom special_use to also test path-name fallback
                    FolderInfo {
                        account_id: AccountId::new("work"),
                        path: FolderPath::new("归档"),
                        display_name: "归档".to_owned(),
                        special_use: SpecialUse::Custom,
                        unread_count: 0,
                        total_count: 0,
                    },
                    FolderInfo {
                        account_id: AccountId::new("work"),
                        path: FolderPath::new("Sent"),
                        display_name: "Sent".to_owned(),
                        special_use: SpecialUse::Sent,
                        unread_count: 0,
                        total_count: 0,
                    },
                    FolderInfo {
                        account_id: AccountId::new("work"),
                        path: FolderPath::new("已删除"),
                        display_name: "已删除".to_owned(),
                        special_use: SpecialUse::Custom,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        let now = 1_760_000_000_i64;
        let mk_msg = |id: &str, folder: &str, uid: u32, msg_hdr: &str, from_addr: &str, subject: &str| {
            UpsertMessageInput {
                id: MessageId::new(id),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new(folder),
                uid: MessageUid(uid),
                message_id_header: Some(msg_hdr.to_owned()),
                thread_id: format!("thread-{id}"),
                in_reply_to: None,
                references: vec![],
                subject: subject.to_owned(),
                from_name: Some("Sender".to_owned()),
                from_addr: from_addr.to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: now,
                snippet: "Body".to_owned(),
                text_body: "Body".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: Some("https://news.example/unsub".to_owned()),
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: true,
                raw_size: 128,
            }
        };

        // Existing UNRELATED message in Archive ("归档") with UID 42
        store
            .upsert_message(mk_msg(
                "work:归档:42",
                "归档",
                42,
                "<unrelated-42@other.example>",
                "boss@company.example",
                "Important archived contract",
            ))
            .await
            .unwrap();

        // Newsletter message in INBOX with the SAME UID 42 but DIFFERENT message_id_header
        store
            .upsert_message(mk_msg(
                "work:INBOX:42",
                "INBOX",
                42,
                "<newsletter-42@news.example>",
                "digest@news.example",
                "Weekly Newsletter #42",
            ))
            .await
            .unwrap();

        // True duplicate in INBOX (same message_id_header as already-archived message)
        store
            .upsert_message(mk_msg(
                "work:归档:50",
                "归档",
                50,
                "<dup-50@news.example>",
                "digest@news.example",
                "Duplicate issue",
            ))
            .await
            .unwrap();
        store
            .upsert_message(mk_msg(
                "work:INBOX:50",
                "INBOX",
                50,
                "<dup-50@news.example>",
                "digest@news.example",
                "Duplicate issue",
            ))
            .await
            .unwrap();

        // Messages in Sent and localized Chinese Trash ("已删除") must NOT be archived
        store
            .upsert_message(mk_msg(
                "work:Sent:70",
                "Sent",
                70,
                "<sent-70@news.example>",
                "digest@news.example",
                "Sent copy",
            ))
            .await
            .unwrap();
        store
            .upsert_message(mk_msg(
                "work:已删除:71",
                "已删除",
                71,
                "<trash-71@news.example>",
                "digest@news.example",
                "Deleted copy",
            ))
            .await
            .unwrap();

        let moved = store
            .archive_sender_messages("digest@news.example".to_owned())
            .await
            .unwrap();
        assert_eq!(moved.len(), 2);

        // Both the unrelated archived message AND the moved newsletter message MUST survive!
        let unrelated = store
            .get_message_summary(MessageId::new("work:归档:42"))
            .await
            .expect("unrelated archived message must be preserved");
        assert_eq!(unrelated.folder_path, FolderPath::new("归档"));
        assert_eq!(unrelated.uid, MessageUid(42));

        let moved_newsletter = store
            .get_message_summary(MessageId::new("work:INBOX:42"))
            .await
            .expect("colliding newsletter must be moved with a synthetic UID, not deleted");
        assert_eq!(moved_newsletter.folder_path, FolderPath::new("归档"));
        assert_ne!(moved_newsletter.uid, MessageUid(42));
        assert!(moved_newsletter.uid.0 >= 0x7000_0001);

        // True duplicate source row was deduplicated, while the archived copy remains
        assert!(
            store
                .get_message_summary(MessageId::new("work:INBOX:50"))
                .await
                .is_err()
        );
        assert!(
            store
                .get_message_summary(MessageId::new("work:归档:50"))
                .await
                .is_ok()
        );

        // Sent and localized Trash remained untouched
        let sent_msg = store
            .get_message_summary(MessageId::new("work:Sent:70"))
            .await
            .unwrap();
        assert_eq!(sent_msg.folder_path, FolderPath::new("Sent"));
        let trash_msg = store
            .get_message_summary(MessageId::new("work:已删除:71"))
            .await
            .unwrap();
        assert_eq!(trash_msg.folder_path, FolderPath::new("已删除"));
    }

    #[tokio::test]
    async fn backfill_mail_categories_if_needed_runs_once_and_skips_subsequent_opens() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = std::path::PathBuf::from(format!("/tmp/plume-bf-once-{short}"));
        std::fs::create_dir_all(&dir).unwrap();
        let db_path = dir.join("plume.db");

        {
            // Initial open creates schema + runs one-time backfill marker
            let store = Store::open(&db_path).unwrap();
            store.upsert_account(sample_account()).await.unwrap();
        }

        // Insert a raw legacy-style promo row directly without resetting the one-time marker
        {
            let conn = Connection::open(&db_path).unwrap();
            conn.execute(
                "INSERT INTO messages (id, account_id, folder_path, uid, thread_id, subject, from_name, from_addr, date_ts, snippet, mail_category, category_source)
                 VALUES ('work:INBOX:900', 'work', 'INBOX', 900, 't900', 'Flash Sale: 60% OFF today', 'Shop', 'promo@shop.example', 2000, 'Coupon inside! Unsubscribe anytime.', 'primary', 'rule')",
                [],
            )
            .unwrap();
        }

        // Re-opening Store must NOT rescan all rows because the one-time backfill marker is already set
        let store2 = Store::open(&db_path).unwrap();
        let msg_after_reopen = store2
            .get_message_summary(MessageId::new("work:INBOX:900"))
            .await
            .unwrap();
        assert_eq!(
            msg_after_reopen.category,
            plume_core::MailCategory::Primary,
            "subsequent Store::open must skip redundant full-table backfill scan"
        );
        assert_eq!(store2.backfill_mail_categories_if_needed().await.unwrap(), 0);

        // Explicit backfill_mail_categories() still runs unconditionally when requested
        let updated = store2.backfill_mail_categories().await.unwrap();
        assert_eq!(updated, 1);
        let msg_after_explicit = store2
            .get_message_summary(MessageId::new("work:INBOX:900"))
            .await
            .unwrap();
        assert_eq!(
            msg_after_explicit.category,
            plume_core::MailCategory::Promotions
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn account_signature_round_trips_through_store_config_and_account_info() {
        let store = Store::open_in_memory().unwrap();
        let mut acct = sample_account();
        acct.signature = Some("Best regards,\nAlice".to_owned());
        store.upsert_account(acct).await.unwrap();

        let loaded_cfg = store.get_account_config(AccountId::new("work")).await.unwrap();
        assert_eq!(
            loaded_cfg.signature.as_deref(),
            Some("Best regards,\nAlice")
        );

        let infos = store.list_account_infos().await.unwrap();
        assert_eq!(infos.len(), 1);
        assert_eq!(
            infos[0].signature.as_deref(),
            Some("Best regards,\nAlice")
        );
    }
}
