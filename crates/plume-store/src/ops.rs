use crate::{
    EnqueueOfflineMutationInput, ListAttachmentsQuery, ListMessagesQuery, StoreError, StoreResult,
    UpsertMessageInput,
};
use plume_core::{
    AccountConfig, AccountId, AccountInfo, AccountStorageSummary, AccountSyncState, AliasId,
    AppSettings, AttachmentCategory, AttachmentMeta, AuthCheckStatus, DomainTrustLevel,
    DomainTrustPolicy, EmailAddress, EmailAuthResults, FolderInfo, FolderPath,
    IndexedAttachmentItem, MailCategory, MailLabel, MailRule, MessageDetail, MessageFlagsUpdate,
    MessageId, MessageSummary, MessageUid, OFFLINE_MUTATION_MAX_ATTEMPTS, OfflineMutationItem,
    OfflineMutationKind, OfflineMutationPayload, OfflineMutationStatus, OfflineQueueSnapshot,
    OtpRecord, OutboxId, OutboxItem, OutboxStatus, PrivacyShieldStats, RagEmailCandidate,
    ReplyTemplate, RuleAction, RuleActionKind, RuleAffectedMessage, RuleApplyMessageResult,
    RuleCondition, RuleEvalInput, RuleMatchMode, RulePreviewResult, RuleRunResult, SavedSearch,
    SecurityAnalysisInput, SendRequest, SenderPreference, SenderProfile, SmartFolder,
    SmartFolderCounts, SpecialUse, StorageBreakdown, SubscriptionSenderSummary, TempAlias,
    TempMessage, TrackerHostStat, TriageInput, VacuumResult, analyze_message_security,
    apply_domain_trust_policy, classify_attachment, classify_message, coalesce_flag_values,
    coalesce_label_diff, domain_lookup_candidates, evaluate_rule, extract_rag_keywords,
    next_retry_delay_secs, normalize_label, normalize_policy_domain, normalize_template_shortcut,
    parse_authentication_results, parse_search_query, sanitize_email_html, validate_rule,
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
        "DELETE FROM message_attachments WHERE account_id = ?1",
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
        "DELETE FROM message_tracker_stats WHERE account_id = ?1",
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

    let parsed_auth = parse_authentication_results(input.authentication_results.as_deref());
    let mut security_report = analyze_message_security(&SecurityAnalysisInput {
        auth: parsed_auth,
        from_name: input.from_name.as_deref(),
        from_addr: &input.from_addr,
        reply_to: input.reply_to.as_deref(),
        html_body: input.html_body.as_deref(),
        blocked_tracker_count: 0,
        tracker_hosts: Vec::new(),
    });
    if let Some(policy) = resolve_domain_policy_for_sender(&tx, &input.from_addr)? {
        apply_domain_trust_policy(&mut security_report, Some(&policy));
    }
    let auth_spf_col =
        (parsed_auth.spf != AuthCheckStatus::None).then_some(parsed_auth.spf.as_str());
    let auth_dkim_col =
        (parsed_auth.dkim != AuthCheckStatus::None).then_some(parsed_auth.dkim.as_str());
    let auth_dmarc_col =
        (parsed_auth.dmarc != AuthCheckStatus::None).then_some(parsed_auth.dmarc.as_str());
    let reply_to_col = security_report.reply_to.as_deref();
    let risk_level_col = security_report.risk_level.as_str();

    tx.execute(
        "INSERT INTO messages (
            id, account_id, folder_path, uid, message_id_header, thread_id, in_reply_to,
            references_json, subject, from_name, from_addr, to_json, cc_json, date_ts,
            snippet, is_read, is_starred, is_draft, has_attachments, needs_reply,
            snooze_until_ts, follow_up_at_ts, otp_code, otp_service, mail_category,
            category_source, is_automated, list_unsubscribe_url, list_unsubscribe_mailto,
            list_unsubscribe_post, auth_spf, auth_dkim, auth_dmarc, reply_to_addr,
            security_risk_level, raw_size
         ) VALUES (
            ?1, ?2, ?3, ?4, ?5, ?6, ?7,
            ?8, ?9, ?10, ?11, ?12, ?13, ?14,
            ?15, ?16, ?17, ?18, ?19, ?20,
            ?21, ?22, ?23, ?24, ?25,
            ?26, ?27, ?28, ?29,
            ?30, ?31, ?32, ?33, ?34,
            ?35, ?36
         )
         ON CONFLICT(account_id, folder_path, uid) DO UPDATE SET
            subject = excluded.subject,
            snippet = excluded.snippet,
            is_read = excluded.is_read,
            is_starred = excluded.is_starred,
            is_draft = excluded.is_draft,
            has_attachments = MAX(messages.has_attachments, excluded.has_attachments),
            otp_code = COALESCE(excluded.otp_code, messages.otp_code),
            otp_service = COALESCE(excluded.otp_service, messages.otp_service),
            is_automated = MAX(messages.is_automated, excluded.is_automated),
            list_unsubscribe_url = COALESCE(excluded.list_unsubscribe_url, messages.list_unsubscribe_url),
            list_unsubscribe_mailto = COALESCE(excluded.list_unsubscribe_mailto, messages.list_unsubscribe_mailto),
            list_unsubscribe_post = MAX(messages.list_unsubscribe_post, excluded.list_unsubscribe_post),
            auth_spf = COALESCE(excluded.auth_spf, messages.auth_spf),
            auth_dkim = COALESCE(excluded.auth_dkim, messages.auth_dkim),
            auth_dmarc = COALESCE(excluded.auth_dmarc, messages.auth_dmarc),
            reply_to_addr = COALESCE(excluded.reply_to_addr, messages.reply_to_addr),
            security_risk_level = CASE
                WHEN messages.security_risk_level = 'high' OR excluded.security_risk_level = 'high' THEN 'high'
                WHEN messages.security_risk_level = 'caution' OR excluded.security_risk_level = 'caution' THEN 'caution'
                ELSE 'none'
            END,
            mail_category = CASE
                WHEN messages.category_source IN ('manual', 'ai', 'user_rule') THEN messages.mail_category
                ELSE excluded.mail_category
            END,
            category_source = CASE
                WHEN messages.category_source IN ('manual', 'ai', 'user_rule') THEN messages.category_source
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
            i32::from(input.attachments.iter().any(|att| {
                !plume_core::is_non_user_attachment_meta(&att.filename, &att.content_type)
                    && !plume_core::is_effective_inline_attachment(att, input.html_body.as_deref())
            })),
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
            auth_spf_col,
            auth_dkim_col,
            auth_dmarc_col,
            reply_to_col,
            risk_level_col,
            input.raw_size
        ],
    )?;

    let body_key = body_cache_key(input.message_id_header.as_deref(), &input.id);
    if !input.text_body.is_empty() || input.html_body.is_some() || !input.attachments.is_empty() {
        tx.execute(
            "INSERT INTO message_bodies (account_id, message_id_key, text_body, html_body, attachments_json, cached_at_ts)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6)
             ON CONFLICT(account_id, message_id_key) DO UPDATE SET
                 text_body = CASE WHEN excluded.text_body = '' AND message_bodies.text_body != '' THEN message_bodies.text_body ELSE excluded.text_body END,
                 html_body = COALESCE(excluded.html_body, message_bodies.html_body),
                 attachments_json = CASE WHEN excluded.attachments_json = '[]' AND message_bodies.attachments_json != '[]' THEN message_bodies.attachments_json ELSE excluded.attachments_json END,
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

    if !input.attachments.is_empty() {
        let effective_message_id: String = tx
            .query_row(
                "SELECT id FROM messages WHERE account_id = ?1 AND folder_path = ?2 AND uid = ?3",
                params![
                    input.account_id.as_str(),
                    input.folder_path.as_str(),
                    input.uid.0
                ],
                |r| r.get(0),
            )
            .optional()?
            .unwrap_or_else(|| input.id.0.clone());

        tx.execute(
            "DELETE FROM message_attachments WHERE message_id = ?1",
            params![&effective_message_id],
        )?;
        for att in input.attachments.iter().filter(|att| {
            !plume_core::is_non_user_attachment_meta(&att.filename, &att.content_type)
        }) {
            let effective_inline =
                plume_core::is_effective_inline_attachment(att, input.html_body.as_deref());
            let category = classify_attachment(&att.filename, &att.content_type, &input.subject);
            tx.execute(
                "INSERT OR REPLACE INTO message_attachments (
                    message_id, account_id, part_id, filename, content_type, size_bytes,
                    category, is_inline, sender_name, sender_addr, subject, message_date_ts
                 ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12)",
                params![
                    &effective_message_id,
                    input.account_id.as_str(),
                    &att.part_id,
                    &att.filename,
                    &att.content_type,
                    att.size_bytes as i64,
                    category.as_str(),
                    i32::from(effective_inline),
                    input.from_name.as_deref(),
                    &input.from_addr,
                    &input.subject,
                    input.date_ts,
                ],
            )?;
        }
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
            SmartFolder::Scheduled | SmartFolder::TempMail | SmartFolder::Attachments => {
                // Handled via dedicated endpoints (outbox.list / tempmail.list / attachments.list)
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
            "vip" => {
                clauses.push(
                    "EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(messages.from_addr)) AND sp.is_vip = 1)"
                        .to_owned(),
                );
            }
            exact => {
                bind_vals.push(rusqlite::types::Value::Text(exact.to_owned()));
                clauses.push(format!("mail_category = ?{}", bind_vals.len()));
            }
        }
    }
    if let Some(label_id) = query
        .label_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        bind_vals.push(rusqlite::types::Value::Text(label_id.to_owned()));
        clauses.push(format!(
            "EXISTS (SELECT 1 FROM message_labels ml WHERE ml.message_id = messages.id AND ml.label_id = ?{})",
            bind_vals.len()
        ));
        if query.folder.is_none() && query.smart_folder.is_none() {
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
    }

    let dedup_starred =
        is_flagged_folder || matches!(query.smart_folder, Some(SmartFolder::Starred));

    bind_vals.push(rusqlite::types::Value::Integer(query.limit as i64));
    let limit_idx = bind_vals.len();
    bind_vals.push(rusqlite::types::Value::Integer(query.offset as i64));
    let offset_idx = bind_vals.len();

    let sql = if dedup_starred {
        format!(
            "SELECT id, account_id, folder_path, uid, message_id_header, thread_id, subject,
                    from_name, from_addr, to_json, date_ts, snippet, is_read, is_starred, is_draft,
                    has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service,
                    mail_category, category_source, list_unsubscribe_url, list_unsubscribe_mailto, list_unsubscribe_post,
                    is_vip, is_pinned
             FROM (
                 SELECT id, account_id, folder_path, uid, message_id_header, thread_id, subject,
                        from_name, from_addr, to_json, date_ts, snippet, is_read, is_starred, is_draft,
                        has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service,
                        mail_category, category_source, list_unsubscribe_url, list_unsubscribe_mailto, list_unsubscribe_post,
                        EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(from_addr)) AND sp.is_vip = 1) AS is_vip,
                        is_pinned,
                        ROW_NUMBER() OVER (
                            PARTITION BY account_id, COALESCE(NULLIF(message_id_header, ''), id)
                            ORDER BY CASE WHEN lower(folder_path) = 'inbox' THEN 0 ELSE 1 END, date_ts DESC
                        ) AS rn
                 FROM messages
                 WHERE {}
             )
             WHERE rn = 1
             ORDER BY is_pinned DESC, date_ts DESC
             LIMIT ?{limit_idx} OFFSET ?{offset_idx}",
            clauses.join(" AND ")
        )
    } else {
        format!(
            "SELECT id, account_id, folder_path, uid, message_id_header, thread_id, subject,
                    from_name, from_addr, to_json, date_ts, snippet, is_read, is_starred, is_draft,
                    has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service,
                    mail_category, category_source, list_unsubscribe_url, list_unsubscribe_mailto, list_unsubscribe_post,
                    EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(from_addr)) AND sp.is_vip = 1) AS is_vip,
                    is_pinned
             FROM messages
             WHERE {}
             ORDER BY is_pinned DESC, date_ts DESC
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
    drop(stmt);
    hydrate_message_labels(conn, &mut out)?;
    hydrate_muted_threads(conn, &mut out)?;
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
                    EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(from_addr)) AND sp.is_vip = 1) AS is_vip,
                    is_pinned,
                    cc_json, in_reply_to, references_json,
                    auth_spf, auth_dkim, auth_dmarc, reply_to_addr
             FROM messages WHERE id = ?1",
            params![message_id.as_str()],
            |r| {
                let summary = map_message_summary(r)?;
                let cc_json: String = r.get(28)?;
                let in_reply_to: Option<String> = r.get(29)?;
                let refs_json: String = r.get(30)?;
                let auth_spf: Option<String> = r.get(31)?;
                let auth_dkim: Option<String> = r.get(32)?;
                let auth_dmarc: Option<String> = r.get(33)?;
                let reply_to_addr: Option<String> = r.get(34)?;
                Ok((
                    summary,
                    cc_json,
                    in_reply_to,
                    refs_json,
                    auth_spf,
                    auth_dkim,
                    auth_dmarc,
                    reply_to_addr,
                ))
            },
        )
        .optional()?;

    let (
        mut summary,
        cc_json,
        in_reply_to,
        refs_json,
        auth_spf,
        auth_dkim,
        auth_dmarc,
        reply_to_addr,
    ) = row.ok_or_else(|| StoreError::NotFound(format!("message '{message_id}'")))?;
    hydrate_message_labels(conn, std::slice::from_mut(&mut summary))?;
    hydrate_muted_threads(conn, std::slice::from_mut(&mut summary))?;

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
        Some((t, h, att_json)) => {
            let parsed_atts = serde_json::from_str::<Vec<AttachmentMeta>>(&att_json)
                .unwrap_or_default()
                .into_iter()
                .filter(|att| {
                    !plume_core::is_non_user_attachment_meta(&att.filename, &att.content_type)
                        && !plume_core::is_effective_inline_attachment(att, h.as_deref())
                })
                .collect();
            (t, h, parsed_atts)
        }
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
    let (sanitized_html, blocked_remote_count, blocked_tracker_count, tracker_hosts) =
        match &html_body {
            Some(raw) => {
                let s = sanitize_email_html(raw, effective_allow_remote);
                (
                    Some(s.html),
                    s.blocked_remote_count,
                    s.blocked_tracker_count,
                    s.tracker_hosts,
                )
            }
            None => (None, 0, 0, Vec::new()),
        };

    let auth = EmailAuthResults {
        spf: auth_spf
            .as_deref()
            .map(AuthCheckStatus::parse_loose)
            .unwrap_or(AuthCheckStatus::None),
        dkim: auth_dkim
            .as_deref()
            .map(AuthCheckStatus::parse_loose)
            .unwrap_or(AuthCheckStatus::None),
        dmarc: auth_dmarc
            .as_deref()
            .map(AuthCheckStatus::parse_loose)
            .unwrap_or(AuthCheckStatus::None),
    };
    let mut security = analyze_message_security(&SecurityAnalysisInput {
        auth,
        from_name: summary.from.name.as_deref(),
        from_addr: &summary.from.address,
        reply_to: reply_to_addr.as_deref(),
        html_body: html_body.as_deref(),
        blocked_tracker_count,
        tracker_hosts: tracker_hosts.clone(),
    });
    let active_policy = resolve_domain_policy_for_sender(conn, &summary.from.address)?;
    apply_domain_trust_policy(&mut security, active_policy.as_ref());
    let _ = record_message_tracker_stats(
        conn,
        summary.id.as_str(),
        summary.account_id.as_str(),
        blocked_tracker_count,
        &tracker_hosts,
        now_unix(),
    );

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
        security,
        calendar_invites: Vec::new(),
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
                mail_category, category_source, list_unsubscribe_url, list_unsubscribe_mailto, list_unsubscribe_post,
                EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(from_addr)) AND sp.is_vip = 1) AS is_vip,
                is_pinned
         FROM messages WHERE thread_id = ?1 ORDER BY date_ts ASC",
    )?;
    let rows = stmt.query_map(params![thread_id], map_message_summary)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    drop(stmt);
    hydrate_message_labels(conn, &mut out)?;
    hydrate_muted_threads(conn, &mut out)?;
    Ok(out)
}

fn escape_like(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len());
    for ch in raw.chars() {
        match ch {
            '\\' | '%' | '_' => {
                out.push('\\');
                out.push(ch);
            }
            _ => out.push(ch),
        }
    }
    out
}

fn resolve_account_filter(conn: &mut Connection, filter: &str) -> StoreResult<Vec<String>> {
    let needle = filter.trim();
    if needle.is_empty() {
        return Ok(Vec::new());
    }
    let needle_lower = needle.to_lowercase();
    let mut stmt = conn.prepare("SELECT id, config_json FROM accounts")?;
    let rows = stmt.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?)))?;
    let mut matched = Vec::new();
    for row in rows {
        let (id, cfg_json) = row?;
        if id.eq_ignore_ascii_case(needle) {
            matched.push(id);
            continue;
        }
        if let Ok(cfg) = serde_json::from_str::<AccountConfig>(&cfg_json)
            && (cfg.display_name.to_lowercase() == needle_lower
                || cfg.email.address.eq_ignore_ascii_case(needle))
        {
            matched.push(id);
        }
    }
    Ok(matched)
}

/// Searches messages using Search 2.0 structured operators, FTS5 trigram matching
/// (for terms with `>= 3` characters), and escaped `LIKE` fallback (for `1–2`
/// character terms and `from:`/`to:` filters).
pub fn search_messages(
    conn: &mut Connection,
    query: &str,
    account_id: Option<&AccountId>,
    limit: usize,
) -> StoreResult<Vec<MessageSummary>> {
    let parsed = parse_search_query(query);
    if parsed.is_empty() || limit == 0 {
        return Ok(Vec::new());
    }

    let mut clauses: Vec<String> = Vec::new();
    let mut bind_vals: Vec<rusqlite::types::Value> = Vec::new();

    if let Some(acct_filter) = parsed.account.as_deref() {
        let mut matched_ids = resolve_account_filter(conn, acct_filter)?;
        if let Some(explicit_aid) = account_id {
            matched_ids.retain(|id| id == explicit_aid.as_str());
        }
        if matched_ids.is_empty() {
            return Ok(Vec::new());
        }
        if matched_ids.len() == 1 {
            bind_vals.push(rusqlite::types::Value::Text(matched_ids.remove(0)));
            clauses.push(format!("m.account_id = ?{}", bind_vals.len()));
        } else {
            let mut placeholders = Vec::with_capacity(matched_ids.len());
            for id in matched_ids {
                bind_vals.push(rusqlite::types::Value::Text(id));
                placeholders.push(format!("?{}", bind_vals.len()));
            }
            clauses.push(format!("m.account_id IN ({})", placeholders.join(", ")));
        }
    } else if let Some(explicit_aid) = account_id {
        bind_vals.push(rusqlite::types::Value::Text(explicit_aid.0.clone()));
        clauses.push(format!("m.account_id = ?{}", bind_vals.len()));
    }

    for sender in &parsed.from {
        let pat = format!("%{}%", escape_like(&sender.to_lowercase()));
        bind_vals.push(rusqlite::types::Value::Text(pat));
        let idx = bind_vals.len();
        clauses.push(format!(
            "(unicode_lower(COALESCE(m.from_name, '')) LIKE ?{idx} ESCAPE '\\' OR unicode_lower(m.from_addr) LIKE ?{idx} ESCAPE '\\')"
        ));
    }

    for recipient in &parsed.to {
        let pat = format!("%{}%", escape_like(&recipient.to_lowercase()));
        bind_vals.push(rusqlite::types::Value::Text(pat));
        let idx = bind_vals.len();
        clauses.push(format!(
            "(EXISTS (SELECT 1 FROM json_each(m.to_json) AS je WHERE unicode_lower(COALESCE(json_extract(je.value, '$.name'), '')) LIKE ?{idx} ESCAPE '\\' OR unicode_lower(COALESCE(json_extract(je.value, '$.address'), '')) LIKE ?{idx} ESCAPE '\\') OR EXISTS (SELECT 1 FROM json_each(m.cc_json) AS je WHERE unicode_lower(COALESCE(json_extract(je.value, '$.name'), '')) LIKE ?{idx} ESCAPE '\\' OR unicode_lower(COALESCE(json_extract(je.value, '$.address'), '')) LIKE ?{idx} ESCAPE '\\'))"
        ));
    }

    if let Some(has_att) = parsed.has_attachment {
        clauses.push(format!("m.has_attachments = {}", i32::from(has_att)));
    }
    if let Some(is_read) = parsed.is_read {
        clauses.push(format!("m.is_read = {}", i32::from(is_read)));
    }
    if let Some(is_starred) = parsed.is_starred {
        clauses.push(format!("m.is_starred = {}", i32::from(is_starred)));
    }
    if let Some(is_vip) = parsed.is_vip {
        if is_vip {
            clauses.push(
                "EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(m.from_addr)) AND sp.is_vip = 1)"
                    .to_owned(),
            );
        } else {
            clauses.push(
                "NOT EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(m.from_addr)) AND sp.is_vip = 1)"
                    .to_owned(),
            );
        }
    }
    if let Some(is_pinned) = parsed.is_pinned {
        clauses.push(format!("m.is_pinned = {}", i32::from(is_pinned)));
    }
    if let Some(is_muted) = parsed.is_muted {
        if is_muted {
            clauses.push(
                "EXISTS (SELECT 1 FROM muted_threads mt WHERE mt.thread_id = m.thread_id)"
                    .to_owned(),
            );
        } else {
            clauses.push(
                "NOT EXISTS (SELECT 1 FROM muted_threads mt WHERE mt.thread_id = m.thread_id)"
                    .to_owned(),
            );
        }
    }
    if let Some(category) = parsed.category {
        bind_vals.push(rusqlite::types::Value::Text(category.as_str().to_owned()));
        clauses.push(format!("m.mail_category = ?{}", bind_vals.len()));
    }
    for label_filter in &parsed.labels {
        let trimmed = label_filter.trim();
        if !trimmed.is_empty() {
            bind_vals.push(rusqlite::types::Value::Text(trimmed.to_owned()));
            let idx = bind_vals.len();
            clauses.push(format!(
                "EXISTS (SELECT 1 FROM message_labels ml JOIN labels l ON l.id = ml.label_id WHERE ml.message_id = m.id AND (unicode_lower(l.name) = unicode_lower(?{idx}) OR unicode_lower(l.id) = unicode_lower(?{idx})))"
            ));
        }
    }
    if let Some(after_ts) = parsed.after_ts {
        bind_vals.push(rusqlite::types::Value::Integer(after_ts));
        clauses.push(format!("m.date_ts >= ?{}", bind_vals.len()));
    }
    if let Some(before_ts) = parsed.before_ts {
        bind_vals.push(rusqlite::types::Value::Integer(before_ts));
        clauses.push(format!("m.date_ts <= ?{}", bind_vals.len()));
    }

    let mut fts_terms = Vec::new();
    let mut short_terms = Vec::new();
    for term in &parsed.text_terms {
        let char_count = term.chars().count();
        if char_count >= 3 {
            fts_terms.push(term.as_str());
        } else if char_count > 0 {
            short_terms.push(term.as_str());
        }
    }

    let from_clause = if !fts_terms.is_empty() {
        let fts_query = fts_terms
            .iter()
            .map(|term| format!("\"{}\"", term.replace('"', "\"\"")))
            .collect::<Vec<_>>()
            .join(" AND ");
        bind_vals.push(rusqlite::types::Value::Text(fts_query));
        clauses.push(format!("messages_fts MATCH ?{}", bind_vals.len()));
        "FROM messages_fts f JOIN messages m ON m.id = f.message_id"
    } else {
        "FROM messages m"
    };

    for short in short_terms {
        let pat = format!("%{}%", escape_like(&short.to_lowercase()));
        bind_vals.push(rusqlite::types::Value::Text(pat));
        let idx = bind_vals.len();
        clauses.push(format!(
            "(unicode_lower(m.subject) LIKE ?{idx} ESCAPE '\\' OR unicode_lower(COALESCE(m.from_name, '')) LIKE ?{idx} ESCAPE '\\' OR unicode_lower(m.from_addr) LIKE ?{idx} ESCAPE '\\' OR unicode_lower(m.snippet) LIKE ?{idx} ESCAPE '\\' OR EXISTS (SELECT 1 FROM messages_fts f_s WHERE f_s.message_id = m.id AND unicode_lower(f_s.text_body) LIKE ?{idx} ESCAPE '\\'))"
        ));
    }

    let where_clause = if clauses.is_empty() {
        "1=1".to_owned()
    } else {
        clauses.join(" AND ")
    };

    bind_vals.push(rusqlite::types::Value::Integer(limit as i64));
    let limit_idx = bind_vals.len();

    let sql = format!(
        "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
                m.from_name, m.from_addr, m.to_json, m.date_ts, m.snippet, m.is_read, m.is_starred, m.is_draft,
                m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service,
                m.mail_category, m.category_source, m.list_unsubscribe_url, m.list_unsubscribe_mailto, m.list_unsubscribe_post,
                EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(m.from_addr)) AND sp.is_vip = 1) AS is_vip,
                m.is_pinned
         {from_clause}
         WHERE {where_clause}
         ORDER BY m.is_pinned DESC, m.date_ts DESC
         LIMIT ?{limit_idx}"
    );

    let mut stmt = conn.prepare(&sql)?;
    let rows = stmt.query_map(rusqlite::params_from_iter(bind_vals), map_message_summary)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    drop(stmt);
    hydrate_message_labels(conn, &mut out)?;
    hydrate_muted_threads(conn, &mut out)?;
    Ok(out)
}

const VISIBLE_RAG_MESSAGE_WHERE: &str = "\
    m.is_draft = 0 \
    AND lower(m.folder_path) NOT LIKE '%trash%' \
    AND lower(m.folder_path) NOT LIKE '%deleted%' \
    AND lower(m.folder_path) != 'bin' \
    AND lower(m.folder_path) NOT LIKE '%/bin' \
    AND lower(m.folder_path) NOT LIKE '%.bin' \
    AND lower(m.folder_path) NOT LIKE '%draft%' \
    AND lower(m.folder_path) NOT LIKE '%junk%' \
    AND lower(m.folder_path) NOT LIKE '%spam%' \
    AND m.folder_path NOT LIKE '%已删除%' \
    AND m.folder_path NOT LIKE '%废纸篓%' \
    AND m.folder_path NOT LIKE '%草稿%' \
    AND m.folder_path NOT LIKE '%垃圾%' \
    AND NOT EXISTS ( \
        SELECT 1 FROM folders f \
        WHERE f.account_id = m.account_id \
          AND f.path = m.folder_path \
          AND f.special_use IN ('trash', 'drafts', 'junk') \
    ) \
    AND NOT EXISTS ( \
        SELECT 1 FROM messages tm \
        WHERE tm.account_id = m.account_id \
          AND NULLIF(trim(m.message_id_header), '') IS NOT NULL \
          AND NULLIF(trim(tm.message_id_header), '') = NULLIF(trim(m.message_id_header), '') \
          AND ( \
              lower(tm.folder_path) LIKE '%trash%' \
              OR lower(tm.folder_path) LIKE '%deleted%' \
              OR lower(tm.folder_path) = 'bin' \
              OR lower(tm.folder_path) LIKE '%/bin' \
              OR lower(tm.folder_path) LIKE '%.bin' \
              OR tm.folder_path LIKE '%已删除%' \
              OR tm.folder_path LIKE '%废纸篓%' \
              OR EXISTS ( \
                  SELECT 1 FROM folders tf \
                  WHERE tf.account_id = tm.account_id \
                    AND tf.path = tm.folder_path \
                    AND tf.special_use = 'trash' \
              ) \
          ) \
    )";

fn deduped_visible_rag_messages_cte(account_clause: &str) -> String {
    format!(
        "WITH deduped AS ( \
            SELECT \
                m.id, m.account_id, m.subject, m.from_name, m.from_addr, m.snippet, m.date_ts, \
                m.is_read, m.is_starred, m.needs_reply, m.has_attachments, \
                m.snooze_until_ts, m.follow_up_at_ts, m.mail_category, \
                COALESCE(b.text_body, '') AS text_body, \
                ROW_NUMBER() OVER ( \
                    PARTITION BY m.account_id, COALESCE(NULLIF(trim(m.message_id_header), ''), m.id) \
                    ORDER BY \
                        CASE WHEN m.id = (m.account_id || ':' || m.folder_path || ':' || m.uid) THEN 0 ELSE 1 END, \
                        CASE WHEN lower(m.folder_path) = 'inbox' THEN 0 ELSE 1 END, \
                        m.date_ts DESC, \
                        m.id ASC \
                ) AS rn \
            FROM messages m \
            LEFT JOIN message_bodies b \
              ON b.account_id = m.account_id \
             AND b.message_id_key = COALESCE(NULLIF(trim(m.message_id_header), ''), m.id) \
            WHERE {VISIBLE_RAG_MESSAGE_WHERE} {account_clause} \
        )"
    )
}

fn bound_rag_excerpt(text_body: &str, snippet: &str) -> String {
    let source = if !text_body.trim().is_empty() {
        text_body
    } else {
        snippet
    };
    let collapsed = source.split_whitespace().collect::<Vec<_>>().join(" ");
    collapsed.chars().take(500).collect()
}

fn map_rag_candidate(r: &Row<'_>) -> rusqlite::Result<RagEmailCandidate> {
    let from_name: Option<String> = r.get(3)?;
    let from_addr: String = r.get(4)?;
    let sender_name = from_name
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or(from_addr.as_str())
        .to_owned();
    let snippet: String = r.get(5)?;
    let text_body: String = r.get(14)?;
    let cat_str: String = r.get(13)?;

    Ok(RagEmailCandidate {
        message_id: MessageId::new(r.get::<_, String>(0)?),
        account_id: AccountId::new(r.get::<_, String>(1)?),
        sender_name,
        sender_addr: from_addr,
        subject: r.get(2)?,
        excerpt: bound_rag_excerpt(&text_body, &snippet),
        snippet,
        date_ts: r.get(6)?,
        is_read: r.get::<_, i32>(7)? != 0,
        is_starred: r.get::<_, i32>(8)? != 0,
        needs_reply: r.get::<_, i32>(9)? != 0,
        has_attachments: r.get::<_, i32>(10)? != 0,
        attachment_names: Vec::new(),
        snooze_until_ts: r.get(11)?,
        follow_up_at_ts: r.get(12)?,
        category: MailCategory::parse_loose(&cat_str).unwrap_or(MailCategory::Primary),
    })
}

fn attach_rag_attachment_names(
    conn: &Connection,
    candidates: &mut [RagEmailCandidate],
) -> StoreResult<()> {
    if candidates.is_empty() {
        return Ok(());
    }
    let mut placeholders = Vec::with_capacity(candidates.len());
    let mut bind_vals: Vec<rusqlite::types::Value> = Vec::with_capacity(candidates.len());
    for c in candidates.iter() {
        bind_vals.push(rusqlite::types::Value::Text(c.message_id.0.clone()));
        placeholders.push(format!("?{}", bind_vals.len()));
    }
    let sql = format!(
        "SELECT message_id, filename \
         FROM message_attachments \
         WHERE is_inline = 0 AND message_id IN ({}) \
         ORDER BY filename ASC, part_id ASC",
        placeholders.join(", ")
    );
    let mut stmt = conn.prepare(&sql)?;
    let rows = stmt.query_map(rusqlite::params_from_iter(bind_vals), |r| {
        Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?))
    })?;
    let mut map: std::collections::HashMap<String, Vec<String>> = std::collections::HashMap::new();
    for row in rows {
        let (mid, fname) = row?;
        map.entry(mid).or_default().push(fname);
    }
    for c in candidates.iter_mut() {
        if let Some(names) = map.remove(c.message_id.as_str()) {
            c.attachment_names = names;
        }
    }
    Ok(())
}

/// Collects deduplicated, Trash/Draft/Junk-free email candidates for Daily Inbox Briefing,
/// ordered by urgency/actionability (`needs_reply`, due follow-ups/snoozes, unread, recency).
pub fn collect_briefing_candidates(
    conn: &mut Connection,
    window_hours: u32,
    now_ts: i64,
    limit: usize,
) -> StoreResult<Vec<RagEmailCandidate>> {
    let clamped_hours = window_hours.clamp(1, 24 * 30) as i64;
    let cutoff_ts = now_ts.saturating_sub(clamped_hours * 3600);
    let effective_limit = limit.clamp(1, 50) as i64;

    let sql = format!(
        "{}
         SELECT id, account_id, subject, from_name, from_addr, snippet, date_ts,
                is_read, is_starred, needs_reply, has_attachments,
                snooze_until_ts, follow_up_at_ts, mail_category, text_body
         FROM deduped
         WHERE rn = 1
           AND (
               needs_reply = 1
               OR follow_up_at_ts IS NOT NULL
               OR snooze_until_ts IS NOT NULL
               OR date_ts >= ?1
           )
         ORDER BY
             needs_reply DESC,
             CASE
                 WHEN (follow_up_at_ts IS NOT NULL AND follow_up_at_ts <= ?2)
                   OR (snooze_until_ts IS NOT NULL AND snooze_until_ts <= ?2)
                 THEN 1 ELSE 0
             END DESC,
             CASE
                 WHEN follow_up_at_ts IS NOT NULL OR snooze_until_ts IS NOT NULL
                 THEN 1 ELSE 0
             END DESC,
             is_read ASC,
             date_ts DESC,
             id ASC
         LIMIT ?3",
        deduped_visible_rag_messages_cte("")
    );

    let mut stmt = conn.prepare(&sql)?;
    let rows = stmt.query_map(
        params![cutoff_ts, now_ts, effective_limit],
        map_rag_candidate,
    )?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    attach_rag_attachment_names(conn, &mut out)?;
    Ok(out)
}

fn has_billing_signal(cand: &RagEmailCandidate) -> bool {
    let subj_lower = cand.subject.to_ascii_lowercase();
    let snip_lower = cand.snippet.to_ascii_lowercase();
    let sender_name_lower = cand.sender_name.to_ascii_lowercase();
    let sender_addr_lower = cand.sender_addr.to_ascii_lowercase();
    let text_has_bill = |raw: &str, lower: &str| {
        raw.contains("发票")
            || raw.contains("账单")
            || raw.contains("收据")
            || raw.contains("报价")
            || raw.contains("付款")
            || raw.contains("报销")
            || lower.contains("invoice")
            || lower.contains("receipt")
            || lower.contains("bill")
            || lower.contains("billing")
            || lower.contains("quote")
            || lower.contains("payment")
            || lower.contains("renewal")
            || lower.contains("statement")
    };
    let sender_has_bill = |raw: &str, lower: &str| {
        raw.contains("账单")
            || raw.contains("财务")
            || lower.contains("billing")
            || lower.contains("invoice")
            || lower.contains("receipt")
            || lower.contains("stripe")
            || lower.contains("finance")
    };
    text_has_bill(&cand.subject, &subj_lower)
        || text_has_bill(&cand.snippet, &snip_lower)
        || sender_has_bill(&cand.sender_name, &sender_name_lower)
        || sender_has_bill(&cand.sender_addr, &sender_addr_lower)
        || cand.attachment_names.iter().any(|n| {
            let nl = n.to_ascii_lowercase();
            nl.contains("invoice")
                || nl.contains("receipt")
                || nl.contains("bill")
                || n.contains("发票")
                || n.contains("账单")
                || n.contains("收据")
        })
}

fn collect_fts_hits_for_keywords(
    conn: &mut Connection,
    keywords: &[String],
    account_id: Option<&AccountId>,
) -> StoreResult<std::collections::HashMap<String, i32>> {
    let mut hits: std::collections::HashMap<String, i32> = std::collections::HashMap::new();
    let sql = if account_id.is_some() {
        format!(
            "SELECT f.message_id \
             FROM messages_fts f \
             JOIN messages m ON m.id = f.message_id \
             WHERE messages_fts MATCH ?1 \
               AND m.account_id = ?2 \
               AND {VISIBLE_RAG_MESSAGE_WHERE} \
             LIMIT 80"
        )
    } else {
        format!(
            "SELECT f.message_id \
             FROM messages_fts f \
             JOIN messages m ON m.id = f.message_id \
             WHERE messages_fts MATCH ?1 \
               AND {VISIBLE_RAG_MESSAGE_WHERE} \
             LIMIT 80"
        )
    };
    let mut stmt = conn.prepare(&sql)?;
    for kw in keywords {
        if kw.chars().count() < 3 {
            continue;
        }
        let fts_term = format!("\"{}\"", kw.replace('"', "\"\""));
        if let Some(aid) = account_id {
            let rows =
                stmt.query_map(params![fts_term, aid.as_str()], |r| r.get::<_, String>(0))?;
            for r in rows {
                let mid = r?;
                *hits.entry(mid).or_insert(0) += 1;
            }
        } else {
            let rows = stmt.query_map(params![fts_term], |r| r.get::<_, String>(0))?;
            for r in rows {
                let mid = r?;
                *hits.entry(mid).or_insert(0) += 1;
            }
        }
    }
    Ok(hits)
}

fn append_keyword_or_clauses(
    fts_hits: &std::collections::HashMap<String, i32>,
    keywords: &[String],
    bind_vals: &mut Vec<rusqlite::types::Value>,
    or_clauses: &mut Vec<String>,
) {
    if !fts_hits.is_empty() {
        let mut placeholders = Vec::with_capacity(fts_hits.len());
        for mid in fts_hits.keys() {
            bind_vals.push(rusqlite::types::Value::Text(mid.clone()));
            placeholders.push(format!("?{}", bind_vals.len()));
        }
        or_clauses.push(format!("id IN ({})", placeholders.join(", ")));
    }

    for kw in keywords {
        let pat = format!("%{}%", escape_like(&kw.to_ascii_lowercase()));
        bind_vals.push(rusqlite::types::Value::Text(pat));
        let idx = bind_vals.len();
        or_clauses.push(format!(
            "(lower(subject) LIKE ?{idx} ESCAPE '\\' \
              OR lower(COALESCE(from_name, '')) LIKE ?{idx} ESCAPE '\\' \
              OR lower(from_addr) LIKE ?{idx} ESCAPE '\\' \
              OR lower(snippet) LIKE ?{idx} ESCAPE '\\' \
              OR lower(text_body) LIKE ?{idx} ESCAPE '\\' \
              OR EXISTS ( \
                  SELECT 1 FROM message_attachments a \
                  WHERE a.message_id = deduped.id \
                    AND a.is_inline = 0 \
                    AND lower(a.filename) LIKE ?{idx} ESCAPE '\\' \
              ))"
        ));
    }
}

fn query_rag_candidate_pool(
    conn: &mut Connection,
    account_clause: &str,
    or_clauses: &[String],
    bind_vals: Vec<rusqlite::types::Value>,
) -> StoreResult<Vec<RagEmailCandidate>> {
    if or_clauses.is_empty() {
        return Ok(Vec::new());
    }
    let sql = format!(
        "{}
         SELECT id, account_id, subject, from_name, from_addr, snippet, date_ts,
                is_read, is_starred, needs_reply, has_attachments,
                snooze_until_ts, follow_up_at_ts, mail_category, text_body
         FROM deduped
         WHERE rn = 1 AND ({})
         ORDER BY date_ts DESC, id ASC
         LIMIT 120",
        deduped_visible_rag_messages_cte(account_clause),
        or_clauses.join(" OR ")
    );
    let mut stmt = conn.prepare(&sql)?;
    let rows = stmt.query_map(rusqlite::params_from_iter(bind_vals), map_rag_candidate)?;
    let mut pool = Vec::new();
    for r in rows {
        pool.push(r?);
    }
    attach_rag_attachment_names(conn, &mut pool)?;
    Ok(pool)
}

struct LoweredRagFields {
    subject: String,
    sender_name: String,
    sender_addr: String,
    snippet: String,
    excerpt: String,
    attachments: Vec<String>,
}

impl LoweredRagFields {
    fn from_candidate(cand: &RagEmailCandidate) -> Self {
        Self {
            subject: cand.subject.to_ascii_lowercase(),
            sender_name: cand.sender_name.to_ascii_lowercase(),
            sender_addr: cand.sender_addr.to_ascii_lowercase(),
            snippet: cand.snippet.to_ascii_lowercase(),
            excerpt: cand.excerpt.to_ascii_lowercase(),
            attachments: cand
                .attachment_names
                .iter()
                .map(|n| n.to_ascii_lowercase())
                .collect(),
        }
    }
}

fn score_keywords_for_candidate(
    cand: &RagEmailCandidate,
    fields: &LoweredRagFields,
    fts_hits: &std::collections::HashMap<String, i32>,
    keywords: &[String],
) -> i32 {
    let mut score = fts_hits.get(cand.message_id.as_str()).copied().unwrap_or(0) * 12;
    for kw in keywords {
        let kw_lower = kw.to_ascii_lowercase();
        if fields.subject.contains(&kw_lower) {
            score += 16;
        }
        if fields.sender_name.contains(&kw_lower) || fields.sender_addr.contains(&kw_lower) {
            score += 15;
        }
        if fields.attachments.iter().any(|n| n.contains(&kw_lower)) {
            score += 18;
        }
        if fields.snippet.contains(&kw_lower) || fields.excerpt.contains(&kw_lower) {
            score += 8;
        }
    }
    score
}

/// Retrieves and ranks local email candidates for Ask My Inbox using FTS5 trigram matching,
/// escaped short-term `LIKE` across message fields and attachment filenames, and intent boosts.
///
/// When specific entity/topic keywords are present, intent boosts are applied ONLY to candidates
/// that matched at least one entity keyword (`entity_kw_score > 0`), preventing unrelated
/// attachment/billing/reply emails from polluting entity queries. Falls back to pure intent
/// matching only when zero entity-matched candidates exist.
pub fn retrieve_inbox_rag_context(
    conn: &mut Connection,
    question: &str,
    account_id: Option<&AccountId>,
    limit: usize,
) -> StoreResult<Vec<RagEmailCandidate>> {
    let effective_limit = limit.clamp(1, 20);
    let keywords = extract_rag_keywords(question);
    let (generic_keywords, entity_keywords): (Vec<String>, Vec<String>) = keywords
        .into_iter()
        .partition(|kw| plume_core::is_generic_rag_intent_token(kw));
    let q_lower = question.to_ascii_lowercase();

    let reply_intent = question.contains("回复")
        || question.contains("紧急")
        || q_lower.contains("reply")
        || q_lower.contains("respond")
        || q_lower.contains("urgent");
    let attachment_intent = question.contains("附件")
        || question.contains("报价单")
        || question.contains("合同")
        || q_lower.contains("attachment")
        || q_lower.contains("file")
        || q_lower.contains("pdf");
    let billing_intent = question.contains("发票")
        || question.contains("账单")
        || question.contains("收据")
        || question.contains("报价")
        || question.contains("付款")
        || question.contains("报销")
        || q_lower.contains("invoice")
        || q_lower.contains("receipt")
        || q_lower.contains("bill")
        || q_lower.contains("quote")
        || q_lower.contains("payment")
        || q_lower.contains("renewal")
        || q_lower.contains("statement");
    let followup_intent = question.contains("跟进")
        || question.contains("稍后")
        || question.contains("提醒")
        || q_lower.contains("follow")
        || q_lower.contains("snooze")
        || q_lower.contains("remind");

    let intent_boost = |cand: &RagEmailCandidate| -> i32 {
        let mut boost = 0;
        if reply_intent && cand.needs_reply {
            boost += 14;
        }
        if attachment_intent && cand.has_attachments {
            boost += 10;
        }
        if followup_intent && (cand.follow_up_at_ts.is_some() || cand.snooze_until_ts.is_some()) {
            boost += 12;
        }
        if billing_intent && has_billing_signal(cand) {
            boost += 12;
        }
        boost
    };

    // Step 1: Collect FTS5 trigram hits pre-filtered to visible non-trash/non-draft messages.
    let entity_fts_hits = collect_fts_hits_for_keywords(conn, &entity_keywords, account_id)?;
    let generic_fts_hits = collect_fts_hits_for_keywords(conn, &generic_keywords, account_id)?;

    let mut scored: Vec<(i32, RagEmailCandidate)> = Vec::new();

    // Step 2A: If specific entity/topic keywords exist, query and score entity matches first.
    if !entity_keywords.is_empty() {
        let mut bind_vals: Vec<rusqlite::types::Value> = Vec::new();
        let account_clause = if let Some(aid) = account_id {
            bind_vals.push(rusqlite::types::Value::Text(aid.0.clone()));
            format!("AND m.account_id = ?{}", bind_vals.len())
        } else {
            String::new()
        };
        let mut entity_or_clauses: Vec<String> = Vec::new();
        append_keyword_or_clauses(
            &entity_fts_hits,
            &entity_keywords,
            &mut bind_vals,
            &mut entity_or_clauses,
        );
        let pool = query_rag_candidate_pool(conn, &account_clause, &entity_or_clauses, bind_vals)?;
        for cand in pool {
            let fields = LoweredRagFields::from_candidate(&cand);
            let entity_kw_score =
                score_keywords_for_candidate(&cand, &fields, &entity_fts_hits, &entity_keywords);
            if entity_kw_score > 0 {
                let generic_kw_score = score_keywords_for_candidate(
                    &cand,
                    &fields,
                    &generic_fts_hits,
                    &generic_keywords,
                );
                let total_score = entity_kw_score + generic_kw_score + intent_boost(&cand);
                scored.push((total_score, cand));
            }
        }
    }

    // Step 2B: When no entity keywords exist (or zero entity-matched candidates were found),
    // query using generic intent keywords and structured SQL intent predicates.
    if scored.is_empty() {
        let mut bind_vals: Vec<rusqlite::types::Value> = Vec::new();
        let account_clause = if let Some(aid) = account_id {
            bind_vals.push(rusqlite::types::Value::Text(aid.0.clone()));
            format!("AND m.account_id = ?{}", bind_vals.len())
        } else {
            String::new()
        };
        let mut match_or_clauses: Vec<String> = Vec::new();
        append_keyword_or_clauses(
            &generic_fts_hits,
            &generic_keywords,
            &mut bind_vals,
            &mut match_or_clauses,
        );

        if reply_intent {
            match_or_clauses.push("needs_reply = 1".to_owned());
        }
        if attachment_intent {
            match_or_clauses.push("has_attachments = 1".to_owned());
        }
        if followup_intent {
            match_or_clauses
                .push("(follow_up_at_ts IS NOT NULL OR snooze_until_ts IS NOT NULL)".to_owned());
        }
        if billing_intent {
            match_or_clauses.push(
                "(lower(subject) LIKE '%invoice%' OR lower(subject) LIKE '%receipt%' \
                  OR lower(subject) LIKE '%bill%' OR lower(subject) LIKE '%billing%' \
                  OR lower(subject) LIKE '%quote%' OR lower(subject) LIKE '%payment%' \
                  OR lower(subject) LIKE '%renewal%' OR lower(subject) LIKE '%statement%' \
                  OR subject LIKE '%发票%' OR subject LIKE '%账单%' OR subject LIKE '%收据%' \
                  OR subject LIKE '%报价%' OR subject LIKE '%付款%' OR subject LIKE '%报销%' \
                  OR lower(snippet) LIKE '%invoice%' OR lower(snippet) LIKE '%receipt%' \
                  OR lower(snippet) LIKE '%bill%' OR lower(snippet) LIKE '%billing%' \
                  OR lower(snippet) LIKE '%quote%' OR lower(snippet) LIKE '%payment%' \
                  OR lower(snippet) LIKE '%renewal%' OR lower(snippet) LIKE '%statement%' \
                  OR snippet LIKE '%发票%' OR snippet LIKE '%账单%' OR snippet LIKE '%收据%' \
                  OR snippet LIKE '%报价%' OR snippet LIKE '%付款%' OR snippet LIKE '%报销%' \
                  OR lower(COALESCE(from_name, '')) LIKE '%billing%' \
                  OR lower(COALESCE(from_name, '')) LIKE '%invoice%' \
                  OR lower(COALESCE(from_name, '')) LIKE '%receipt%' \
                  OR lower(COALESCE(from_name, '')) LIKE '%stripe%' \
                  OR lower(COALESCE(from_name, '')) LIKE '%finance%' \
                  OR COALESCE(from_name, '') LIKE '%账单%' \
                  OR COALESCE(from_name, '') LIKE '%财务%' \
                  OR lower(from_addr) LIKE '%billing%' OR lower(from_addr) LIKE '%invoice%' \
                  OR lower(from_addr) LIKE '%receipt%' OR lower(from_addr) LIKE '%stripe%' \
                  OR lower(from_addr) LIKE '%finance%' \
                  OR EXISTS ( \
                      SELECT 1 FROM message_attachments a \
                      WHERE a.message_id = deduped.id \
                        AND a.is_inline = 0 \
                        AND (lower(a.filename) LIKE '%invoice%' \
                             OR lower(a.filename) LIKE '%receipt%' \
                             OR lower(a.filename) LIKE '%bill%' \
                             OR a.filename LIKE '%发票%' \
                             OR a.filename LIKE '%账单%' \
                             OR a.filename LIKE '%收据%') \
                  ))"
                .to_owned(),
            );
        }

        let pool = query_rag_candidate_pool(conn, &account_clause, &match_or_clauses, bind_vals)?;
        for cand in pool {
            let fields = LoweredRagFields::from_candidate(&cand);
            let score =
                score_keywords_for_candidate(&cand, &fields, &generic_fts_hits, &generic_keywords)
                    + intent_boost(&cand);

            if score > 0 {
                scored.push((score, cand));
            }
        }
    }

    if !scored.is_empty() {
        scored.sort_by(|(sa, a), (sb, b)| {
            sb.cmp(sa)
                .then_with(|| b.date_ts.cmp(&a.date_ts))
                .then_with(|| a.message_id.0.cmp(&b.message_id.0))
        });
        return Ok(scored
            .into_iter()
            .take(effective_limit)
            .map(|(_, c)| c)
            .collect());
    }

    // Fallback: return top min(limit, 8) recent visible non-trash/non-draft messages.
    let fallback_limit = effective_limit.min(8) as i64;
    let mut fb_vals: Vec<rusqlite::types::Value> = Vec::new();
    let fb_account_clause = if let Some(aid) = account_id {
        fb_vals.push(rusqlite::types::Value::Text(aid.0.clone()));
        format!("AND m.account_id = ?{}", fb_vals.len())
    } else {
        String::new()
    };
    fb_vals.push(rusqlite::types::Value::Integer(fallback_limit));
    let limit_idx = fb_vals.len();

    let fb_sql = format!(
        "{}
         SELECT id, account_id, subject, from_name, from_addr, snippet, date_ts,
                is_read, is_starred, needs_reply, has_attachments,
                snooze_until_ts, follow_up_at_ts, mail_category, text_body
         FROM deduped
         WHERE rn = 1
         ORDER BY date_ts DESC, id ASC
         LIMIT ?{limit_idx}",
        deduped_visible_rag_messages_cte(&fb_account_clause)
    );
    let mut stmt = conn.prepare(&fb_sql)?;
    let rows = stmt.query_map(rusqlite::params_from_iter(fb_vals), map_rag_candidate)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    attach_rag_attachment_names(conn, &mut out)?;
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

const VISIBLE_ATTACHMENT_WHERE: &str = "\
    a.is_inline = 0 \
    AND m.is_draft = 0 \
    AND lower(trim(a.content_type)) NOT IN ( \
        'text/vnd.google.email-reaction+json', \
        'application/vnd.google.email-reaction+json' \
    ) \
    AND NOT ( \
        lower(trim(a.filename)) IN ('', 'attachment.bin') \
        AND lower(trim(a.content_type)) IN ( \
            'message/delivery-status', \
            'message/disposition-notification', \
            'message/feedback-report', \
            'text/rfc822-headers' \
        ) \
    ) \
    AND lower(m.folder_path) NOT LIKE '%trash%' \
    AND lower(m.folder_path) NOT LIKE '%deleted%' \
    AND lower(m.folder_path) != 'bin' \
    AND lower(m.folder_path) NOT LIKE '%/bin' \
    AND lower(m.folder_path) NOT LIKE '%.bin' \
    AND lower(m.folder_path) NOT LIKE '%draft%' \
    AND m.folder_path NOT LIKE '%已删除%' \
    AND m.folder_path NOT LIKE '%废纸篓%' \
    AND m.folder_path NOT LIKE '%草稿%' \
    AND NOT EXISTS ( \
        SELECT 1 FROM folders f \
        WHERE f.account_id = m.account_id \
          AND f.path = m.folder_path \
          AND f.special_use IN ('trash', 'drafts') \
    ) \
    AND NOT EXISTS ( \
        SELECT 1 FROM messages tm \
        WHERE tm.account_id = m.account_id \
          AND NULLIF(trim(m.message_id_header), '') IS NOT NULL \
          AND NULLIF(trim(tm.message_id_header), '') = NULLIF(trim(m.message_id_header), '') \
          AND ( \
              lower(tm.folder_path) LIKE '%trash%' \
              OR lower(tm.folder_path) LIKE '%deleted%' \
              OR lower(tm.folder_path) = 'bin' \
              OR lower(tm.folder_path) LIKE '%/bin' \
              OR lower(tm.folder_path) LIKE '%.bin' \
              OR tm.folder_path LIKE '%已删除%' \
              OR tm.folder_path LIKE '%废纸篓%' \
              OR EXISTS ( \
                  SELECT 1 FROM folders tf \
                  WHERE tf.account_id = tm.account_id \
                    AND tf.path = tm.folder_path \
                    AND tf.special_use = 'trash' \
              ) \
          ) \
    )";

fn deduped_visible_attachments_cte() -> String {
    format!(
        "WITH deduped AS ( \
            SELECT \
                a.message_id, a.account_id, a.part_id, a.filename, a.content_type, a.size_bytes, \
                a.category, a.is_inline, a.sender_name, a.sender_addr, a.subject, a.message_date_ts, \
                ROW_NUMBER() OVER ( \
                    PARTITION BY a.account_id, COALESCE(NULLIF(trim(m.message_id_header), ''), m.id), a.part_id \
                    ORDER BY \
                        CASE WHEN m.id = (m.account_id || ':' || m.folder_path || ':' || m.uid) THEN 0 ELSE 1 END, \
                        CASE WHEN lower(m.folder_path) = 'inbox' THEN 0 ELSE 1 END, \
                        a.message_date_ts DESC, \
                        m.id ASC \
                ) AS rn \
            FROM message_attachments a \
            JOIN messages m ON m.id = a.message_id \
            WHERE {VISIBLE_ATTACHMENT_WHERE} \
        )"
    )
}

/// Idempotently backfills `message_attachments` for messages with `has_attachments = 1`
/// that have no indexed attachment rows yet, and reconciles legacy inline CID assets
/// that were stored with `is_inline = 0` before inline detection was added.
pub fn backfill_message_attachments_if_needed(conn: &mut Connection) -> StoreResult<usize> {
    let inserted = backfill_message_attachments(conn)?;
    let _ = reconcile_inline_cid_attachments(conn)?;
    Ok(inserted)
}

/// Marks previously cached inline CID attachments (referenced via `cid:` in `html_body`)
/// as `is_inline = 1` in `message_bodies` and `message_attachments`, and updates
/// `messages.has_attachments` accordingly. Fast no-op once reconciled.
pub fn reconcile_inline_cid_attachments(conn: &mut Connection) -> StoreResult<usize> {
    struct ReconcileCandidate {
        message_id: String,
        account_id: String,
        body_key: String,
        attachments_json: String,
        html_body: Option<String>,
    }

    let candidates: Vec<ReconcileCandidate> = {
        let mut stmt = conn.prepare(
            "SELECT m.id, m.account_id, b.message_id_key, b.attachments_json, b.html_body
             FROM messages m
             JOIN message_bodies b
               ON b.account_id = m.account_id
              AND b.message_id_key = COALESCE(NULLIF(trim(m.message_id_header), ''), m.id)
             WHERE b.attachments_json LIKE '%\"content_id\":\"%'
               AND b.html_body IS NOT NULL
               AND EXISTS (
                   SELECT 1 FROM message_attachments a
                   WHERE a.message_id = m.id AND a.is_inline = 0
               )",
        )?;
        stmt.query_map([], |r| {
            Ok(ReconcileCandidate {
                message_id: r.get(0)?,
                account_id: r.get(1)?,
                body_key: r.get(2)?,
                attachments_json: r.get(3)?,
                html_body: r.get(4)?,
            })
        })?
        .collect::<Result<Vec<_>, _>>()?
    };

    if candidates.is_empty() {
        return Ok(0);
    }

    let tx = conn.transaction()?;
    let mut reconciled = 0usize;
    for c in candidates {
        let mut attachments: Vec<AttachmentMeta> =
            serde_json::from_str(&c.attachments_json).unwrap_or_default();
        let mut newly_inline_parts = Vec::new();
        for att in &mut attachments {
            if !att.is_inline
                && plume_core::is_effective_inline_attachment(att, c.html_body.as_deref())
            {
                att.is_inline = true;
                newly_inline_parts.push(att.part_id.clone());
            }
        }
        if newly_inline_parts.is_empty() {
            continue;
        }
        let updated_json = serde_json::to_string(&attachments)?;
        tx.execute(
            "UPDATE message_bodies SET attachments_json = ?1
             WHERE account_id = ?2 AND message_id_key = ?3",
            params![updated_json, &c.account_id, &c.body_key],
        )?;
        for part_id in &newly_inline_parts {
            tx.execute(
                "UPDATE message_attachments SET is_inline = 1
                 WHERE message_id = ?1 AND part_id = ?2",
                params![&c.message_id, part_id],
            )?;
            reconciled += 1;
        }
        let has_real_attachments = attachments.iter().any(|att| {
            !att.is_inline
                && !plume_core::is_non_user_attachment_meta(&att.filename, &att.content_type)
        });
        tx.execute(
            "UPDATE messages SET has_attachments = ?1 WHERE id = ?2",
            params![i32::from(has_real_attachments), &c.message_id],
        )?;
    }
    tx.commit()?;
    Ok(reconciled)
}

/// Backfills `message_attachments` from `messages JOIN message_bodies` using `body_cache_key`.
pub fn backfill_message_attachments(conn: &mut Connection) -> StoreResult<usize> {
    struct BackfillCandidate {
        message_id: String,
        account_id: String,
        from_name: Option<String>,
        from_addr: String,
        subject: String,
        date_ts: i64,
        attachments_json: String,
    }

    let candidates: Vec<BackfillCandidate> = {
        let mut stmt = conn.prepare(
            "SELECT m.id, m.account_id, m.from_name, m.from_addr, m.subject, m.date_ts, b.attachments_json
             FROM messages m
             JOIN message_bodies b
               ON b.account_id = m.account_id
              AND b.message_id_key = COALESCE(NULLIF(trim(m.message_id_header), ''), m.id)
             WHERE m.has_attachments = 1
               AND b.attachments_json != '[]'
               AND NOT EXISTS (
                   SELECT 1 FROM message_attachments a WHERE a.message_id = m.id
               )",
        )?;
        stmt.query_map([], |r| {
            Ok(BackfillCandidate {
                message_id: r.get(0)?,
                account_id: r.get(1)?,
                from_name: r.get(2)?,
                from_addr: r.get(3)?,
                subject: r.get(4)?,
                date_ts: r.get(5)?,
                attachments_json: r.get(6)?,
            })
        })?
        .collect::<Result<Vec<_>, _>>()?
    };

    if candidates.is_empty() {
        return Ok(0);
    }

    let tx = conn.transaction()?;
    let mut inserted = 0usize;
    for c in candidates {
        let attachments: Vec<AttachmentMeta> =
            serde_json::from_str(&c.attachments_json).unwrap_or_default();
        for att in attachments.into_iter().filter(|att| {
            !plume_core::is_non_user_attachment_meta(&att.filename, &att.content_type)
        }) {
            let category = classify_attachment(&att.filename, &att.content_type, &c.subject);
            tx.execute(
                "INSERT OR IGNORE INTO message_attachments (
                    message_id, account_id, part_id, filename, content_type, size_bytes,
                    category, is_inline, sender_name, sender_addr, subject, message_date_ts
                 ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12)",
                params![
                    &c.message_id,
                    &c.account_id,
                    &att.part_id,
                    &att.filename,
                    &att.content_type,
                    att.size_bytes as i64,
                    category.as_str(),
                    i32::from(att.is_inline),
                    c.from_name.as_deref(),
                    &c.from_addr,
                    &c.subject,
                    c.date_ts,
                ],
            )?;
            inserted += 1;
        }
    }
    tx.commit()?;
    Ok(inserted)
}

/// Lists indexed non-inline attachments across accounts, excluding drafts and trashed messages.
pub fn list_attachments(
    conn: &mut Connection,
    query: &ListAttachmentsQuery,
) -> StoreResult<Vec<IndexedAttachmentItem>> {
    let mut clauses = vec!["rn = 1".to_owned()];
    let mut bind_vals: Vec<rusqlite::types::Value> = Vec::new();

    if let Some(cat) = query.category
        && cat != AttachmentCategory::All
    {
        bind_vals.push(rusqlite::types::Value::Text(cat.as_str().to_owned()));
        clauses.push(format!("category = ?{}", bind_vals.len()));
    }

    if let Some(aid) = &query.account_id {
        bind_vals.push(rusqlite::types::Value::Text(aid.0.clone()));
        clauses.push(format!("account_id = ?{}", bind_vals.len()));
    }

    if let Some(raw_q) = query
        .query
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        let pat = format!("%{}%", escape_like(&raw_q.to_ascii_lowercase()));
        bind_vals.push(rusqlite::types::Value::Text(pat));
        let idx = bind_vals.len();
        clauses.push(format!(
            "(lower(filename) LIKE ?{idx} ESCAPE '\\' \
              OR lower(COALESCE(sender_name, '')) LIKE ?{idx} ESCAPE '\\' \
              OR lower(sender_addr) LIKE ?{idx} ESCAPE '\\' \
              OR lower(subject) LIKE ?{idx} ESCAPE '\\')"
        ));
    }

    let effective_limit = if query.limit == 0 { 100 } else { query.limit };
    bind_vals.push(rusqlite::types::Value::Integer(effective_limit as i64));
    let limit_idx = bind_vals.len();
    bind_vals.push(rusqlite::types::Value::Integer(query.offset as i64));
    let offset_idx = bind_vals.len();

    let sql = format!(
        "{}
         SELECT message_id, account_id, part_id, filename, content_type, size_bytes,
                category, is_inline, sender_name, sender_addr, subject, message_date_ts
         FROM deduped
         WHERE {}
         ORDER BY message_date_ts DESC, filename ASC, part_id ASC
         LIMIT ?{limit_idx} OFFSET ?{offset_idx}",
        deduped_visible_attachments_cte(),
        clauses.join(" AND ")
    );

    let mut stmt = conn.prepare(&sql)?;
    let rows = stmt.query_map(rusqlite::params_from_iter(bind_vals), |r| {
        let cat_str: String = r.get(6)?;
        Ok(IndexedAttachmentItem {
            message_id: MessageId::new(r.get::<_, String>(0)?),
            account_id: AccountId::new(r.get::<_, String>(1)?),
            part_id: r.get(2)?,
            filename: r.get(3)?,
            content_type: r.get(4)?,
            size_bytes: r.get::<_, i64>(5)?.max(0) as u64,
            category: AttachmentCategory::parse_loose(&cat_str)
                .unwrap_or(AttachmentCategory::Other),
            is_inline: r.get::<_, i32>(7)? != 0,
            sender_name: r.get(8)?,
            sender_addr: r.get(9)?,
            subject: r.get(10)?,
            message_date_ts: r.get(11)?,
        })
    })?;

    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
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
    let is_vip: Option<i64> = r.get(6)?;
    Ok(SenderPreference {
        sender_addr: r.get(0)?,
        auto_translate: auto_translate.map(|v| v != 0),
        display_mode: r.get(2)?,
        engine: r.get(3)?,
        force_light_paper: force_light_paper.map(|v| v != 0),
        default_category,
        is_vip: is_vip.map(|v| v != 0),
        unsubscribed_at_ts: r.get(7)?,
        updated_at_ts: r.get(8)?,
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
    let drafts = q("SELECT COUNT(*) FROM messages WHERE (is_draft = 1 \
         OR lower(folder_path) LIKE '%draft%' \
         OR EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'drafts')) \
         AND lower(folder_path) NOT LIKE '%trash%' \
         AND lower(folder_path) NOT LIKE '%deleted%' \
         AND lower(folder_path) NOT LIKE '%bin%' \
         AND folder_path NOT LIKE '%已删除%' \
         AND folder_path NOT LIKE '%废纸篓%' \
         AND NOT EXISTS (SELECT 1 FROM folders f WHERE f.account_id = messages.account_id AND f.path = messages.folder_path AND f.special_use = 'trash')")?;
    let temp_mail = q("SELECT COUNT(*) FROM temp_aliases")?;
    let subscriptions = q("SELECT COUNT(DISTINCT lower(trim(m.from_addr)))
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
           AND sp.unsubscribed_at_ts IS NULL")?;
    let attachments_sql = format!(
        "{} SELECT COUNT(*) FROM deduped WHERE rn = 1",
        deduped_visible_attachments_cte()
    );
    let attachments = q(&attachments_sql)?;
    let inbox_primary = q("SELECT COUNT(*) FROM messages
         WHERE lower(folder_path) = 'inbox'
           AND snooze_until_ts IS NULL
           AND is_draft = 0
           AND mail_category = 'primary'")?;
    let inbox_vip = q("SELECT COUNT(*) FROM messages
         WHERE lower(folder_path) = 'inbox'
           AND snooze_until_ts IS NULL
           AND is_draft = 0
           AND EXISTS (
               SELECT 1 FROM sender_preferences sp
               WHERE sp.sender_addr = lower(trim(messages.from_addr))
                 AND sp.is_vip = 1
           )")?;
    let inbox_updates = q("SELECT COUNT(*) FROM messages
         WHERE lower(folder_path) = 'inbox'
           AND snooze_until_ts IS NULL
           AND is_draft = 0
           AND mail_category = 'updates'")?;
    let inbox_promotions = q("SELECT COUNT(*) FROM messages
         WHERE lower(folder_path) = 'inbox'
           AND snooze_until_ts IS NULL
           AND is_draft = 0
           AND mail_category = 'promotions'")?;
    let inbox_newsletters = q("SELECT COUNT(*) FROM messages
         WHERE lower(folder_path) = 'inbox'
           AND snooze_until_ts IS NULL
           AND is_draft = 0
           AND mail_category = 'newsletters'")?;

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
            attachments,
            inbox_primary,
            inbox_vip,
            inbox_updates,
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
        let recent_30d_count = items.iter().filter(|m| m.date_ts >= cutoff_30d).count() as u64;
        let unread_count = items.iter().filter(|m| !m.is_read).count() as u64;
        let read_count = total_count.saturating_sub(unread_count);
        let read_rate_pct = (read_count * 100)
            .checked_div(total_count)
            .unwrap_or(0)
            .min(100) as u8;
        let is_inactive = (recent_30d_count >= 2 && read_rate_pct <= 20)
            || (total_count >= 3 && read_rate_pct == 0);

        let sender_name = items.iter().find_map(|m| {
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
            "SELECT sender_addr, auto_translate, display_mode, engine, force_light_paper, default_category, is_vip, unsubscribed_at_ts, updated_at_ts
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
            is_vip: None,
            unsubscribed_at_ts: Some(now_ts),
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

pub fn message_exists(conn: &mut Connection, message_id: &MessageId) -> StoreResult<bool> {
    let exists: bool = conn.query_row(
        "SELECT EXISTS(SELECT 1 FROM messages WHERE id = ?1)",
        params![message_id.as_str()],
        |r| r.get::<_, i32>(0),
    )? != 0;
    Ok(exists)
}

fn rule_match_mode_str(mode: RuleMatchMode) -> &'static str {
    match mode {
        RuleMatchMode::All => "all",
        RuleMatchMode::Any => "any",
    }
}

fn parse_rule_match_mode(raw: &str) -> RuleMatchMode {
    match raw.trim().to_ascii_lowercase().as_str() {
        "any" => RuleMatchMode::Any,
        _ => RuleMatchMode::All,
    }
}

fn map_mail_rule(r: &Row<'_>) -> rusqlite::Result<MailRule> {
    let account_id: Option<String> = r.get(3)?;
    let match_mode_str: String = r.get(4)?;
    let conditions_json: String = r.get(5)?;
    let actions_json: String = r.get(6)?;
    let conditions: Vec<RuleCondition> = serde_json::from_str(&conditions_json).unwrap_or_default();
    let actions: Vec<RuleAction> = serde_json::from_str(&actions_json).unwrap_or_default();
    Ok(MailRule {
        id: r.get(0)?,
        name: r.get(1)?,
        enabled: r.get::<_, i32>(2)? != 0,
        account_id: account_id
            .filter(|s| !s.trim().is_empty())
            .map(AccountId::new),
        match_mode: parse_rule_match_mode(&match_mode_str),
        conditions,
        actions,
        stop_processing: r.get::<_, i32>(7)? != 0,
        priority: r.get(8)?,
        hit_count: r.get::<_, i64>(9)?.max(0) as u64,
        last_hit_ts: r.get(10)?,
        created_at_ts: r.get(11)?,
        updated_at_ts: r.get(12)?,
    })
}

pub fn list_mail_rules(conn: &mut Connection) -> StoreResult<Vec<MailRule>> {
    let mut stmt = conn.prepare(
        "SELECT id, name, enabled, account_id, match_mode, conditions_json, actions_json,
                stop_processing, priority, hit_count, last_hit_ts, created_at_ts, updated_at_ts
         FROM mail_rules
         ORDER BY priority ASC, created_at_ts ASC, id ASC",
    )?;
    let rows = stmt.query_map([], map_mail_rule)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn get_mail_rule(conn: &mut Connection, rule_id: &str) -> StoreResult<MailRule> {
    conn.query_row(
        "SELECT id, name, enabled, account_id, match_mode, conditions_json, actions_json,
                stop_processing, priority, hit_count, last_hit_ts, created_at_ts, updated_at_ts
         FROM mail_rules
         WHERE id = ?1",
        params![rule_id],
        map_mail_rule,
    )
    .optional()?
    .ok_or_else(|| StoreError::NotFound(format!("mail rule '{rule_id}'")))
}

pub fn upsert_mail_rule(
    conn: &mut Connection,
    rule: &MailRule,
    now_ts: i64,
) -> StoreResult<MailRule> {
    let mut normalized = rule.clone();
    plume_core::normalize_rule(&mut normalized);
    validate_rule(&normalized).map_err(StoreError::InvalidState)?;

    let id = {
        let trimmed = normalized.id.trim();
        if trimmed.is_empty() {
            uuid::Uuid::new_v4().to_string()
        } else {
            trimmed.to_owned()
        }
    };

    let existing: Option<(u64, Option<i64>, i64)> = conn
        .query_row(
            "SELECT hit_count, last_hit_ts, created_at_ts FROM mail_rules WHERE id = ?1",
            params![&id],
            |r| Ok((r.get::<_, i64>(0)?.max(0) as u64, r.get(1)?, r.get(2)?)),
        )
        .optional()?;

    let (hit_count, last_hit_ts, created_at_ts) = match existing {
        Some((prev_hits, prev_last_hit, prev_created)) => (prev_hits, prev_last_hit, prev_created),
        None => (
            normalized.hit_count,
            normalized.last_hit_ts,
            if normalized.created_at_ts > 0 {
                normalized.created_at_ts
            } else {
                now_ts
            },
        ),
    };

    let name = normalized.name.trim().to_owned();
    let account_id = normalized
        .account_id
        .as_ref()
        .map(|a| a.as_str().trim())
        .filter(|s| !s.is_empty())
        .map(AccountId::new);
    let conditions_json = serde_json::to_string(&normalized.conditions)?;
    let actions_json = serde_json::to_string(&normalized.actions)?;

    conn.execute(
        "INSERT INTO mail_rules (
            id, name, enabled, account_id, match_mode, conditions_json, actions_json,
            stop_processing, priority, hit_count, last_hit_ts, created_at_ts, updated_at_ts
         ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13)
         ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            enabled = excluded.enabled,
            account_id = excluded.account_id,
            match_mode = excluded.match_mode,
            conditions_json = excluded.conditions_json,
            actions_json = excluded.actions_json,
            stop_processing = excluded.stop_processing,
            priority = excluded.priority,
            hit_count = excluded.hit_count,
            last_hit_ts = excluded.last_hit_ts,
            created_at_ts = excluded.created_at_ts,
            updated_at_ts = excluded.updated_at_ts",
        params![
            &id,
            &name,
            i32::from(normalized.enabled),
            account_id.as_ref().map(AccountId::as_str),
            rule_match_mode_str(normalized.match_mode),
            &conditions_json,
            &actions_json,
            i32::from(normalized.stop_processing),
            normalized.priority,
            hit_count as i64,
            last_hit_ts,
            created_at_ts,
            now_ts,
        ],
    )?;

    get_mail_rule(conn, &id)
}

pub fn delete_mail_rule(conn: &mut Connection, rule_id: &str) -> StoreResult<bool> {
    let changed = conn.execute("DELETE FROM mail_rules WHERE id = ?1", params![rule_id])?;
    Ok(changed > 0)
}

struct RuleCandidateRow {
    summary: MessageSummary,
    text_body: String,
}

fn load_inbox_rule_candidates(
    conn: &Connection,
    account_id: Option<&AccountId>,
) -> StoreResult<Vec<RuleCandidateRow>> {
    let base_select = "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
                m.from_name, m.from_addr, m.to_json, m.date_ts, m.snippet, m.is_read, m.is_starred, m.is_draft,
                m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service,
                m.mail_category, m.category_source, m.list_unsubscribe_url, m.list_unsubscribe_mailto, m.list_unsubscribe_post,
                EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(m.from_addr)) AND sp.is_vip = 1) AS is_vip,
                m.is_pinned,
                COALESCE(b.text_body, '')
         FROM messages m
         LEFT JOIN message_bodies b
           ON b.account_id = m.account_id
          AND b.message_id_key = COALESCE(NULLIF(trim(m.message_id_header), ''), m.id)
         WHERE m.is_draft = 0
           AND m.snooze_until_ts IS NULL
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
                 AND f.special_use IN ('trash', 'drafts', 'sent', 'archive', 'all', 'junk')
           )";

    let map_row = |r: &Row<'_>| -> rusqlite::Result<RuleCandidateRow> {
        let summary = map_message_summary(r)?;
        let text_body: String = r.get(28)?;
        Ok(RuleCandidateRow { summary, text_body })
    };

    let mut out = Vec::new();
    if let Some(aid) = account_id {
        let sql = format!("{base_select} AND m.account_id = ?1 ORDER BY m.date_ts DESC, m.id DESC");
        let mut stmt = conn.prepare(&sql)?;
        let rows = stmt.query_map(params![aid.as_str()], map_row)?;
        for r in rows {
            out.push(r?);
        }
    } else {
        let sql = format!("{base_select} ORDER BY m.date_ts DESC, m.id DESC");
        let mut stmt = conn.prepare(&sql)?;
        let rows = stmt.query_map([], map_row)?;
        for r in rows {
            out.push(r?);
        }
    }
    Ok(out)
}

fn eval_rule_against_candidate(rule: &MailRule, candidate: &RuleCandidateRow) -> bool {
    let to_addrs: Vec<String> = candidate
        .summary
        .to
        .iter()
        .map(|addr| addr.address.clone())
        .collect();
    let has_unsubscribe = candidate.summary.unsubscribe_url.is_some()
        || candidate.summary.unsubscribe_mailto.is_some();
    let input = RuleEvalInput {
        account_id: candidate.summary.account_id.as_str(),
        from_addr: &candidate.summary.from.address,
        from_name: candidate.summary.from.name.as_deref(),
        to_addrs: &to_addrs,
        subject: &candidate.summary.subject,
        snippet: &candidate.summary.snippet,
        text_body: &candidate.text_body,
        has_attachments: candidate.summary.has_attachments,
        category: candidate.summary.category,
        has_unsubscribe,
    };
    evaluate_rule(rule, &input)
}

pub fn preview_mail_rule(
    conn: &mut Connection,
    rule: &MailRule,
    limit: usize,
) -> StoreResult<RulePreviewResult> {
    let mut normalized = rule.clone();
    plume_core::normalize_rule(&mut normalized);
    validate_rule(&normalized).map_err(StoreError::InvalidState)?;
    let capped_limit = limit.clamp(1, 50);
    let candidates = load_inbox_rule_candidates(conn, normalized.account_id.as_ref())?;

    let mut matched_count = 0usize;
    let mut samples = Vec::new();
    for candidate in candidates {
        if eval_rule_against_candidate(&normalized, &candidate) {
            matched_count += 1;
            if samples.len() < capped_limit {
                samples.push(candidate.summary);
            }
        }
    }

    Ok(RulePreviewResult {
        matched_count,
        samples,
    })
}

fn parse_rule_bool(raw: &str) -> Option<bool> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "true" => Some(true),
        "false" => Some(false),
        _ => None,
    }
}

fn resolve_archive_folder_for_account(
    tx: &rusqlite::Transaction<'_>,
    account_id: &str,
    cache: &mut std::collections::HashMap<String, String>,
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

fn resolve_move_target_for_account(
    tx: &rusqlite::Transaction<'_>,
    account_id: &str,
    requested: &str,
    archive_cache: &mut std::collections::HashMap<String, String>,
) -> StoreResult<String> {
    let trimmed = requested.trim();
    if let Some(exact) = tx
        .query_row(
            "SELECT path FROM folders WHERE account_id = ?1 AND path = ?2 LIMIT 1",
            params![account_id, trimmed],
            |r| r.get::<_, String>(0),
        )
        .optional()?
    {
        return Ok(exact);
    }
    if let Some(ci_match) = tx
        .query_row(
            "SELECT path FROM folders WHERE account_id = ?1 AND lower(path) = lower(?2) LIMIT 1",
            params![account_id, trimmed],
            |r| r.get::<_, String>(0),
        )
        .optional()?
    {
        return Ok(ci_match);
    }

    let lower = trimmed.to_ascii_lowercase();
    if lower == "archive" {
        return resolve_archive_folder_for_account(tx, account_id, archive_cache);
    }
    if lower == "trash" {
        let resolved: Option<String> = tx
            .query_row(
                "SELECT path FROM folders
                 WHERE account_id = ?1 AND special_use = 'trash'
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
                       AND (lower(path) LIKE '%trash%'
                            OR lower(path) LIKE '%deleted%'
                            OR lower(path) LIKE '%bin%'
                            OR path LIKE '%已删除%')
                     LIMIT 1",
                    params![account_id],
                    |r| r.get(0),
                )
                .optional()?,
        };
        return Ok(resolved.unwrap_or_else(|| "Trash".to_owned()));
    }
    if lower == "inbox" {
        let resolved: Option<String> = tx
            .query_row(
                "SELECT path FROM folders
                 WHERE account_id = ?1 AND (special_use = 'inbox' OR lower(path) = 'inbox')
                 ORDER BY CASE WHEN special_use = 'inbox' THEN 0 ELSE 1 END
                 LIMIT 1",
                params![account_id],
                |r| r.get(0),
            )
            .optional()?;
        return Ok(resolved.unwrap_or_else(|| "INBOX".to_owned()));
    }

    Ok(trimmed.to_owned())
}

#[derive(Default)]
struct CollectedRuleActions {
    marked_read: bool,
    starred: bool,
    target_folder: Option<String>,
    category_changed: Option<MailCategory>,
    needs_reply_changed: Option<bool>,
}

fn fold_rule_actions(
    tx: &rusqlite::Transaction<'_>,
    account_id: &str,
    actions: &[RuleAction],
    current_category: &mut MailCategory,
    current_category_source: &mut String,
    archive_cache: &mut std::collections::HashMap<String, String>,
    acc: &mut CollectedRuleActions,
) -> StoreResult<()> {
    for action in actions {
        match action.kind {
            RuleActionKind::MarkRead => {
                acc.marked_read = true;
            }
            RuleActionKind::Star => {
                acc.starred = true;
            }
            RuleActionKind::Archive => {
                let archive_path =
                    resolve_archive_folder_for_account(tx, account_id, archive_cache)?;
                acc.target_folder = Some(archive_path);
            }
            RuleActionKind::MoveToFolder => {
                if let Some(folder) = action
                    .value
                    .as_deref()
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                {
                    let resolved =
                        resolve_move_target_for_account(tx, account_id, folder, archive_cache)?;
                    acc.target_folder = Some(resolved);
                }
            }
            RuleActionKind::SetCategory => {
                if let Some(cat) = action.value.as_deref().and_then(MailCategory::parse_loose)
                    && !current_category_source.eq_ignore_ascii_case("manual")
                {
                    *current_category = cat;
                    *current_category_source = "user_rule".to_owned();
                    acc.category_changed = Some(cat);
                }
            }
            RuleActionKind::MarkNeedsReply => {
                if let Some(flag) = action.value.as_deref().and_then(parse_rule_bool) {
                    acc.needs_reply_changed = Some(flag);
                }
            }
        }
    }
    Ok(())
}

fn apply_collected_actions_in_tx(
    tx: &rusqlite::Transaction<'_>,
    summary: &MessageSummary,
    acc: &CollectedRuleActions,
) -> StoreResult<Option<FolderPath>> {
    let msg_id = summary.id.as_str();
    let account_id = summary.account_id.as_str();
    let sibling_mid = summary
        .message_id_header
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty());

    if acc.marked_read {
        tx.execute(
            "UPDATE messages SET is_read = 1 WHERE id = ?1",
            params![msg_id],
        )?;
        if let Some(hdr) = sibling_mid {
            tx.execute(
                "UPDATE messages SET is_read = 1 WHERE account_id = ?1 AND message_id_header = ?2",
                params![account_id, hdr],
            )?;
        }
    }

    if acc.starred {
        tx.execute(
            "UPDATE messages SET is_starred = 1 WHERE id = ?1",
            params![msg_id],
        )?;
        if let Some(hdr) = sibling_mid {
            tx.execute(
                "UPDATE messages SET is_starred = 1 WHERE account_id = ?1 AND message_id_header = ?2",
                params![account_id, hdr],
            )?;
        }
    }

    if let Some(cat) = acc.category_changed {
        tx.execute(
            "UPDATE messages
             SET mail_category = ?2, category_source = 'user_rule'
             WHERE id = ?1 AND (category_source IS NULL OR category_source != 'manual')",
            params![msg_id, cat.as_str()],
        )?;
        if let Some(hdr) = sibling_mid {
            tx.execute(
                "UPDATE messages
                 SET mail_category = ?3, category_source = 'user_rule'
                 WHERE account_id = ?1 AND message_id_header = ?2
                   AND (category_source IS NULL OR category_source != 'manual')",
                params![account_id, hdr, cat.as_str()],
            )?;
        }
    }

    if let Some(nr) = acc.needs_reply_changed {
        tx.execute(
            "UPDATE messages SET needs_reply = ?2 WHERE id = ?1",
            params![msg_id, i32::from(nr)],
        )?;
        if let Some(hdr) = sibling_mid {
            tx.execute(
                "UPDATE messages SET needs_reply = ?3 WHERE account_id = ?1 AND message_id_header = ?2",
                params![account_id, hdr, i32::from(nr)],
            )?;
        }
    }

    let mut moved_to_folder = None;
    if let Some(dest) = acc.target_folder.as_deref()
        && !dest.eq_ignore_ascii_case(summary.folder_path.as_str())
    {
        let keep_needs_reply = acc.needs_reply_changed.is_some();
        let is_true_duplicate = match sibling_mid {
            Some(hdr) => {
                tx.query_row(
                    "SELECT EXISTS(
                        SELECT 1 FROM messages
                        WHERE account_id = ?1 AND folder_path = ?2 AND message_id_header = ?3 AND id != ?4
                    )",
                    params![account_id, dest, hdr, msg_id],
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
                params![msg_id],
            )?;
            tx.execute("DELETE FROM messages WHERE id = ?1", params![msg_id])?;
        } else {
            let uid_collision: bool = tx
                .query_row(
                    "SELECT EXISTS(
                        SELECT 1 FROM messages
                        WHERE account_id = ?1 AND folder_path = ?2 AND uid = ?3 AND id != ?4
                    )",
                    params![account_id, dest, summary.uid.0, msg_id],
                    |r| r.get::<_, i32>(0),
                )
                .unwrap_or(0)
                != 0;

            if uid_collision {
                let max_uid: u32 = tx
                    .query_row(
                        "SELECT COALESCE(MAX(uid), 0) FROM messages
                         WHERE account_id = ?1 AND folder_path = ?2",
                        params![account_id, dest],
                        |r| r.get(0),
                    )
                    .unwrap_or(0);
                let new_uid = max_uid.max(0x7000_0000).saturating_add(1);
                if keep_needs_reply {
                    tx.execute(
                        "UPDATE messages
                         SET folder_path = ?2, uid = ?3, snooze_until_ts = NULL
                         WHERE id = ?1",
                        params![msg_id, dest, new_uid],
                    )?;
                } else {
                    tx.execute(
                        "UPDATE messages
                         SET folder_path = ?2, uid = ?3, snooze_until_ts = NULL, needs_reply = 0
                         WHERE id = ?1",
                        params![msg_id, dest, new_uid],
                    )?;
                }
            } else if keep_needs_reply {
                tx.execute(
                    "UPDATE messages
                     SET folder_path = ?2, snooze_until_ts = NULL
                     WHERE id = ?1",
                    params![msg_id, dest],
                )?;
            } else {
                tx.execute(
                    "UPDATE messages
                     SET folder_path = ?2, snooze_until_ts = NULL, needs_reply = 0
                     WHERE id = ?1",
                    params![msg_id, dest],
                )?;
            }
        }
        moved_to_folder = Some(FolderPath::new(dest));
    }

    Ok(moved_to_folder)
}

pub fn apply_mail_rule_to_existing(
    conn: &mut Connection,
    rule_id: &str,
    now_ts: i64,
) -> StoreResult<RuleRunResult> {
    let rule = get_mail_rule(conn, rule_id)?;
    validate_rule(&rule).map_err(StoreError::InvalidState)?;
    let candidates = load_inbox_rule_candidates(conn, rule.account_id.as_ref())?;

    let tx = conn.transaction()?;
    let mut archive_cache: std::collections::HashMap<String, String> =
        std::collections::HashMap::new();
    let mut result = RuleRunResult::default();
    let mut seen_accounts: std::collections::HashSet<AccountId> = std::collections::HashSet::new();

    for candidate in candidates {
        if !eval_rule_against_candidate(&rule, &candidate) {
            continue;
        }
        let mut current_category = candidate.summary.category;
        let mut current_source = candidate.summary.category_source.clone();
        let mut acc = CollectedRuleActions::default();
        fold_rule_actions(
            &tx,
            candidate.summary.account_id.as_str(),
            &rule.actions,
            &mut current_category,
            &mut current_source,
            &mut archive_cache,
            &mut acc,
        )?;
        let moved_to_folder = apply_collected_actions_in_tx(&tx, &candidate.summary, &acc)?;

        result.matched_count += 1;
        result
            .affected_message_ids
            .push(candidate.summary.id.clone());
        if seen_accounts.insert(candidate.summary.account_id.clone()) {
            result
                .affected_account_ids
                .push(candidate.summary.account_id.clone());
        }
        result.affected_messages.push(RuleAffectedMessage {
            message_id: candidate.summary.id,
            account_id: candidate.summary.account_id,
            original_folder: candidate.summary.folder_path,
            uid: candidate.summary.uid,
            marked_read: acc.marked_read,
            starred: acc.starred,
            moved_to_folder,
            category_changed: acc.category_changed,
        });
    }

    if result.matched_count > 0 {
        tx.execute(
            "UPDATE mail_rules
             SET hit_count = hit_count + ?2, last_hit_ts = ?3
             WHERE id = ?1",
            params![&rule.id, result.matched_count as i64, now_ts],
        )?;
    }

    tx.commit()?;
    Ok(result)
}

pub fn apply_enabled_rules_to_message(
    conn: &mut Connection,
    message_id: &MessageId,
    now_ts: i64,
) -> StoreResult<RuleApplyMessageResult> {
    let tx = conn.transaction()?;

    let candidate: RuleCandidateRow = tx
        .query_row(
            "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
                    m.from_name, m.from_addr, m.to_json, m.date_ts, m.snippet, m.is_read, m.is_starred, m.is_draft,
                    m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service,
                    m.mail_category, m.category_source, m.list_unsubscribe_url, m.list_unsubscribe_mailto, m.list_unsubscribe_post,
                    EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(m.from_addr)) AND sp.is_vip = 1) AS is_vip,
                    m.is_pinned,
                    COALESCE(b.text_body, '')
             FROM messages m
             LEFT JOIN message_bodies b
               ON b.account_id = m.account_id
              AND b.message_id_key = COALESCE(NULLIF(trim(m.message_id_header), ''), m.id)
             WHERE m.id = ?1",
            params![message_id.as_str()],
            |r| {
                let summary = map_message_summary(r)?;
                let text_body: String = r.get(28)?;
                Ok(RuleCandidateRow { summary, text_body })
            },
        )
        .optional()?
        .ok_or_else(|| StoreError::NotFound(format!("message '{message_id}'")))?;

    if candidate.summary.is_draft {
        tx.commit()?;
        return Ok(RuleApplyMessageResult::default());
    }

    let enabled_rules: Vec<MailRule> = {
        let mut stmt = tx.prepare(
            "SELECT id, name, enabled, account_id, match_mode, conditions_json, actions_json,
                    stop_processing, priority, hit_count, last_hit_ts, created_at_ts, updated_at_ts
             FROM mail_rules
             WHERE enabled = 1
             ORDER BY priority ASC, created_at_ts ASC, id ASC",
        )?;
        let rows = stmt.query_map([], map_mail_rule)?;
        let mut out = Vec::new();
        for r in rows {
            out.push(r?);
        }
        out
    };

    if enabled_rules.is_empty() {
        tx.commit()?;
        return Ok(RuleApplyMessageResult::default());
    }

    let to_addrs: Vec<String> = candidate
        .summary
        .to
        .iter()
        .map(|addr| addr.address.clone())
        .collect();
    let has_unsubscribe = candidate.summary.unsubscribe_url.is_some()
        || candidate.summary.unsubscribe_mailto.is_some();

    let mut current_category = candidate.summary.category;
    let mut current_source = candidate.summary.category_source.clone();
    let mut archive_cache: std::collections::HashMap<String, String> =
        std::collections::HashMap::new();
    let mut acc = CollectedRuleActions::default();
    let mut matched_rule_ids = Vec::new();

    for rule in &enabled_rules {
        let eval_input = RuleEvalInput {
            account_id: candidate.summary.account_id.as_str(),
            from_addr: &candidate.summary.from.address,
            from_name: candidate.summary.from.name.as_deref(),
            to_addrs: &to_addrs,
            subject: &candidate.summary.subject,
            snippet: &candidate.summary.snippet,
            text_body: &candidate.text_body,
            has_attachments: candidate.summary.has_attachments,
            category: current_category,
            has_unsubscribe,
        };
        if !evaluate_rule(rule, &eval_input) {
            continue;
        }
        matched_rule_ids.push(rule.id.clone());
        fold_rule_actions(
            &tx,
            candidate.summary.account_id.as_str(),
            &rule.actions,
            &mut current_category,
            &mut current_source,
            &mut archive_cache,
            &mut acc,
        )?;
        if rule.stop_processing {
            break;
        }
    }

    let target_folder = if !matched_rule_ids.is_empty() {
        let moved = apply_collected_actions_in_tx(&tx, &candidate.summary, &acc)?;
        for rid in &matched_rule_ids {
            tx.execute(
                "UPDATE mail_rules SET hit_count = hit_count + 1, last_hit_ts = ?2 WHERE id = ?1",
                params![rid, now_ts],
            )?;
        }
        moved
    } else {
        None
    };

    tx.commit()?;

    Ok(RuleApplyMessageResult {
        matched_rule_ids,
        marked_read: acc.marked_read,
        starred: acc.starred,
        archived_or_moved: target_folder.is_some(),
        target_folder,
        category_changed: acc.category_changed,
        needs_reply_changed: acc.needs_reply_changed,
    })
}

pub fn get_message_summary(
    conn: &mut Connection,
    message_id: &MessageId,
) -> StoreResult<MessageSummary> {
    let mut summary = conn
        .query_row(
            "SELECT id, account_id, folder_path, uid, message_id_header, thread_id, subject,
                    from_name, from_addr, to_json, date_ts, snippet, is_read, is_starred, is_draft,
                    has_attachments, needs_reply, snooze_until_ts, follow_up_at_ts, otp_code, otp_service,
                    mail_category, category_source, list_unsubscribe_url, list_unsubscribe_mailto, list_unsubscribe_post,
                    EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(from_addr)) AND sp.is_vip = 1) AS is_vip,
                    is_pinned
             FROM messages WHERE id = ?1",
            params![message_id.as_str()],
            map_message_summary,
        )
        .optional()?
        .ok_or_else(|| StoreError::NotFound(format!("message '{message_id}'")))?;
    hydrate_message_labels(conn, std::slice::from_mut(&mut summary))?;
    hydrate_muted_threads(conn, std::slice::from_mut(&mut summary))?;
    Ok(summary)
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
    let unsubscribe_one_click = unsubscribe_url.is_some() && r.get::<_, i32>(25).unwrap_or(0) != 0;
    let is_vip = r.get::<_, i32>(26).unwrap_or(0) != 0;
    let is_pinned = r.get::<_, i32>(27).unwrap_or(0) != 0;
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
        is_vip,
        is_pinned,
        is_muted: false,
        labels: Vec::new(),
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

fn map_saved_search(r: &Row<'_>) -> rusqlite::Result<SavedSearch> {
    Ok(SavedSearch {
        id: r.get(0)?,
        name: r.get(1)?,
        query: r.get(2)?,
        icon: r.get(3)?,
        color: r.get(4)?,
        position: r.get(5)?,
        created_at_ts: r.get(6)?,
        updated_at_ts: r.get(7)?,
    })
}

fn normalize_saved_search_color(raw: &str) -> String {
    match raw.trim().to_ascii_lowercase().as_str() {
        "blue" => "blue".to_owned(),
        "indigo" => "indigo".to_owned(),
        "purple" => "purple".to_owned(),
        "amber" => "amber".to_owned(),
        "green" => "green".to_owned(),
        "teal" => "teal".to_owned(),
        _ => "indigo".to_owned(),
    }
}

pub fn list_saved_searches(conn: &mut Connection) -> StoreResult<Vec<SavedSearch>> {
    let mut stmt = conn.prepare(
        "SELECT id, name, query, icon, color, position, created_at_ts, updated_at_ts
         FROM saved_searches
         ORDER BY position ASC, created_at_ts ASC, id ASC",
    )?;
    let rows = stmt.query_map([], map_saved_search)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn upsert_saved_search(
    conn: &mut Connection,
    saved_search: &SavedSearch,
    now_ts: i64,
) -> StoreResult<SavedSearch> {
    let name = saved_search.name.trim();
    if name.is_empty() {
        return Err(StoreError::InvalidState(
            "saved search name cannot be empty".to_owned(),
        ));
    }
    if name.chars().count() > 60 {
        return Err(StoreError::InvalidState(
            "saved search name must be at most 60 characters".to_owned(),
        ));
    }
    let query = saved_search.query.trim();
    if query.is_empty() {
        return Err(StoreError::InvalidState(
            "saved search query cannot be empty".to_owned(),
        ));
    }

    let id = {
        let trimmed = saved_search.id.trim();
        if trimmed.is_empty() {
            uuid::Uuid::new_v4().to_string()
        } else {
            trimmed.to_owned()
        }
    };

    let icon = {
        let trimmed = saved_search.icon.trim();
        if trimmed.is_empty() {
            "bookmark.fill".to_owned()
        } else {
            trimmed.to_owned()
        }
    };
    let color = normalize_saved_search_color(&saved_search.color);

    let existing_created: Option<i64> = conn
        .query_row(
            "SELECT created_at_ts FROM saved_searches WHERE id = ?1",
            params![&id],
            |r| r.get(0),
        )
        .optional()?;

    let created_at_ts = existing_created.unwrap_or(if saved_search.created_at_ts > 0 {
        saved_search.created_at_ts
    } else {
        now_ts
    });

    conn.execute(
        "INSERT INTO saved_searches (
            id, name, query, icon, color, position, created_at_ts, updated_at_ts
         ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)
         ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            query = excluded.query,
            icon = excluded.icon,
            color = excluded.color,
            position = excluded.position,
            updated_at_ts = excluded.updated_at_ts",
        params![
            &id,
            name,
            query,
            &icon,
            &color,
            saved_search.position,
            created_at_ts,
            now_ts,
        ],
    )?;

    Ok(SavedSearch {
        id,
        name: name.to_owned(),
        query: query.to_owned(),
        icon,
        color,
        position: saved_search.position,
        created_at_ts,
        updated_at_ts: now_ts,
    })
}

pub fn delete_saved_search(conn: &mut Connection, id: &str) -> StoreResult<bool> {
    let trimmed = id.trim();
    if trimmed.is_empty() {
        return Ok(false);
    }
    let affected = conn.execute("DELETE FROM saved_searches WHERE id = ?1", params![trimmed])?;
    Ok(affected > 0)
}

pub fn hydrate_message_labels(
    conn: &Connection,
    summaries: &mut [MessageSummary],
) -> StoreResult<()> {
    if summaries.is_empty() {
        return Ok(());
    }

    let mut unique_ids: Vec<String> = Vec::with_capacity(summaries.len());
    let mut seen: std::collections::HashSet<&str> = std::collections::HashSet::new();
    for s in summaries.iter() {
        if seen.insert(s.id.as_str()) {
            unique_ids.push(s.id.0.clone());
        }
    }

    let mut by_message: std::collections::HashMap<String, Vec<MailLabel>> =
        std::collections::HashMap::new();

    for chunk in unique_ids.chunks(500) {
        let placeholders = (1..=chunk.len())
            .map(|i| format!("?{i}"))
            .collect::<Vec<_>>()
            .join(", ");
        let sql = format!(
            "SELECT ml.message_id, l.id, l.name, l.color, l.position, l.created_at_ts, l.updated_at_ts
             FROM message_labels ml
             JOIN labels l ON l.id = ml.label_id
             WHERE ml.message_id IN ({placeholders})
             ORDER BY l.position ASC, unicode_lower(l.name) ASC, l.id ASC"
        );
        let mut stmt = conn.prepare(&sql)?;
        let rows = stmt.query_map(rusqlite::params_from_iter(chunk.iter()), |r| {
            let msg_id: String = r.get(0)?;
            let label = MailLabel {
                id: r.get(1)?,
                name: r.get(2)?,
                color: r.get(3)?,
                position: r.get(4)?,
                message_count: 0,
                created_at_ts: r.get(5)?,
                updated_at_ts: r.get(6)?,
            };
            Ok((msg_id, label))
        })?;
        for row in rows {
            let (msg_id, label) = row?;
            by_message.entry(msg_id).or_default().push(label);
        }
    }

    for s in summaries.iter_mut() {
        if let Some(labels) = by_message.get(s.id.as_str()) {
            s.labels = labels.clone();
        } else {
            s.labels.clear();
        }
    }
    Ok(())
}

pub fn hydrate_muted_threads(
    conn: &Connection,
    summaries: &mut [MessageSummary],
) -> StoreResult<()> {
    if summaries.is_empty() {
        return Ok(());
    }

    let mut unique_threads: Vec<String> = Vec::with_capacity(summaries.len());
    let mut seen: std::collections::HashSet<&str> = std::collections::HashSet::new();
    for s in summaries.iter() {
        if !s.thread_id.is_empty() && seen.insert(s.thread_id.as_str()) {
            unique_threads.push(s.thread_id.clone());
        }
    }

    let mut muted_set: std::collections::HashSet<String> = std::collections::HashSet::new();
    for chunk in unique_threads.chunks(500) {
        let placeholders = (1..=chunk.len())
            .map(|i| format!("?{i}"))
            .collect::<Vec<_>>()
            .join(", ");
        let sql =
            format!("SELECT thread_id FROM muted_threads WHERE thread_id IN ({placeholders})");
        let mut stmt = conn.prepare(&sql)?;
        let rows = stmt.query_map(rusqlite::params_from_iter(chunk.iter()), |r| {
            r.get::<_, String>(0)
        })?;
        for row in rows {
            muted_set.insert(row?);
        }
    }

    for s in summaries.iter_mut() {
        s.is_muted = muted_set.contains(s.thread_id.as_str());
    }
    Ok(())
}

pub fn set_thread_muted(
    conn: &mut Connection,
    thread_id: &str,
    muted: bool,
    now_ts: i64,
) -> StoreResult<bool> {
    let trimmed = thread_id.trim();
    if trimmed.is_empty() {
        return Err(StoreError::InvalidState(
            "thread_id cannot be empty".to_owned(),
        ));
    }
    if muted {
        let tx = conn.transaction()?;
        tx.execute(
            "INSERT OR REPLACE INTO muted_threads (thread_id, muted_at_ts) VALUES (?1, ?2)",
            params![trimmed, now_ts],
        )?;
        tx.execute(
            "UPDATE messages SET is_read = 1, needs_reply = 0 WHERE thread_id = ?1 AND (is_read = 0 OR needs_reply = 1)",
            params![trimmed],
        )?;
        tx.commit()?;
        Ok(true)
    } else {
        conn.execute(
            "DELETE FROM muted_threads WHERE thread_id = ?1",
            params![trimmed],
        )?;
        Ok(false)
    }
}

pub fn is_thread_muted(conn: &mut Connection, thread_id: &str) -> StoreResult<bool> {
    let trimmed = thread_id.trim();
    if trimmed.is_empty() {
        return Ok(false);
    }
    let muted: bool = conn.query_row(
        "SELECT EXISTS (SELECT 1 FROM muted_threads WHERE thread_id = ?1)",
        params![trimmed],
        |r| Ok(r.get::<_, i32>(0)? != 0),
    )?;
    Ok(muted)
}

pub fn list_muted_threads(conn: &mut Connection) -> StoreResult<Vec<String>> {
    let mut stmt = conn
        .prepare("SELECT thread_id FROM muted_threads ORDER BY muted_at_ts DESC, thread_id ASC")?;
    let rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn list_labels(conn: &mut Connection) -> StoreResult<Vec<MailLabel>> {
    let mut stmt = conn.prepare(
        "SELECT l.id, l.name, l.color, l.position,
                COUNT(m.id) AS message_count,
                l.created_at_ts, l.updated_at_ts
         FROM labels l
         LEFT JOIN message_labels ml ON ml.label_id = l.id
         LEFT JOIN messages m
           ON m.id = ml.message_id
          AND lower(m.folder_path) NOT LIKE '%trash%'
          AND lower(m.folder_path) NOT LIKE '%deleted%'
          AND lower(m.folder_path) NOT LIKE '%bin%'
          AND m.folder_path NOT LIKE '%已删除%'
          AND m.folder_path NOT LIKE '%废纸篓%'
          AND NOT EXISTS (
              SELECT 1 FROM folders f
              WHERE f.account_id = m.account_id
                AND f.path = m.folder_path
                AND f.special_use = 'trash'
          )
         GROUP BY l.id
         ORDER BY l.position ASC, unicode_lower(l.name) ASC, l.id ASC",
    )?;
    let rows = stmt.query_map([], |r| {
        Ok(MailLabel {
            id: r.get(0)?,
            name: r.get(1)?,
            color: r.get(2)?,
            position: r.get(3)?,
            message_count: r.get::<_, i64>(4)?.max(0) as u64,
            created_at_ts: r.get(5)?,
            updated_at_ts: r.get(6)?,
        })
    })?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn upsert_label(
    conn: &mut Connection,
    label: &MailLabel,
    now_ts: i64,
) -> StoreResult<MailLabel> {
    let mut normalized = normalize_label(label.clone()).map_err(StoreError::InvalidState)?;
    if normalized.id.is_empty() {
        normalized.id = uuid::Uuid::new_v4().to_string();
    }

    let normalized_name_lower = normalized.name.to_lowercase();
    let has_duplicate = {
        let mut dup_stmt = conn.prepare("SELECT name FROM labels WHERE id != ?1")?;
        let mut rows = dup_stmt.query(params![&normalized.id])?;
        let mut found = false;
        while let Some(row) = rows.next()? {
            let existing_name: String = row.get(0)?;
            if existing_name.to_lowercase() == normalized_name_lower {
                found = true;
                break;
            }
        }
        found
    };
    if has_duplicate {
        return Err(StoreError::InvalidState(format!(
            "label '{}' already exists",
            normalized.name
        )));
    }

    let existing_created: Option<i64> = conn
        .query_row(
            "SELECT created_at_ts FROM labels WHERE id = ?1",
            params![&normalized.id],
            |r| r.get(0),
        )
        .optional()?;

    let created_at_ts = existing_created.unwrap_or(if normalized.created_at_ts > 0 {
        normalized.created_at_ts
    } else {
        now_ts
    });

    conn.execute(
        "INSERT INTO labels (
            id, name, color, position, created_at_ts, updated_at_ts
         ) VALUES (?1, ?2, ?3, ?4, ?5, ?6)
         ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            color = excluded.color,
            position = excluded.position,
            updated_at_ts = excluded.updated_at_ts",
        params![
            &normalized.id,
            &normalized.name,
            &normalized.color,
            normalized.position,
            created_at_ts,
            now_ts,
        ],
    )?;

    let message_count: i64 = conn.query_row(
        "SELECT COUNT(*)
         FROM message_labels ml
         INNER JOIN messages m ON m.id = ml.message_id
         WHERE ml.label_id = ?1
           AND lower(m.folder_path) NOT LIKE '%trash%'
           AND lower(m.folder_path) NOT LIKE '%deleted%'
           AND lower(m.folder_path) NOT LIKE '%bin%'
           AND m.folder_path NOT LIKE '%已删除%'
           AND m.folder_path NOT LIKE '%废纸篓%'
           AND NOT EXISTS (
               SELECT 1 FROM folders f
               WHERE f.account_id = m.account_id
                 AND f.path = m.folder_path
                 AND f.special_use = 'trash'
           )",
        params![&normalized.id],
        |r| r.get(0),
    )?;

    Ok(MailLabel {
        id: normalized.id,
        name: normalized.name,
        color: normalized.color,
        position: normalized.position,
        message_count: message_count.max(0) as u64,
        created_at_ts,
        updated_at_ts: now_ts,
    })
}

pub fn delete_label(conn: &mut Connection, id: &str) -> StoreResult<bool> {
    let trimmed = id.trim();
    if trimmed.is_empty() {
        return Ok(false);
    }
    let affected = conn.execute("DELETE FROM labels WHERE id = ?1", params![trimmed])?;
    Ok(affected > 0)
}

pub fn ensure_label_by_name(
    conn: &mut Connection,
    name: &str,
    now_ts: i64,
) -> StoreResult<MailLabel> {
    let validated = plume_core::validate_label_name(name).map_err(StoreError::InvalidState)?;
    let target_lower = validated.to_lowercase();
    for existing in list_labels(conn)? {
        if existing.name.to_lowercase() == target_lower {
            return Ok(existing);
        }
    }

    // Deterministic FNV-1a color selection from LABEL_PRESET_COLORS.
    let mut hash: u64 = 0xcbf29ce484222325;
    for b in target_lower.as_bytes() {
        hash ^= u64::from(*b);
        hash = hash.wrapping_mul(0x100000001b3);
    }
    let colors = plume_core::LABEL_PRESET_COLORS;
    let color = colors[(hash as usize) % colors.len()];

    upsert_label(
        conn,
        &MailLabel {
            id: String::new(),
            name: validated,
            color: color.to_owned(),
            position: 0,
            message_count: 0,
            created_at_ts: now_ts,
            updated_at_ts: now_ts,
        },
        now_ts,
    )
}

pub fn set_message_labels(
    conn: &mut Connection,
    message_id: &MessageId,
    label_ids: &[String],
    now_ts: i64,
) -> StoreResult<Vec<MailLabel>> {
    let exists: Option<i32> = conn
        .query_row(
            "SELECT 1 FROM messages WHERE id = ?1",
            params![message_id.as_str()],
            |r| r.get(0),
        )
        .optional()?;
    if exists.is_none() {
        return Err(StoreError::NotFound(format!("message '{message_id}'")));
    }

    let tx = conn.transaction()?;
    let mut valid_label_ids = Vec::new();
    let mut seen = std::collections::HashSet::new();
    for raw in label_ids {
        let trimmed = raw.trim();
        if trimmed.is_empty() || !seen.insert(trimmed.to_owned()) {
            continue;
        }
        let label_exists: Option<i32> = tx
            .query_row(
                "SELECT 1 FROM labels WHERE id = ?1",
                params![trimmed],
                |r| r.get(0),
            )
            .optional()?;
        if label_exists.is_some() {
            valid_label_ids.push(trimmed.to_owned());
        }
    }

    tx.execute(
        "DELETE FROM message_labels WHERE message_id = ?1",
        params![message_id.as_str()],
    )?;
    for label_id in &valid_label_ids {
        tx.execute(
            "INSERT OR IGNORE INTO message_labels (message_id, label_id, created_at_ts)
             VALUES (?1, ?2, ?3)",
            params![message_id.as_str(), label_id, now_ts],
        )?;
    }
    tx.commit()?;

    let mut stmt = conn.prepare(
        "SELECT l.id, l.name, l.color, l.position, l.created_at_ts, l.updated_at_ts
         FROM message_labels ml
         JOIN labels l ON l.id = ml.label_id
         WHERE ml.message_id = ?1
         ORDER BY l.position ASC, unicode_lower(l.name) ASC, l.id ASC",
    )?;
    let rows = stmt.query_map(params![message_id.as_str()], |r| {
        Ok(MailLabel {
            id: r.get(0)?,
            name: r.get(1)?,
            color: r.get(2)?,
            position: r.get(3)?,
            message_count: 0,
            created_at_ts: r.get(4)?,
            updated_at_ts: r.get(5)?,
        })
    })?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn batch_set_message_labels(
    conn: &mut Connection,
    message_ids: &[MessageId],
    add_label_ids: &[String],
    remove_label_ids: &[String],
    now_ts: i64,
) -> StoreResult<usize> {
    if message_ids.is_empty() || (add_label_ids.is_empty() && remove_label_ids.is_empty()) {
        return Ok(0);
    }

    let tx = conn.transaction()?;

    let mut valid_msg_ids = Vec::new();
    let mut seen_msgs = std::collections::HashSet::new();
    for mid in message_ids {
        let trimmed = mid.as_str().trim();
        if trimmed.is_empty() || !seen_msgs.insert(trimmed.to_owned()) {
            continue;
        }
        let exists: Option<i32> = tx
            .query_row(
                "SELECT 1 FROM messages WHERE id = ?1",
                params![trimmed],
                |r| r.get(0),
            )
            .optional()?;
        if exists.is_some() {
            valid_msg_ids.push(trimmed.to_owned());
        }
    }

    let mut valid_add_ids = Vec::new();
    let mut seen_adds = std::collections::HashSet::new();
    for raw in add_label_ids {
        let trimmed = raw.trim();
        if trimmed.is_empty() || !seen_adds.insert(trimmed.to_owned()) {
            continue;
        }
        let exists: Option<i32> = tx
            .query_row(
                "SELECT 1 FROM labels WHERE id = ?1",
                params![trimmed],
                |r| r.get(0),
            )
            .optional()?;
        if exists.is_some() {
            valid_add_ids.push(trimmed.to_owned());
        }
    }

    let mut clean_remove_ids = Vec::new();
    let mut seen_removes = std::collections::HashSet::new();
    for raw in remove_label_ids {
        let trimmed = raw.trim();
        if !trimmed.is_empty() && seen_removes.insert(trimmed.to_owned()) {
            clean_remove_ids.push(trimmed.to_owned());
        }
    }

    let mut affected_messages = std::collections::HashSet::new();
    for msg_id in &valid_msg_ids {
        for lid in &clean_remove_ids {
            let changed = tx.execute(
                "DELETE FROM message_labels WHERE message_id = ?1 AND label_id = ?2",
                params![msg_id, lid],
            )?;
            if changed > 0 {
                affected_messages.insert(msg_id.clone());
            }
        }
        for lid in &valid_add_ids {
            let changed = tx.execute(
                "INSERT OR IGNORE INTO message_labels (message_id, label_id, created_at_ts)
                 VALUES (?1, ?2, ?3)",
                params![msg_id, lid, now_ts],
            )?;
            if changed > 0 {
                affected_messages.insert(msg_id.clone());
            }
        }
    }

    tx.commit()?;
    Ok(affected_messages.len())
}

fn map_reply_template(r: &Row<'_>) -> rusqlite::Result<ReplyTemplate> {
    Ok(ReplyTemplate {
        id: r.get(0)?,
        title: r.get(1)?,
        shortcut: r.get(2)?,
        body: r.get(3)?,
        usage_count: r.get::<_, i64>(4)?.max(0) as u64,
        created_at_ts: r.get(5)?,
        updated_at_ts: r.get(6)?,
    })
}

pub fn list_reply_templates(conn: &mut Connection) -> StoreResult<Vec<ReplyTemplate>> {
    let mut stmt = conn.prepare(
        "SELECT id, title, shortcut, body, usage_count, created_at_ts, updated_at_ts
         FROM reply_templates
         ORDER BY usage_count DESC, updated_at_ts DESC, id ASC",
    )?;
    let rows = stmt.query_map([], map_reply_template)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn upsert_reply_template(
    conn: &mut Connection,
    template: &ReplyTemplate,
    now_ts: i64,
) -> StoreResult<ReplyTemplate> {
    let title = template.title.trim();
    if title.is_empty() {
        return Err(StoreError::InvalidState(
            "reply template title cannot be empty".to_owned(),
        ));
    }
    if title.chars().count() > 80 {
        return Err(StoreError::InvalidState(
            "reply template title must be at most 80 characters".to_owned(),
        ));
    }
    if template.body.trim().is_empty() {
        return Err(StoreError::InvalidState(
            "reply template body cannot be empty".to_owned(),
        ));
    }

    let id = {
        let trimmed = template.id.trim();
        if trimmed.is_empty() {
            uuid::Uuid::new_v4().to_string()
        } else {
            trimmed.to_owned()
        }
    };

    let shortcut = normalize_template_shortcut(&template.shortcut);

    let existing: Option<(u64, i64)> = conn
        .query_row(
            "SELECT usage_count, created_at_ts FROM reply_templates WHERE id = ?1",
            params![&id],
            |r| Ok((r.get::<_, i64>(0)?.max(0) as u64, r.get(1)?)),
        )
        .optional()?;

    let (usage_count, created_at_ts) = match existing {
        Some((prev_usage, prev_created)) => (prev_usage, prev_created),
        None => (
            template.usage_count,
            if template.created_at_ts > 0 {
                template.created_at_ts
            } else {
                now_ts
            },
        ),
    };

    conn.execute(
        "INSERT INTO reply_templates (
            id, title, shortcut, body, usage_count, created_at_ts, updated_at_ts
         ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
         ON CONFLICT(id) DO UPDATE SET
            title = excluded.title,
            shortcut = excluded.shortcut,
            body = excluded.body,
            updated_at_ts = excluded.updated_at_ts",
        params![
            &id,
            title,
            &shortcut,
            &template.body,
            usage_count as i64,
            created_at_ts,
            now_ts,
        ],
    )?;

    Ok(ReplyTemplate {
        id,
        title: title.to_owned(),
        shortcut,
        body: template.body.clone(),
        usage_count,
        created_at_ts,
        updated_at_ts: now_ts,
    })
}

pub fn delete_reply_template(conn: &mut Connection, id: &str) -> StoreResult<bool> {
    let trimmed = id.trim();
    if trimmed.is_empty() {
        return Ok(false);
    }
    let affected = conn.execute(
        "DELETE FROM reply_templates WHERE id = ?1",
        params![trimmed],
    )?;
    Ok(affected > 0)
}

pub fn record_reply_template_use(
    conn: &mut Connection,
    id: &str,
    now_ts: i64,
) -> StoreResult<ReplyTemplate> {
    let trimmed = id.trim();
    if trimmed.is_empty() {
        return Err(StoreError::NotFound("reply template ''".to_owned()));
    }
    let affected = conn.execute(
        "UPDATE reply_templates
         SET usage_count = usage_count + 1, updated_at_ts = ?2
         WHERE id = ?1",
        params![trimmed, now_ts],
    )?;
    if affected == 0 {
        return Err(StoreError::NotFound(format!("reply template '{trimmed}'")));
    }
    conn.query_row(
        "SELECT id, title, shortcut, body, usage_count, created_at_ts, updated_at_ts
         FROM reply_templates
         WHERE id = ?1",
        params![trimmed],
        map_reply_template,
    )
    .map_err(StoreError::from)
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

    const VISIBLE_SENDER_WHERE: &str = "lower(trim(m.from_addr)) = ?1
        AND m.is_draft = 0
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

    let dedup_cte = format!(
        "WITH deduped AS (
             SELECT m.*,
                    ROW_NUMBER() OVER (
                        PARTITION BY m.account_id, COALESCE(NULLIF(trim(m.message_id_header), ''), m.id)
                        ORDER BY CASE WHEN lower(m.folder_path) = 'inbox' THEN 0 ELSE 1 END, m.date_ts DESC, m.id DESC
                    ) AS rn
             FROM messages m
             WHERE {VISIBLE_SENDER_WHERE}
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
    })
}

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

fn row_to_offline_mutation(row: &Row<'_>) -> rusqlite::Result<OfflineMutationItem> {
    let id: String = row.get(0)?;
    let account_id: String = row.get(1)?;
    let message_id: String = row.get(2)?;
    let folder_path: String = row.get(3)?;
    let uid: i64 = row.get(4)?;
    let subject: String = row.get(5)?;
    let kind_raw: String = row.get(6)?;
    let payload_json: String = row.get(7)?;
    let status_raw: String = row.get(8)?;
    let attempts: i64 = row.get(9)?;
    let max_attempts: i64 = row.get(10)?;
    let next_retry_ts: Option<i64> = row.get(11)?;
    let last_error: Option<String> = row.get(12)?;
    let created_at_ts: i64 = row.get(13)?;
    let updated_at_ts: i64 = row.get(14)?;
    let config_json: Option<String> = row.get(15)?;

    let account_display_name = config_json
        .as_deref()
        .and_then(|j| serde_json::from_str::<AccountConfig>(j).ok())
        .map(|cfg| cfg.display_name);

    let payload: OfflineMutationPayload = serde_json::from_str(&payload_json).map_err(|e| {
        rusqlite::Error::FromSqlConversionFailure(7, rusqlite::types::Type::Text, Box::new(e))
    })?;
    let kind = OfflineMutationKind::from_db_str(&kind_raw).unwrap_or_else(|| payload.kind());
    let status =
        OfflineMutationStatus::from_db_str(&status_raw).unwrap_or(OfflineMutationStatus::Pending);

    Ok(OfflineMutationItem {
        id,
        account_id: AccountId::new(account_id),
        account_display_name,
        message_id: MessageId::new(message_id),
        folder_path: FolderPath::new(folder_path),
        uid: MessageUid(uid.max(0) as u32),
        subject,
        kind,
        payload,
        status,
        attempts: attempts.max(0) as u32,
        max_attempts: max_attempts.max(1) as u32,
        next_retry_ts,
        last_error,
        created_at_ts,
        updated_at_ts,
    })
}

const SELECT_OFFLINE_MUTATION_COLS: &str = "
    pm.id, pm.account_id, pm.message_id, pm.folder_path, pm.uid, pm.subject,
    pm.kind, pm.payload_json, pm.status, pm.attempts, pm.max_attempts,
    pm.next_retry_ts, pm.last_error, pm.created_at_ts, pm.updated_at_ts,
    a.config_json
    FROM pending_mutations pm
    LEFT JOIN accounts a ON a.id = pm.account_id
";

pub fn get_offline_mutation(
    conn: &mut Connection,
    id: &str,
) -> StoreResult<Option<OfflineMutationItem>> {
    let sql = format!("SELECT {SELECT_OFFLINE_MUTATION_COLS} WHERE pm.id = ?1");
    let item = conn
        .query_row(&sql, [id], row_to_offline_mutation)
        .optional()?;
    Ok(item)
}

pub fn enqueue_offline_mutation(
    conn: &mut Connection,
    input: &EnqueueOfflineMutationInput,
    now_ts: i64,
) -> StoreResult<Option<OfflineMutationItem>> {
    let tx = conn.transaction()?;
    let kind = input.payload.kind();
    let max_attempts = input
        .max_attempts
        .unwrap_or(OFFLINE_MUTATION_MAX_ATTEMPTS)
        .max(1);
    let desired_status = input.status.unwrap_or(OfflineMutationStatus::Pending);
    let initial_attempts = input.attempts.unwrap_or(0);
    let default_next_retry = match desired_status {
        OfflineMutationStatus::Failed => None,
        OfflineMutationStatus::Pending | OfflineMutationStatus::Retrying => Some(
            input
                .next_retry_ts
                .unwrap_or_else(|| now_ts + next_retry_delay_secs(initial_attempts)),
        ),
    };

    // Delete supersedes earlier non-retrying flag, label, or move mutations on the same message.
    // If an earlier non-retrying MoveMessage was pending, inherit its original remote source folder
    // so the server receives the delete against the folder where the message still actually lives.
    // Never overwrite or delete an in-flight 'retrying' row; let it finish sequentially.
    let mut effective_folder = input.folder_path.as_str().to_owned();
    if kind == OfflineMutationKind::DeleteMessage {
        if let Some(orig_move_folder) = tx
            .query_row(
                "SELECT folder_path
                 FROM pending_mutations
                 WHERE account_id = ?1 AND message_id = ?2 AND kind = 'move_message'
                   AND status != 'retrying'
                 ORDER BY created_at_ts ASC
                 LIMIT 1",
                params![input.account_id.as_str(), input.message_id.as_str()],
                |r| r.get::<_, String>(0),
            )
            .optional()?
        {
            effective_folder = orig_move_folder;
        }
        tx.execute(
            "DELETE FROM pending_mutations
             WHERE account_id = ?1 AND message_id = ?2 AND kind != 'delete_message'
               AND status != 'retrying'",
            params![input.account_id.as_str(), input.message_id.as_str()],
        )?;
    } else if matches!(
        kind,
        OfflineMutationKind::SetFlags | OfflineMutationKind::SetLabels
    ) {
        // If a non-retrying MoveMessage is still pending for this message, the server still
        // holds the message in the move's original remote folder under its pre-move UID.
        // Inherit that original folder so SetFlags/SetLabels replay before MoveMessage.
        if let Some(orig_move_folder) = tx
            .query_row(
                "SELECT folder_path
                 FROM pending_mutations
                 WHERE account_id = ?1 AND message_id = ?2 AND kind = 'move_message'
                   AND status != 'retrying'
                 ORDER BY created_at_ts ASC
                 LIMIT 1",
                params![input.account_id.as_str(), input.message_id.as_str()],
                |r| r.get::<_, String>(0),
            )
            .optional()?
        {
            effective_folder = orig_move_folder;
        }
    }

    // Check for an existing non-retrying row with the same (account_id, message_id, kind) to
    // coalesce. In-flight 'retrying' rows are never overwritten or deleted; a new 'pending' row
    // is inserted instead and held behind the in-flight row until it completes.
    let existing: Option<(String, String, String)> = tx
        .query_row(
            "SELECT id, folder_path, payload_json
             FROM pending_mutations
             WHERE account_id = ?1 AND message_id = ?2 AND kind = ?3
               AND status != 'retrying'
             ORDER BY created_at_ts ASC
             LIMIT 1",
            params![
                input.account_id.as_str(),
                input.message_id.as_str(),
                kind.as_str(),
            ],
            |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)),
        )
        .optional()?;

    let final_id = if let Some((existing_id, existing_folder, existing_payload_json)) = existing {
        let existing_payload: Option<OfflineMutationPayload> =
            serde_json::from_str(&existing_payload_json).ok();
        let (merged_folder, merged_payload) = match (&existing_payload, &input.payload) {
            (
                Some(OfflineMutationPayload::SetFlags {
                    read: er,
                    starred: es,
                }),
                OfflineMutationPayload::SetFlags {
                    read: ir,
                    starred: is_,
                },
            ) => {
                let (read, starred) = coalesce_flag_values(*er, *es, *ir, *is_);
                (
                    effective_folder.clone(),
                    OfflineMutationPayload::SetFlags { read, starred },
                )
            }
            (
                Some(OfflineMutationPayload::SetLabels {
                    message_id_header: emid,
                    added: ea,
                    removed: er,
                }),
                OfflineMutationPayload::SetLabels {
                    message_id_header: imid,
                    added: ia,
                    removed: ir,
                },
            ) => {
                let (added, removed) = coalesce_label_diff(ea, er, ia, ir);
                if added.is_empty() && removed.is_empty() {
                    tx.execute(
                        "DELETE FROM pending_mutations WHERE id = ?1",
                        [&existing_id],
                    )?;
                    tx.commit()?;
                    return Ok(None);
                }
                (
                    effective_folder.clone(),
                    OfflineMutationPayload::SetLabels {
                        message_id_header: imid.clone().or_else(|| emid.clone()),
                        added,
                        removed,
                    },
                )
            }
            (
                Some(OfflineMutationPayload::MoveMessage { .. }),
                OfflineMutationPayload::MoveMessage { to_folder },
            ) => {
                // Moving back to the original remote folder cancels out the pending move.
                if existing_folder == to_folder.as_str() {
                    tx.execute(
                        "DELETE FROM pending_mutations WHERE id = ?1",
                        [&existing_id],
                    )?;
                    tx.commit()?;
                    return Ok(None);
                }
                // Keep the original remote source folder so replay moves from where the server
                // still believes the message lives to the newest destination.
                (
                    existing_folder,
                    OfflineMutationPayload::MoveMessage {
                        to_folder: to_folder.clone(),
                    },
                )
            }
            (
                Some(OfflineMutationPayload::DeleteMessage),
                OfflineMutationPayload::DeleteMessage,
            ) => (existing_folder, OfflineMutationPayload::DeleteMessage),
            _ => (effective_folder.clone(), input.payload.clone()),
        };

        let merged_json = serde_json::to_string(&merged_payload)?;
        tx.execute(
            "UPDATE pending_mutations
             SET folder_path = ?2,
                 uid = ?3,
                 subject = CASE WHEN ?4 != '' THEN ?4 ELSE subject END,
                 payload_json = ?5,
                 status = ?6,
                 attempts = ?7,
                 max_attempts = ?8,
                 next_retry_ts = ?9,
                 last_error = ?10,
                 updated_at_ts = MAX(updated_at_ts + 1, ?11)
             WHERE id = ?1",
            params![
                existing_id,
                merged_folder,
                i64::from(input.uid.0),
                input.subject,
                merged_json,
                desired_status.as_str(),
                i64::from(initial_attempts),
                i64::from(max_attempts),
                default_next_retry,
                input.last_error.as_deref(),
                now_ts,
            ],
        )?;
        existing_id
    } else {
        let is_noop = match &input.payload {
            OfflineMutationPayload::SetLabels { added, removed, .. } => {
                added.is_empty() && removed.is_empty()
            }
            OfflineMutationPayload::SetFlags { read, starred } => {
                read.is_none() && starred.is_none()
            }
            _ => false,
        };
        if is_noop {
            tx.commit()?;
            return Ok(None);
        }

        let new_id = input
            .id
            .clone()
            .unwrap_or_else(|| uuid::Uuid::new_v4().to_string());
        let payload_json = serde_json::to_string(&input.payload)?;
        tx.execute(
            "INSERT INTO pending_mutations (
                id, account_id, message_id, folder_path, uid, subject,
                kind, payload_json, status, attempts, max_attempts,
                next_retry_ts, last_error, created_at_ts, updated_at_ts
             ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?14)",
            params![
                new_id,
                input.account_id.as_str(),
                input.message_id.as_str(),
                effective_folder,
                i64::from(input.uid.0),
                input.subject,
                kind.as_str(),
                payload_json,
                desired_status.as_str(),
                i64::from(initial_attempts),
                i64::from(max_attempts),
                default_next_retry,
                input.last_error.as_deref(),
                now_ts,
            ],
        )?;
        new_id
    };

    tx.commit()?;
    get_offline_mutation(conn, &final_id)
}

pub fn list_offline_mutations(conn: &mut Connection) -> StoreResult<OfflineQueueSnapshot> {
    let sql = format!(
        "SELECT {SELECT_OFFLINE_MUTATION_COLS}
         ORDER BY
            CASE pm.status
                WHEN 'failed' THEN 0
                WHEN 'retrying' THEN 1
                ELSE 2
            END ASC,
            pm.created_at_ts ASC"
    );
    let mut stmt = conn.prepare(&sql)?;
    let items = stmt
        .query_map([], row_to_offline_mutation)?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    Ok(OfflineQueueSnapshot::from_items(items))
}

pub fn list_due_offline_mutations(
    conn: &mut Connection,
    now_ts: i64,
    limit: usize,
) -> StoreResult<Vec<OfflineMutationItem>> {
    let sql = format!(
        "SELECT {SELECT_OFFLINE_MUTATION_COLS}
         WHERE pm.status = 'pending'
           AND (pm.next_retry_ts IS NULL OR pm.next_retry_ts <= ?1)
           AND NOT EXISTS (
               SELECT 1 FROM pending_mutations r
               WHERE r.account_id = pm.account_id
                 AND r.message_id = pm.message_id
                 AND r.status = 'retrying'
           )
         ORDER BY
            CASE pm.kind
                WHEN 'set_flags' THEN 0
                WHEN 'set_labels' THEN 1
                WHEN 'move_message' THEN 2
                WHEN 'delete_message' THEN 3
                ELSE 4
            END ASC,
            pm.created_at_ts ASC
         LIMIT ?2"
    );
    let mut stmt = conn.prepare(&sql)?;
    let items = stmt
        .query_map(
            params![now_ts, limit.max(1) as i64],
            row_to_offline_mutation,
        )?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    Ok(items)
}

pub fn mark_offline_mutation_retrying(
    conn: &mut Connection,
    id: &str,
    now_ts: i64,
) -> StoreResult<Option<OfflineMutationItem>> {
    let changed = conn.execute(
        "UPDATE pending_mutations
         SET status = 'retrying', updated_at_ts = MAX(updated_at_ts + 1, ?2)
         WHERE id = ?1
           AND status = 'pending'
           AND NOT EXISTS (
               SELECT 1 FROM pending_mutations r
               WHERE r.account_id = pending_mutations.account_id
                 AND r.message_id = pending_mutations.message_id
                 AND r.status = 'retrying'
                 AND r.id != pending_mutations.id
           )",
        params![id, now_ts],
    )?;
    if changed == 0 {
        return Ok(None);
    }
    get_offline_mutation(conn, id)
}

pub fn requeue_stale_retrying_mutations(
    conn: &mut Connection,
    stale_before_ts: Option<i64>,
    now_ts: i64,
) -> StoreResult<usize> {
    let changed = if let Some(cutoff) = stale_before_ts {
        conn.execute(
            "UPDATE pending_mutations
             SET status = 'pending',
                 next_retry_ts = ?1,
                 updated_at_ts = MAX(updated_at_ts + 1, ?1)
             WHERE status = 'retrying' AND updated_at_ts <= ?2",
            params![now_ts, cutoff],
        )?
    } else {
        conn.execute(
            "UPDATE pending_mutations
             SET status = 'pending',
                 next_retry_ts = ?1,
                 updated_at_ts = MAX(updated_at_ts + 1, ?1)
             WHERE status = 'retrying'",
            params![now_ts],
        )?
    };
    Ok(changed)
}

pub fn complete_offline_mutation(
    conn: &mut Connection,
    id: &str,
    expected_updated_at_ts: Option<i64>,
) -> StoreResult<bool> {
    if let Some(expected_ts) = expected_updated_at_ts {
        let changed = conn.execute(
            "DELETE FROM pending_mutations
             WHERE id = ?1 AND status = 'retrying' AND updated_at_ts = ?2",
            params![id, expected_ts],
        )?;
        if changed > 0 {
            return Ok(true);
        }
        // Row was either already removed or coalesced during replay. If it somehow remained
        // in 'retrying' with a different updated_at_ts, return it to 'pending' so the newer
        // mutation is replayed.
        conn.execute(
            "UPDATE pending_mutations
             SET status = 'pending',
                 next_retry_ts = updated_at_ts
             WHERE id = ?1 AND status = 'retrying'",
            [id],
        )?;
        Ok(false)
    } else {
        let changed = conn.execute("DELETE FROM pending_mutations WHERE id = ?1", [id])?;
        Ok(changed > 0)
    }
}

pub fn reschedule_offline_mutation(
    conn: &mut Connection,
    id: &str,
    error: &str,
    now_ts: i64,
    expected_updated_at_ts: Option<i64>,
) -> StoreResult<Option<OfflineMutationItem>> {
    let meta: Option<(i64, i64, String, i64)> = conn
        .query_row(
            "SELECT attempts, max_attempts, status, updated_at_ts
             FROM pending_mutations WHERE id = ?1",
            [id],
            |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?)),
        )
        .optional()?;
    let Some((attempts_raw, max_raw, status_raw, current_updated_at)) = meta else {
        return Ok(None);
    };
    if let Some(expected_ts) = expected_updated_at_ts
        && (status_raw != "retrying" || current_updated_at != expected_ts)
    {
        // A newer mutation coalesced onto this row during replay; keep its pending state intact.
        return get_offline_mutation(conn, id);
    }

    let next_attempts = (attempts_raw.max(0) as u32).saturating_add(1);
    let max_attempts = max_raw.max(1) as u32;

    if next_attempts >= max_attempts {
        if let Some(expected_ts) = expected_updated_at_ts {
            conn.execute(
                "UPDATE pending_mutations
                 SET status = 'failed',
                     attempts = ?2,
                     next_retry_ts = NULL,
                     last_error = ?3,
                     updated_at_ts = MAX(updated_at_ts + 1, ?4)
                 WHERE id = ?1 AND status = 'retrying' AND updated_at_ts = ?5",
                params![id, i64::from(next_attempts), error, now_ts, expected_ts],
            )?;
        } else {
            conn.execute(
                "UPDATE pending_mutations
                 SET status = 'failed',
                     attempts = ?2,
                     next_retry_ts = NULL,
                     last_error = ?3,
                     updated_at_ts = MAX(updated_at_ts + 1, ?4)
                 WHERE id = ?1",
                params![id, i64::from(next_attempts), error, now_ts],
            )?;
        }
    } else {
        let delay = next_retry_delay_secs(next_attempts.saturating_sub(1));
        let next_retry = now_ts + delay;
        if let Some(expected_ts) = expected_updated_at_ts {
            conn.execute(
                "UPDATE pending_mutations
                 SET status = 'pending',
                     attempts = ?2,
                     next_retry_ts = ?3,
                     last_error = ?4,
                     updated_at_ts = MAX(updated_at_ts + 1, ?5)
                 WHERE id = ?1 AND status = 'retrying' AND updated_at_ts = ?6",
                params![
                    id,
                    i64::from(next_attempts),
                    next_retry,
                    error,
                    now_ts,
                    expected_ts
                ],
            )?;
        } else {
            conn.execute(
                "UPDATE pending_mutations
                 SET status = 'pending',
                     attempts = ?2,
                     next_retry_ts = ?3,
                     last_error = ?4,
                     updated_at_ts = MAX(updated_at_ts + 1, ?5)
                 WHERE id = ?1",
                params![id, i64::from(next_attempts), next_retry, error, now_ts],
            )?;
        }
    }

    get_offline_mutation(conn, id)
}

pub fn force_retry_offline_mutations(
    conn: &mut Connection,
    mutation_id: Option<&str>,
    now_ts: i64,
) -> StoreResult<Vec<OfflineMutationItem>> {
    if let Some(id) = mutation_id {
        let changed = conn.execute(
            "UPDATE pending_mutations
             SET status = 'pending',
                 attempts = CASE WHEN attempts >= max_attempts THEN 0 ELSE attempts END,
                 next_retry_ts = ?2,
                 updated_at_ts = MAX(updated_at_ts + 1, ?2)
             WHERE id = ?1 AND status IN ('pending', 'failed')",
            params![id, now_ts],
        )?;
        if changed == 0 {
            return Ok(Vec::new());
        }
        Ok(get_offline_mutation(conn, id)?.into_iter().collect())
    } else {
        conn.execute(
            "UPDATE pending_mutations
             SET status = 'pending',
                 attempts = CASE WHEN attempts >= max_attempts THEN 0 ELSE attempts END,
                 next_retry_ts = ?1,
                 updated_at_ts = MAX(updated_at_ts + 1, ?1)
             WHERE status IN ('pending', 'failed')",
            params![now_ts],
        )?;
        let sql = format!(
            "SELECT {SELECT_OFFLINE_MUTATION_COLS}
             WHERE pm.status = 'pending'
               AND NOT EXISTS (
                   SELECT 1 FROM pending_mutations r
                   WHERE r.account_id = pm.account_id
                     AND r.message_id = pm.message_id
                     AND r.status = 'retrying'
               )
             ORDER BY
                CASE pm.kind
                    WHEN 'set_flags' THEN 0
                    WHEN 'set_labels' THEN 1
                    WHEN 'move_message' THEN 2
                    WHEN 'delete_message' THEN 3
                    ELSE 4
                END ASC,
                pm.created_at_ts ASC"
        );
        let mut stmt = conn.prepare(&sql)?;
        let items = stmt
            .query_map([], row_to_offline_mutation)?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        Ok(items)
    }
}

pub fn discard_offline_mutation(conn: &mut Connection, id: &str) -> StoreResult<bool> {
    let changed = conn.execute("DELETE FROM pending_mutations WHERE id = ?1", [id])?;
    Ok(changed > 0)
}

fn row_to_domain_policy(row: &Row<'_>) -> rusqlite::Result<DomainTrustPolicy> {
    let level_raw: String = row.get(1)?;
    let level = DomainTrustLevel::parse_strict(&level_raw).unwrap_or(DomainTrustLevel::Suspicious);
    Ok(DomainTrustPolicy {
        domain: row.get(0)?,
        level,
        note: row.get(2)?,
        created_at_ts: row.get(3)?,
        updated_at_ts: row.get(4)?,
    })
}

pub fn list_domain_policies(
    conn: &Connection,
    level_filter: Option<DomainTrustLevel>,
) -> StoreResult<Vec<DomainTrustPolicy>> {
    if let Some(level) = level_filter {
        let mut stmt = conn.prepare(
            "SELECT domain, level, note, created_at_ts, updated_at_ts
             FROM domain_policies
             WHERE level = ?1
             ORDER BY updated_at_ts DESC, domain ASC",
        )?;
        let rows = stmt
            .query_map([level.as_str()], row_to_domain_policy)?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        Ok(rows)
    } else {
        let mut stmt = conn.prepare(
            "SELECT domain, level, note, created_at_ts, updated_at_ts
             FROM domain_policies
             ORDER BY updated_at_ts DESC, domain ASC",
        )?;
        let rows = stmt
            .query_map([], row_to_domain_policy)?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        Ok(rows)
    }
}

pub fn upsert_domain_policy(
    conn: &mut Connection,
    raw_domain: &str,
    level: DomainTrustLevel,
    note: Option<&str>,
    now_ts: i64,
) -> StoreResult<DomainTrustPolicy> {
    let domain = normalize_policy_domain(raw_domain).map_err(StoreError::InvalidState)?;
    let existing: Option<(i64, String)> = conn
        .query_row(
            "SELECT created_at_ts, note FROM domain_policies WHERE domain = ?1",
            [&domain],
            |r| Ok((r.get(0)?, r.get(1)?)),
        )
        .optional()?;
    let (created_at_ts, resolved_note) = match (existing, note) {
        (Some((created, _)), Some(explicit)) => (created, explicit.trim().to_owned()),
        (Some((created, existing_note)), None) => (created, existing_note),
        (None, Some(explicit)) => (now_ts, explicit.trim().to_owned()),
        (None, None) => (now_ts, String::new()),
    };

    conn.execute(
        "INSERT INTO domain_policies (domain, level, note, created_at_ts, updated_at_ts)
         VALUES (?1, ?2, ?3, ?4, ?5)
         ON CONFLICT(domain) DO UPDATE SET
             level = excluded.level,
             note = excluded.note,
             updated_at_ts = excluded.updated_at_ts",
        params![domain, level.as_str(), resolved_note, created_at_ts, now_ts],
    )?;

    Ok(DomainTrustPolicy {
        domain,
        level,
        note: resolved_note,
        created_at_ts,
        updated_at_ts: now_ts,
    })
}

pub fn delete_domain_policy(conn: &mut Connection, raw_domain: &str) -> StoreResult<bool> {
    let domain = normalize_policy_domain(raw_domain).map_err(StoreError::InvalidState)?;
    let changed = conn.execute("DELETE FROM domain_policies WHERE domain = ?1", [domain])?;
    Ok(changed > 0)
}

/// Resolves the most-specific active [`DomainTrustPolicy`] for a sender address or domain.
///
/// Exact domain matches take precedence over parent domain matches (e.g. `mail.partner.com`
/// overrides `partner.com`). Public suffixes are never matched.
pub fn resolve_domain_policy_for_sender(
    conn: &Connection,
    sender_or_domain: &str,
) -> StoreResult<Option<DomainTrustPolicy>> {
    let Ok(normalized) = normalize_policy_domain(sender_or_domain) else {
        return Ok(None);
    };
    let candidates = domain_lookup_candidates(&normalized);
    if candidates.is_empty() {
        return Ok(None);
    }
    let mut stmt = conn.prepare(
        "SELECT domain, level, note, created_at_ts, updated_at_ts
         FROM domain_policies
         WHERE domain = ?1",
    )?;
    for candidate in candidates {
        if let Some(policy) = stmt
            .query_row([&candidate], row_to_domain_policy)
            .optional()?
        {
            return Ok(Some(policy));
        }
    }
    Ok(None)
}

pub fn record_message_tracker_stats(
    conn: &mut Connection,
    message_id: &str,
    account_id: &str,
    blocked_count: usize,
    tracker_hosts: &[String],
    scanned_at_ts: i64,
) -> StoreResult<()> {
    let mut normalized_hosts: Vec<String> = tracker_hosts
        .iter()
        .map(|h| h.trim().trim_matches('.').to_ascii_lowercase())
        .filter(|h| !h.is_empty())
        .collect();
    normalized_hosts.sort();
    normalized_hosts.dedup();
    let hosts_json = serde_json::to_string(&normalized_hosts)?;
    conn.execute(
        "INSERT INTO message_tracker_stats (
            message_id, account_id, blocked_count, tracker_hosts_json, scanned_at_ts
         ) VALUES (?1, ?2, ?3, ?4, ?5)
         ON CONFLICT(message_id) DO UPDATE SET
             account_id = excluded.account_id,
             blocked_count = excluded.blocked_count,
             tracker_hosts_json = excluded.tracker_hosts_json,
             scanned_at_ts = excluded.scanned_at_ts",
        params![
            message_id,
            account_id,
            blocked_count as i64,
            hosts_json,
            scanned_at_ts
        ],
    )?;
    Ok(())
}

pub fn get_privacy_shield_stats(
    conn: &Connection,
    top_limit: usize,
) -> StoreResult<PrivacyShieldStats> {
    let mut total_trackers_blocked: u64 = 0;
    let mut messages_scanned: u64 = 0;
    let mut messages_with_trackers: u64 = 0;
    let mut host_totals: std::collections::HashMap<String, (u64, u64)> =
        std::collections::HashMap::new();

    {
        let mut stmt =
            conn.prepare("SELECT blocked_count, tracker_hosts_json FROM message_tracker_stats")?;
        let mut rows = stmt.query([])?;
        while let Some(row) = rows.next()? {
            let blocked_raw: i64 = row.get(0)?;
            let blocked = blocked_raw.max(0) as u64;
            let hosts_json: String = row.get(1)?;
            let hosts: Vec<String> = serde_json::from_str(&hosts_json).unwrap_or_default();

            messages_scanned = messages_scanned.saturating_add(1);
            total_trackers_blocked = total_trackers_blocked.saturating_add(blocked);
            if blocked > 0 {
                messages_with_trackers = messages_with_trackers.saturating_add(1);
            }
            if !hosts.is_empty() && blocked > 0 {
                if hosts.len() == 1 {
                    let entry = host_totals.entry(hosts[0].clone()).or_insert((0, 0));
                    entry.0 = entry.0.saturating_add(blocked);
                    entry.1 = entry.1.saturating_add(1);
                } else {
                    let host_count = hosts.len() as u64;
                    let base = blocked / host_count;
                    let remainder = blocked % host_count;
                    for (idx, host) in hosts.into_iter().enumerate() {
                        let extra = if (idx as u64) < remainder { 1 } else { 0 };
                        let share = base + extra;
                        if share > 0 {
                            let entry = host_totals.entry(host).or_insert((0, 0));
                            entry.0 = entry.0.saturating_add(share);
                            entry.1 = entry.1.saturating_add(1);
                        }
                    }
                }
            }
        }
    }

    let mut top_tracker_hosts: Vec<TrackerHostStat> = host_totals
        .into_iter()
        .map(|(host, (blocked_count, message_count))| TrackerHostStat {
            host,
            blocked_count,
            message_count,
        })
        .collect();
    top_tracker_hosts.sort_by(|a, b| {
        b.blocked_count
            .cmp(&a.blocked_count)
            .then_with(|| a.host.cmp(&b.host))
    });
    let effective_limit = if top_limit == 0 { 8 } else { top_limit.min(50) };
    top_tracker_hosts.truncate(effective_limit);

    let mut trusted_policy_count = 0usize;
    let mut suspicious_policy_count = 0usize;
    let mut blocked_policy_count = 0usize;
    {
        let mut stmt =
            conn.prepare("SELECT level, COUNT(*) FROM domain_policies GROUP BY level")?;
        let mut rows = stmt.query([])?;
        while let Some(row) = rows.next()? {
            let level: String = row.get(0)?;
            let count: i64 = row.get(1)?;
            match DomainTrustLevel::parse_strict(&level) {
                Some(DomainTrustLevel::Trusted) => trusted_policy_count = count.max(0) as usize,
                Some(DomainTrustLevel::Suspicious) => {
                    suspicious_policy_count = count.max(0) as usize
                }
                Some(DomainTrustLevel::Blocked) => blocked_policy_count = count.max(0) as usize,
                None => {}
            }
        }
    }

    Ok(PrivacyShieldStats {
        total_trackers_blocked,
        messages_scanned,
        messages_with_trackers,
        top_tracker_hosts,
        trusted_policy_count,
        suspicious_policy_count,
        blocked_policy_count,
    })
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
            authentication_results: None,
            reply_to: None,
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
            authentication_results: None,
            reply_to: None,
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
                    authentication_results: None,
                    reply_to: None,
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
                    pinned: None,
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
                label_id: None,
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
                label_id: None,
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
                    pinned: None,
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
                label_id: None,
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
        let make_msg = |uid: u32,
                        mid_hdr: &str,
                        thread: &str,
                        from_name: &str,
                        from_addr: &str,
                        subj: &str,
                        body: &str| UpsertMessageInput {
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
            authentication_results: None,
            reply_to: None,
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
        // Historical false positive: Microsoft Terms update
        store
            .upsert_message(make_msg(
                4,
                "<ms-terms-4@communication.microsoft.com>",
                "<ms-terms-4@communication.microsoft.com>",
                "Microsoft",
                "msa@communication.microsoft.com",
                "使用条款更新",
                "您好，您之所以会收到此邮件，是因为我们正在更新 Microsoft 服务协议。https://go.microsoft.com/fwlink/?LinkID=2091994",
            ))
            .await
            .unwrap();
        // Historical false positive: 1Password sign-in alert
        store
            .upsert_message(make_msg(
                5,
                "<1p-5@1password.com>",
                "<1p-5@1password.com>",
                "1Password",
                "hello@1password.com",
                "新 1Password 登录信息警报",
                "我们注意到您的 1Password 帐户在新设备上有新登录。不认识此设备？",
            ))
            .await
            .unwrap();
        // Historical false positive: automated header stored in DB
        let mut auto_hdr = make_msg(
            6,
            "<auto-6@partner.io>",
            "<auto-6@partner.io>",
            "Pat Lee",
            "pat@partner.io",
            "Quick status?",
            "Can you check this?",
        );
        auto_hdr.is_automated = true;
        store.upsert_message(auto_hdr).await.unwrap();
        // Historical false positive: List-Unsubscribe URL stored in DB
        let mut unsub_hdr = make_msg(
            7,
            "<unsub-7@partner.io>",
            "<unsub-7@partner.io>",
            "Sam Wu",
            "sam@partner.io",
            "Thoughts?",
            "What do you think?",
        );
        unsub_hdr.list_unsubscribe_url = Some("https://partner.io/unsub".to_owned());
        store.upsert_message(unsub_hdr).await.unwrap();

        // 1. Historical backfill clears all 6 false positives, keeps Alex (#3)
        let cleared = store.reclassify_historical_needs_reply().await.unwrap();
        assert_eq!(cleared, 6);
        for uid in [1, 2, 4, 5, 6, 7] {
            assert!(
                !store
                    .get_message_summary(MessageId::new(format!("gmail:INBOX:{uid}")))
                    .await
                    .unwrap()
                    .needs_reply,
                "expected gmail:INBOX:{uid} to be cleared"
            );
        }
        assert!(
            store
                .get_message_summary(MessageId::new("gmail:INBOX:3"))
                .await
                .unwrap()
                .needs_reply
        );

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
        assert!(
            !store
                .get_message_summary(MessageId::new("gmail:INBOX:3"))
                .await
                .unwrap()
                .needs_reply
        );

        // 3. Manual toggle via set_message_flags works cleanly
        let toggled_on = store
            .set_message_flags(
                MessageId::new("gmail:INBOX:3"),
                MessageFlagsUpdate {
                    read: None,
                    starred: None,
                    needs_reply: Some(true),
                    pinned: None,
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
                    pinned: None,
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
            authentication_results: None,
            reply_to: None,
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
                is_vip: None,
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
            authentication_results: None,
            reply_to: None,
            raw_size: 100,
        };

        // 1 primary, 1 updates, 1 promotions, 1 newsletters, 1 snoozed promo, 1 draft promo
        store
            .upsert_message(insert(
                1,
                "bob@example.com",
                "Dinner tonight?",
                "Free at 7?",
                None,
                false,
            ))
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
                label_id: None,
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
                label_id: None,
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
                label_id: None,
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
            authentication_results: None,
            reply_to: None,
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
                is_vip: None,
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
            let mut stmt = conn
                .prepare("PRAGMA table_info(sender_preferences)")
                .unwrap();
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
            authentication_results: None,
            reply_to: None,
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
                label_id: None,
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
                is_vip: None,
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
    async fn archive_sender_messages_preserves_unrelated_message_on_uid_collision_and_skips_sent_and_localized_folders()
     {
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
        let mk_msg =
            |id: &str, folder: &str, uid: u32, msg_hdr: &str, from_addr: &str, subject: &str| {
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
                    authentication_results: None,
                    reply_to: None,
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
        assert_eq!(
            store2.backfill_mail_categories_if_needed().await.unwrap(),
            0
        );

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

        let loaded_cfg = store
            .get_account_config(AccountId::new("work"))
            .await
            .unwrap();
        assert_eq!(
            loaded_cfg.signature.as_deref(),
            Some("Best regards,\nAlice")
        );

        let infos = store.list_account_infos().await.unwrap();
        assert_eq!(infos.len(), 1);
        assert_eq!(infos[0].signature.as_deref(), Some("Best regards,\nAlice"));
    }

    #[tokio::test]
    async fn mail_rules_schema_v4_crud_validation_and_message_exists() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        // Schema version 4 must be recorded and initialize_schema must remain idempotent
        store
            .exec(|conn| {
                crate::schema::initialize_schema(conn)?;
                let has_v4: bool = conn.query_row(
                    "SELECT EXISTS(SELECT 1 FROM schema_version WHERE version = 4)",
                    [],
                    |r| r.get::<_, i32>(0),
                )? != 0;
                assert!(has_v4, "schema_version 4 must be recorded");
                Ok(())
            })
            .await
            .unwrap();

        // message_exists returns false before insert, true after insert
        let mid = MessageId::new("work:INBOX:501");
        assert!(!store.message_exists(mid.clone()).await.unwrap());
        store
            .upsert_message(UpsertMessageInput {
                id: mid.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(501),
                message_id_header: Some("<m-501@example.com>".to_owned()),
                thread_id: "t-501".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Hello".to_owned(),
                from_name: Some("Bob".to_owned()),
                from_addr: "bob@example.com".to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: 1_750_000_000,
                snippet: "Hi".to_owned(),
                text_body: "Hi".to_owned(),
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
                authentication_results: None,
                reply_to: None,
                raw_size: 42,
            })
            .await
            .unwrap();
        assert!(store.message_exists(mid).await.unwrap());

        // Invalid rule rejected by upsert_mail_rule
        let bad_rule = MailRule {
            id: String::new(),
            name: "   ".to_owned(),
            enabled: true,
            account_id: None,
            match_mode: RuleMatchMode::All,
            conditions: vec![],
            actions: vec![],
            stop_processing: false,
            priority: 10,
            hit_count: 0,
            last_hit_ts: None,
            created_at_ts: 0,
            updated_at_ts: 0,
        };
        assert!(matches!(
            store.upsert_mail_rule(bad_rule, 1_750_000_010).await,
            Err(StoreError::InvalidState(_))
        ));

        // Create two rules with different priorities (empty id gets generated UUID)
        let r_low = store
            .upsert_mail_rule(
                MailRule {
                    id: String::new(),
                    name: "  Low Priority Rule  ".to_owned(),
                    enabled: true,
                    account_id: None,
                    match_mode: RuleMatchMode::Any,
                    conditions: vec![RuleCondition {
                        field: plume_core::RuleConditionField::Subject,
                        op: plume_core::RuleConditionOp::Contains,
                        value: "digest".to_owned(),
                    }],
                    actions: vec![RuleAction {
                        kind: RuleActionKind::MarkRead,
                        value: None,
                    }],
                    stop_processing: false,
                    priority: 50,
                    hit_count: 3,
                    last_hit_ts: Some(1_749_999_000),
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_750_000_010,
            )
            .await
            .unwrap();
        assert!(!r_low.id.is_empty());
        assert_eq!(r_low.name, "Low Priority Rule");
        assert_eq!(r_low.created_at_ts, 1_750_000_010);

        let r_high = store
            .upsert_mail_rule(
                MailRule {
                    id: "vip-stripe".to_owned(),
                    name: "VIP Stripe".to_owned(),
                    enabled: true,
                    account_id: Some(AccountId::new("work")),
                    match_mode: RuleMatchMode::All,
                    conditions: vec![RuleCondition {
                        field: plume_core::RuleConditionField::FromDomain,
                        op: plume_core::RuleConditionOp::Equals,
                        value: "stripe.com".to_owned(),
                    }],
                    actions: vec![RuleAction {
                        kind: RuleActionKind::Star,
                        value: None,
                    }],
                    stop_processing: true,
                    priority: 10,
                    hit_count: 0,
                    last_hit_ts: None,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_750_000_020,
            )
            .await
            .unwrap();

        // list_mail_rules returns priority ASC order
        let listed = store.list_mail_rules().await.unwrap();
        assert_eq!(listed.len(), 2);
        assert_eq!(listed[0].id, "vip-stripe");
        assert_eq!(listed[1].id, r_low.id);

        // Editing an existing rule preserves hit_count, last_hit_ts, and created_at_ts
        let mut edited = r_low.clone();
        edited.name = "Renamed Low Priority".to_owned();
        edited.hit_count = 0;
        edited.last_hit_ts = None;
        edited.created_at_ts = 0;
        let saved_edit = store.upsert_mail_rule(edited, 1_750_000_099).await.unwrap();
        assert_eq!(saved_edit.name, "Renamed Low Priority");
        assert_eq!(saved_edit.hit_count, 3);
        assert_eq!(saved_edit.last_hit_ts, Some(1_749_999_000));
        assert_eq!(saved_edit.created_at_ts, 1_750_000_010);
        assert_eq!(saved_edit.updated_at_ts, 1_750_000_099);

        let fetched = store.get_mail_rule(r_high.id.clone()).await.unwrap();
        assert_eq!(fetched.account_id, Some(AccountId::new("work")));
        assert!(fetched.stop_processing);

        // Delete works and returns false on second delete
        assert!(store.delete_mail_rule(r_high.id.clone()).await.unwrap());
        assert!(!store.delete_mail_rule(r_high.id.clone()).await.unwrap());
        assert!(matches!(
            store.get_mail_rule(r_high.id).await,
            Err(StoreError::NotFound(_))
        ));
    }

    #[tokio::test]
    async fn preview_mail_rule_is_read_only_inbox_scoped_and_matches_body() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();
        let mut personal = sample_account();
        personal.id = AccountId::new("personal");
        personal.email = EmailAddress::new(Some("Alice".to_owned()), "alice@gmail.com");
        store.upsert_account(personal).await.unwrap();

        let mk = |account: &str,
                  folder: &str,
                  uid: u32,
                  from: &str,
                  subject: &str,
                  snippet: &str,
                  body: &str,
                  date_ts: i64,
                  is_draft: bool| UpsertMessageInput {
            id: MessageId::new(format!("{account}:{folder}:{uid}")),
            account_id: AccountId::new(account),
            folder_path: FolderPath::new(folder),
            uid: MessageUid(uid),
            message_id_header: Some(format!("<prev-{account}-{folder}-{uid}@ex.com>")),
            thread_id: format!("t-prev-{uid}"),
            in_reply_to: None,
            references: vec![],
            subject: subject.to_owned(),
            from_name: Some("Stripe".to_owned()),
            from_addr: from.to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts,
            snippet: snippet.to_owned(),
            text_body: body.to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 120,
        };

        // 2 matching work INBOX messages, 1 matching personal INBOX, plus non-Inbox & draft copies
        store
            .upsert_message(mk(
                "work",
                "INBOX",
                1,
                "billing@mail.stripe.com",
                "Invoice #1",
                "Short snippet",
                "Detailed invoice body contains secret-token-xyz",
                1000,
                false,
            ))
            .await
            .unwrap();
        store
            .upsert_message(mk(
                "work",
                "INBOX",
                2,
                "billing@stripe.com",
                "Invoice #2",
                "Short snippet",
                "Another invoice with secret-token-xyz",
                2000,
                false,
            ))
            .await
            .unwrap();
        store
            .upsert_message(mk(
                "personal",
                "INBOX",
                3,
                "billing@stripe.com",
                "Personal Invoice",
                "Short snippet",
                "Personal secret-token-xyz",
                3000,
                false,
            ))
            .await
            .unwrap();
        // Excluded: Archive, Trash, Sent, Draft in INBOX, and lookalike domain
        store
            .upsert_message(mk(
                "work",
                "Archive",
                4,
                "billing@stripe.com",
                "Archived Invoice",
                "Short",
                "secret-token-xyz",
                4000,
                false,
            ))
            .await
            .unwrap();
        store
            .upsert_message(mk(
                "work",
                "Trash",
                5,
                "billing@stripe.com",
                "Deleted Invoice",
                "Short",
                "secret-token-xyz",
                5000,
                false,
            ))
            .await
            .unwrap();
        store
            .upsert_message(mk(
                "work",
                "INBOX",
                6,
                "billing@stripe.com",
                "Draft Invoice",
                "Short",
                "secret-token-xyz",
                6000,
                true,
            ))
            .await
            .unwrap();
        store
            .upsert_message(mk(
                "work",
                "INBOX",
                7,
                "billing@evilstripe.com",
                "Spoof Invoice",
                "Short",
                "secret-token-xyz",
                7000,
                false,
            ))
            .await
            .unwrap();

        let saved = store
            .upsert_mail_rule(
                MailRule {
                    id: "prev-rule".to_owned(),
                    name: "Archive Stripe".to_owned(),
                    enabled: true,
                    account_id: None,
                    match_mode: RuleMatchMode::All,
                    conditions: vec![
                        RuleCondition {
                            field: plume_core::RuleConditionField::FromDomain,
                            op: plume_core::RuleConditionOp::Equals,
                            value: "stripe.com".to_owned(),
                        },
                        RuleCondition {
                            field: plume_core::RuleConditionField::Body,
                            op: plume_core::RuleConditionOp::Contains,
                            value: "secret-token-xyz".to_owned(),
                        },
                    ],
                    actions: vec![
                        RuleAction {
                            kind: RuleActionKind::Archive,
                            value: None,
                        },
                        RuleAction {
                            kind: RuleActionKind::MarkRead,
                            value: None,
                        },
                    ],
                    stop_processing: false,
                    priority: 10,
                    hit_count: 0,
                    last_hit_ts: None,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_750_000_000,
            )
            .await
            .unwrap();

        // Preview across all accounts with limit = 2 -> matched_count = 3, samples = 2 newest
        let all_preview = store.preview_mail_rule(saved.clone(), 2).await.unwrap();
        assert_eq!(all_preview.matched_count, 3);
        assert_eq!(all_preview.samples.len(), 2);
        assert_eq!(
            all_preview.samples[0].id,
            MessageId::new("personal:INBOX:3")
        );
        assert_eq!(all_preview.samples[1].id, MessageId::new("work:INBOX:2"));

        // Account-scoped preview matches only work account (2 messages)
        let mut work_only = saved.clone();
        work_only.account_id = Some(AccountId::new("work"));
        let work_preview = store.preview_mail_rule(work_only, 10).await.unwrap();
        assert_eq!(work_preview.matched_count, 2);
        assert_eq!(work_preview.samples.len(), 2);

        // Strictly read-only: messages untouched and rule hit_count still 0
        let m1 = store
            .get_message_summary(MessageId::new("work:INBOX:1"))
            .await
            .unwrap();
        assert_eq!(m1.folder_path, FolderPath::new("INBOX"));
        assert!(!m1.is_read);
        let rule_after = store.get_mail_rule("prev-rule".to_owned()).await.unwrap();
        assert_eq!(rule_after.hit_count, 0);
        assert_eq!(rule_after.last_hit_ts, None);
    }

    #[tokio::test]
    async fn apply_mail_rule_to_existing_handles_uid_collision_and_user_rule_category_precedence() {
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
                ],
            )
            .await
            .unwrap();

        let mk =
            |folder: &str, uid: u32, mid: &str, from: &str, subject: &str| UpsertMessageInput {
                id: MessageId::new(format!("work:{folder}:{uid}")),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new(folder),
                uid: MessageUid(uid),
                message_id_header: Some(mid.to_owned()),
                thread_id: format!("t-run-{uid}"),
                in_reply_to: None,
                references: vec![],
                subject: subject.to_owned(),
                from_name: Some("CI Bot".to_owned()),
                from_addr: from.to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: 1_750_000_000 + i64::from(uid),
                snippet: "Build notice".to_owned(),
                text_body: "Build notice".to_owned(),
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
                is_automated: true,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 100,
            };

        // Pre-existing UNRELATED message in [Gmail]/All Mail with UID 42!
        store
            .upsert_message(mk(
                "[Gmail]/All Mail",
                42,
                "<unrelated-archive-42@example.com>",
                "ceo@company.com",
                "Board Deck — DO NOT DELETE",
            ))
            .await
            .unwrap();

        // Matching INBOX message ALSO has UID 42!
        store
            .upsert_message(mk(
                "INBOX",
                42,
                "<ci-build-42@github.com>",
                "notifications@github.com",
                "CI Run failed: main",
            ))
            .await
            .unwrap();

        // Second matching INBOX message with a MANUAL category override (must keep 'manual')
        let manual_msg_input = mk(
            "INBOX",
            43,
            "<ci-build-43@github.com>",
            "notifications@github.com",
            "CI Run failed: release",
        );
        store
            .upsert_message(manual_msg_input.clone())
            .await
            .unwrap();
        store
            .set_message_category(
                MessageId::new("work:INBOX:43"),
                MailCategory::Primary,
                "manual".to_owned(),
                false,
                1_750_000_010,
            )
            .await
            .unwrap();

        // Create a DISABLED rule (explicit Run Now still runs it)
        let rule = store
            .upsert_mail_rule(
                MailRule {
                    id: "ci-cleanup".to_owned(),
                    name: "Archive CI noise".to_owned(),
                    enabled: false,
                    account_id: Some(AccountId::new("work")),
                    match_mode: RuleMatchMode::All,
                    conditions: vec![RuleCondition {
                        field: plume_core::RuleConditionField::FromDomain,
                        op: plume_core::RuleConditionOp::Equals,
                        value: "github.com".to_owned(),
                    }],
                    actions: vec![
                        RuleAction {
                            kind: RuleActionKind::MarkRead,
                            value: None,
                        },
                        RuleAction {
                            kind: RuleActionKind::Star,
                            value: None,
                        },
                        RuleAction {
                            kind: RuleActionKind::SetCategory,
                            value: Some("newsletters".to_owned()),
                        },
                        RuleAction {
                            kind: RuleActionKind::Archive,
                            value: None,
                        },
                    ],
                    stop_processing: false,
                    priority: 20,
                    hit_count: 0,
                    last_hit_ts: None,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_750_000_100,
            )
            .await
            .unwrap();

        let res = store
            .apply_mail_rule_to_existing(rule.id.clone(), 1_750_000_200)
            .await
            .unwrap();
        assert_eq!(res.matched_count, 2);
        assert_eq!(res.affected_message_ids.len(), 2);
        assert_eq!(res.affected_account_ids, vec![AccountId::new("work")]);
        assert_eq!(res.affected_messages.len(), 2);

        let info_42 = res
            .affected_messages
            .iter()
            .find(|m| m.message_id == MessageId::new("work:INBOX:42"))
            .expect("affected metadata for uid 42");
        assert_eq!(info_42.original_folder, FolderPath::new("INBOX"));
        assert_eq!(info_42.uid, MessageUid(42));
        assert!(info_42.marked_read);
        assert!(info_42.starred);
        assert_eq!(
            info_42.moved_to_folder,
            Some(FolderPath::new("[Gmail]/All Mail"))
        );
        assert_eq!(info_42.category_changed, Some(MailCategory::Newsletters));

        // Unrelated archived message with UID 42 MUST still exist intact!
        let unrelated = store
            .get_message_summary(MessageId::new("work:[Gmail]/All Mail:42"))
            .await
            .unwrap();
        assert_eq!(unrelated.subject, "Board Deck — DO NOT DELETE");
        assert_eq!(unrelated.uid, MessageUid(42));

        // Archived CI message 42 moved safely with reassigned UID, read+starred+user_rule category
        let moved_42 = store
            .get_message_summary(MessageId::new("work:INBOX:42"))
            .await
            .unwrap();
        assert_eq!(moved_42.folder_path, FolderPath::new("[Gmail]/All Mail"));
        assert_ne!(moved_42.uid, MessageUid(42));
        assert!(moved_42.is_read);
        assert!(moved_42.is_starred);
        assert!(!moved_42.needs_reply);
        assert_eq!(moved_42.category, MailCategory::Newsletters);
        assert_eq!(moved_42.category_source, "user_rule");

        // CI message 43 had 'manual' category -> preserved!
        let moved_43 = store
            .get_message_summary(MessageId::new("work:INBOX:43"))
            .await
            .unwrap();
        assert_eq!(moved_43.category, MailCategory::Primary);
        assert_eq!(moved_43.category_source, "manual");

        // Rule hit_count & last_hit_ts updated
        let updated_rule = store.get_mail_rule(rule.id).await.unwrap();
        assert_eq!(updated_rule.hit_count, 2);
        assert_eq!(updated_rule.last_hit_ts, Some(1_750_000_200));

        // Re-upserting a message with category_source = 'user_rule' preserves 'user_rule'
        let mut re_upsert = mk(
            "[Gmail]/All Mail",
            moved_42.uid.0,
            "<ci-build-42@github.com>",
            "notifications@github.com",
            "CI Run failed: main",
        );
        re_upsert.id = moved_42.id.clone();
        store.upsert_message(re_upsert).await.unwrap();
        let after_upsert = store
            .get_message_summary(moved_42.id.clone())
            .await
            .unwrap();
        assert_eq!(after_upsert.category, MailCategory::Newsletters);
        assert_eq!(after_upsert.category_source, "user_rule");

        // Backfill also preserves 'user_rule'
        store.backfill_mail_categories().await.unwrap();
        let after_backfill = store
            .get_message_summary(moved_42.id.clone())
            .await
            .unwrap();
        assert_eq!(after_backfill.category, MailCategory::Newsletters);
        assert_eq!(after_backfill.category_source, "user_rule");

        // Manual reclassification still beats 'user_rule'
        let after_manual = store
            .set_message_category(
                moved_42.id,
                MailCategory::Primary,
                "manual".to_owned(),
                false,
                1_750_000_300,
            )
            .await
            .unwrap();
        assert_eq!(after_manual.category, MailCategory::Primary);
        assert_eq!(after_manual.category_source, "manual");
    }

    #[tokio::test]
    async fn apply_enabled_rules_to_message_respects_priority_category_chaining_and_stop_processing()
     {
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
                        path: FolderPath::new("Archive"),
                        display_name: "Archive".to_owned(),
                        special_use: SpecialUse::Archive,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        // Incoming Stripe invoice initially classified as Updates by default triage
        let msg_id = MessageId::new("work:INBOX:701");
        store
            .upsert_message(UpsertMessageInput {
                id: msg_id.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(701),
                message_id_header: Some("<stripe-701@stripe.com>".to_owned()),
                thread_id: "t-701".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Invoice #701 — Payment Receipt".to_owned(),
                from_name: Some("Stripe Billing".to_owned()),
                from_addr: "billing@stripe.com".to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: 1_750_100_000,
                snippet: "Your receipt".to_owned(),
                text_body: "Your Stripe invoice receipt is attached.".to_owned(),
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
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();
        assert_eq!(
            store
                .get_message_summary(msg_id.clone())
                .await
                .unwrap()
                .category,
            MailCategory::Updates
        );

        // Disabled rule with highest priority (0) -> must be skipped!
        store
            .upsert_mail_rule(
                MailRule {
                    id: "r0-disabled".to_owned(),
                    name: "Disabled archive".to_owned(),
                    enabled: false,
                    account_id: None,
                    match_mode: RuleMatchMode::All,
                    conditions: vec![RuleCondition {
                        field: plume_core::RuleConditionField::FromDomain,
                        op: plume_core::RuleConditionOp::Equals,
                        value: "stripe.com".to_owned(),
                    }],
                    actions: vec![RuleAction {
                        kind: RuleActionKind::Archive,
                        value: None,
                    }],
                    stop_processing: true,
                    priority: 0,
                    hit_count: 0,
                    last_hit_ts: None,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_750_100_001,
            )
            .await
            .unwrap();

        // Rule 1 (priority 10): promotes Stripe invoices to Primary + needs_reply = true
        store
            .upsert_mail_rule(
                MailRule {
                    id: "r1-promote".to_owned(),
                    name: "Promote Stripe to Primary".to_owned(),
                    enabled: true,
                    account_id: None,
                    match_mode: RuleMatchMode::All,
                    conditions: vec![RuleCondition {
                        field: plume_core::RuleConditionField::FromDomain,
                        op: plume_core::RuleConditionOp::Equals,
                        value: "stripe.com".to_owned(),
                    }],
                    actions: vec![
                        RuleAction {
                            kind: RuleActionKind::SetCategory,
                            value: Some("primary".to_owned()),
                        },
                        RuleAction {
                            kind: RuleActionKind::MarkNeedsReply,
                            value: Some("true".to_owned()),
                        },
                    ],
                    stop_processing: false,
                    priority: 10,
                    hit_count: 0,
                    last_hit_ts: None,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_750_100_002,
            )
            .await
            .unwrap();

        // Rule 2 (priority 20): matches newly updated Category == Primary -> Star + stop_processing!
        store
            .upsert_mail_rule(
                MailRule {
                    id: "r2-star-stop".to_owned(),
                    name: "Star Primary Invoices and Stop".to_owned(),
                    enabled: true,
                    account_id: None,
                    match_mode: RuleMatchMode::All,
                    conditions: vec![
                        RuleCondition {
                            field: plume_core::RuleConditionField::Category,
                            op: plume_core::RuleConditionOp::Is,
                            value: "primary".to_owned(),
                        },
                        RuleCondition {
                            field: plume_core::RuleConditionField::Subject,
                            op: plume_core::RuleConditionOp::Contains,
                            value: "invoice".to_owned(),
                        },
                    ],
                    actions: vec![RuleAction {
                        kind: RuleActionKind::Star,
                        value: None,
                    }],
                    stop_processing: true,
                    priority: 20,
                    hit_count: 0,
                    last_hit_ts: None,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_750_100_003,
            )
            .await
            .unwrap();

        // Rule 3 (priority 30): broad cleanup rule that MUST be stopped by Rule 2
        store
            .upsert_mail_rule(
                MailRule {
                    id: "r3-archive".to_owned(),
                    name: "Archive all receipts".to_owned(),
                    enabled: true,
                    account_id: None,
                    match_mode: RuleMatchMode::All,
                    conditions: vec![RuleCondition {
                        field: plume_core::RuleConditionField::Subject,
                        op: plume_core::RuleConditionOp::Contains,
                        value: "receipt".to_owned(),
                    }],
                    actions: vec![
                        RuleAction {
                            kind: RuleActionKind::MarkRead,
                            value: None,
                        },
                        RuleAction {
                            kind: RuleActionKind::Archive,
                            value: None,
                        },
                    ],
                    stop_processing: false,
                    priority: 30,
                    hit_count: 0,
                    last_hit_ts: None,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_750_100_004,
            )
            .await
            .unwrap();

        let res = store
            .apply_enabled_rules_to_message(msg_id.clone(), 1_750_100_500)
            .await
            .unwrap();
        assert_eq!(res.matched_rule_ids, vec!["r1-promote", "r2-star-stop"]);
        assert!(res.starred);
        assert!(!res.marked_read);
        assert!(!res.archived_or_moved);
        assert_eq!(res.target_folder, None);
        assert_eq!(res.category_changed, Some(MailCategory::Primary));
        assert_eq!(res.needs_reply_changed, Some(true));
        assert!(res.applied_delta().starred);

        let updated = store.get_message_summary(msg_id).await.unwrap();
        assert_eq!(updated.folder_path, FolderPath::new("INBOX"));
        assert!(updated.is_starred);
        assert!(!updated.is_read);
        assert!(updated.needs_reply);
        assert_eq!(updated.category, MailCategory::Primary);
        assert_eq!(updated.category_source, "user_rule");

        // Hit counters updated only on matched rules
        assert_eq!(
            store
                .get_mail_rule("r0-disabled".to_owned())
                .await
                .unwrap()
                .hit_count,
            0
        );
        assert_eq!(
            store
                .get_mail_rule("r1-promote".to_owned())
                .await
                .unwrap()
                .hit_count,
            1
        );
        assert_eq!(
            store
                .get_mail_rule("r1-promote".to_owned())
                .await
                .unwrap()
                .last_hit_ts,
            Some(1_750_100_500)
        );
        assert_eq!(
            store
                .get_mail_rule("r2-star-stop".to_owned())
                .await
                .unwrap()
                .hit_count,
            1
        );
        assert_eq!(
            store
                .get_mail_rule("r3-archive".to_owned())
                .await
                .unwrap()
                .hit_count,
            0
        );

        // A non-Stripe receipt skips r1 & r2 and matches r3 (Archive + MarkRead)
        let msg2_id = MessageId::new("work:INBOX:702");
        store
            .upsert_message(UpsertMessageInput {
                id: msg2_id.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(702),
                message_id_header: Some("<other-702@shop.io>".to_owned()),
                thread_id: "t-702".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Your Receipt #99".to_owned(),
                from_name: Some("Shop".to_owned()),
                from_addr: "billing@shop.io".to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: 1_750_100_600,
                snippet: "Receipt".to_owned(),
                text_body: "Receipt".to_owned(),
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
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 64,
            })
            .await
            .unwrap();

        let res2 = store
            .apply_enabled_rules_to_message(msg2_id.clone(), 1_750_100_700)
            .await
            .unwrap();
        assert_eq!(res2.matched_rule_ids, vec!["r3-archive"]);
        assert!(res2.marked_read);
        assert!(res2.archived_or_moved);
        assert_eq!(res2.target_folder, Some(FolderPath::new("Archive")));

        let msg2_after = store.get_message_summary(msg2_id).await.unwrap();
        assert_eq!(msg2_after.folder_path, FolderPath::new("Archive"));
        assert!(msg2_after.is_read);
        assert_eq!(
            store
                .get_mail_rule("r3-archive".to_owned())
                .await
                .unwrap()
                .hit_count,
            1
        );

        // Missing message returns NotFound
        assert!(matches!(
            store
                .apply_enabled_rules_to_message(MessageId::new("work:INBOX:9999"), 1_750_100_800)
                .await,
            Err(StoreError::NotFound(_))
        ));
    }

    #[tokio::test]
    async fn move_to_folder_resolves_special_use_and_treats_inbox_case_alias_as_noop() {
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
                    FolderInfo {
                        account_id: AccountId::new("work"),
                        path: FolderPath::new("[Gmail]/All Mail"),
                        display_name: "All Mail".to_owned(),
                        special_use: SpecialUse::All,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        let msg_archive = MessageId::new("work:INBOX:801");
        store
            .upsert_message(UpsertMessageInput {
                id: msg_archive.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(801),
                message_id_header: Some("<gmail-801@stripe.com>".to_owned()),
                thread_id: "t-801".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Archive me via MoveToFolder".to_owned(),
                from_name: Some("Stripe".to_owned()),
                from_addr: "billing@stripe.com".to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: 1_750_200_000,
                snippet: "receipt".to_owned(),
                text_body: "receipt".to_owned(),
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
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 100,
            })
            .await
            .unwrap();

        // Rule uses MoveToFolder("Archive") -> must resolve to "[Gmail]/All Mail" locally!
        store
            .upsert_mail_rule(
                MailRule {
                    id: "r-move-archive".to_owned(),
                    name: "Move Stripe to Archive".to_owned(),
                    enabled: true,
                    account_id: Some(AccountId::new("work")),
                    match_mode: RuleMatchMode::All,
                    conditions: vec![RuleCondition {
                        field: plume_core::RuleConditionField::FromDomain,
                        op: plume_core::RuleConditionOp::Equals,
                        value: "stripe.com".to_owned(),
                    }],
                    actions: vec![RuleAction {
                        kind: RuleActionKind::MoveToFolder,
                        value: Some("Archive".to_owned()),
                    }],
                    stop_processing: false,
                    priority: 1,
                    hit_count: 0,
                    last_hit_ts: None,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_750_200_001,
            )
            .await
            .unwrap();

        let res = store
            .apply_enabled_rules_to_message(msg_archive.clone(), 1_750_200_010)
            .await
            .unwrap();
        assert!(res.archived_or_moved);
        assert_eq!(res.target_folder, Some(FolderPath::new("[Gmail]/All Mail")));
        let after = store.get_message_summary(msg_archive).await.unwrap();
        assert_eq!(after.folder_path, FolderPath::new("[Gmail]/All Mail"));

        // Now test MoveToFolder("inbox") on an "INBOX" message -> MUST be treated as a no-op!
        let msg_noop = MessageId::new("work:INBOX:802");
        store
            .upsert_message(UpsertMessageInput {
                id: msg_noop.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(802),
                message_id_header: Some("<noop-802@acme.io>".to_owned()),
                thread_id: "t-802".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Stay in Inbox".to_owned(),
                from_name: Some("Acme".to_owned()),
                from_addr: "hello@acme.io".to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: 1_750_200_005,
                snippet: "hello".to_owned(),
                text_body: "hello".to_owned(),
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
                authentication_results: None,
                reply_to: None,
                raw_size: 100,
            })
            .await
            .unwrap();

        store
            .upsert_mail_rule(
                MailRule {
                    id: "r-move-inbox".to_owned(),
                    name: "Move Acme to lowercase inbox".to_owned(),
                    enabled: true,
                    account_id: Some(AccountId::new("work")),
                    match_mode: RuleMatchMode::All,
                    conditions: vec![RuleCondition {
                        field: plume_core::RuleConditionField::FromDomain,
                        op: plume_core::RuleConditionOp::Equals,
                        value: "acme.io".to_owned(),
                    }],
                    actions: vec![RuleAction {
                        kind: RuleActionKind::MoveToFolder,
                        value: Some("inbox".to_owned()),
                    }],
                    stop_processing: false,
                    priority: 2,
                    hit_count: 0,
                    last_hit_ts: None,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_750_200_002,
            )
            .await
            .unwrap();

        let noop_res = store
            .apply_enabled_rules_to_message(msg_noop.clone(), 1_750_200_020)
            .await
            .unwrap();
        assert_eq!(noop_res.matched_rule_ids, vec!["r-move-inbox"]);
        assert!(
            !noop_res.archived_or_moved,
            "moving INBOX -> inbox must be a no-op"
        );
        assert_eq!(noop_res.target_folder, None);
        let noop_after = store.get_message_summary(msg_noop).await.unwrap();
        assert_eq!(noop_after.folder_path, FolderPath::new("INBOX"));
    }

    #[tokio::test]
    async fn rules_skip_drafts_and_snoozed_inbox_messages() {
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
                    FolderInfo {
                        account_id: AccountId::new("work"),
                        path: FolderPath::new("Archive"),
                        display_name: "Archive".to_owned(),
                        special_use: SpecialUse::Archive,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        // Draft message in INBOX (is_draft = true)
        let draft_id = MessageId::new("work:INBOX:810");
        store
            .upsert_message(UpsertMessageInput {
                id: draft_id.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(810),
                message_id_header: Some("<draft-810@work.io>".to_owned()),
                thread_id: "t-810".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Draft Invoice Note".to_owned(),
                from_name: Some("Me".to_owned()),
                from_addr: "alice@example.com".to_owned(),
                to: vec![EmailAddress::new(None, "bob@example.com")],
                cc: vec![],
                date_ts: 1_750_300_000,
                snippet: "draft".to_owned(),
                text_body: "draft".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: true,
                is_starred: false,
                is_draft: true,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 64,
            })
            .await
            .unwrap();

        // Snoozed message in INBOX (snooze_until_ts = Some(...))
        let snoozed_id = MessageId::new("work:INBOX:811");
        store
            .upsert_message(UpsertMessageInput {
                id: snoozed_id.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(811),
                message_id_header: Some("<snoozed-811@work.io>".to_owned()),
                thread_id: "t-811".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Snoozed Invoice Reminder".to_owned(),
                from_name: Some("Billing".to_owned()),
                from_addr: "billing@vendor.io".to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: 1_750_300_005,
                snippet: "snoozed".to_owned(),
                text_body: "snoozed".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: Some(1_750_900_000),
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 64,
            })
            .await
            .unwrap();

        let rule = store
            .upsert_mail_rule(
                MailRule {
                    id: "r-invoice-archive".to_owned(),
                    name: "Archive all invoices".to_owned(),
                    enabled: true,
                    account_id: None,
                    match_mode: RuleMatchMode::All,
                    conditions: vec![RuleCondition {
                        field: plume_core::RuleConditionField::Subject,
                        op: plume_core::RuleConditionOp::Contains,
                        value: "Invoice".to_owned(),
                    }],
                    actions: vec![
                        RuleAction {
                            kind: RuleActionKind::Star,
                            value: None,
                        },
                        RuleAction {
                            kind: RuleActionKind::Archive,
                            value: None,
                        },
                    ],
                    stop_processing: false,
                    priority: 1,
                    hit_count: 0,
                    last_hit_ts: None,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_750_300_010,
            )
            .await
            .unwrap();

        // 1. Draft in INBOX must be ignored by apply_enabled_rules_to_message
        let draft_res = store
            .apply_enabled_rules_to_message(draft_id.clone(), 1_750_300_020)
            .await
            .unwrap();
        assert!(draft_res.matched_rule_ids.is_empty());
        assert!(!draft_res.archived_or_moved);
        let draft_after = store.get_message_summary(draft_id).await.unwrap();
        assert_eq!(draft_after.folder_path, FolderPath::new("INBOX"));
        assert!(!draft_after.is_starred);

        // 2. Snoozed message in INBOX must be excluded from preview and retroactive apply
        let preview = store.preview_mail_rule(rule.clone(), 10).await.unwrap();
        assert_eq!(preview.matched_count, 0);
        let run_res = store
            .apply_mail_rule_to_existing(rule.id.clone(), 1_750_300_030)
            .await
            .unwrap();
        assert_eq!(run_res.matched_count, 0);
        let snoozed_after = store.get_message_summary(snoozed_id).await.unwrap();
        assert_eq!(snoozed_after.folder_path, FolderPath::new("INBOX"));
        assert_eq!(snoozed_after.snooze_until_ts, Some(1_750_900_000));
        assert!(!snoozed_after.is_starred);
        assert_eq!(store.get_mail_rule(rule.id).await.unwrap().hit_count, 0);
    }

    fn personal_account() -> AccountConfig {
        AccountConfig {
            id: AccountId::new("personal"),
            display_name: "Personal Gmail".to_owned(),
            email: EmailAddress::new(Some("Alice Personal".to_owned()), "me.personal@gmail.com"),
            color: AccountColor::Green,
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
    async fn structured_search_pure_operators_and_date_boundaries() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        // 2026-03-10T00:00:00Z = 1_773_100_800
        // 2026-03-10T23:59:59Z = 1_773_187_199
        let msg_start_boundary = MessageId::new("work:INBOX:901");
        store
            .upsert_message(UpsertMessageInput {
                id: msg_start_boundary.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(901),
                message_id_header: Some("<s-901@github.com>".to_owned()),
                thread_id: "t-901".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "PR review requested".to_owned(),
                from_name: Some("GitHub".to_owned()),
                from_addr: "notifications@github.com".to_owned(),
                to: vec![EmailAddress::new(
                    Some("Alice".to_owned()),
                    "alice@example.com",
                )],
                cc: vec![],
                date_ts: 1_773_100_800, // exactly 2026-03-10 00:00:00 UTC
                snippet: "Please review PR #42".to_owned(),
                text_body: "Please review PR #42".to_owned(),
                html_body: None,
                attachments: vec![AttachmentMeta {
                    part_id: "1".to_owned(),
                    filename: "patch.diff".to_owned(),
                    content_type: "text/plain".to_owned(),
                    size_bytes: 512,
                    content_id: None,
                    is_inline: false,
                }],
                is_read: false,
                is_starred: true,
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
                authentication_results: None,
                reply_to: None,
                raw_size: 512,
            })
            .await
            .unwrap();

        let msg_before_boundary = MessageId::new("work:INBOX:902");
        store
            .upsert_message(UpsertMessageInput {
                id: msg_before_boundary.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(902),
                message_id_header: Some("<s-902@shop.io>".to_owned()),
                thread_id: "t-902".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Weekend Flash Sale 50% off".to_owned(),
                from_name: Some("Cloud Weekly".to_owned()),
                from_addr: "deals@shop.io".to_owned(),
                to: vec![EmailAddress::new(Some("Bob".to_owned()), "bob@example.com")],
                cc: vec![],
                date_ts: 1_773_100_799, // 2026-03-09 23:59:59 UTC (1s before Mar 10)
                snippet: "Limited time discount".to_owned(),
                text_body: "Limited time discount".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: true,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: Some("https://shop.io/unsub".to_owned()),
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 256,
            })
            .await
            .unwrap();

        // Force category on msg_before_boundary to Promotions explicitly
        store
            .set_message_category(
                msg_before_boundary.clone(),
                MailCategory::Promotions,
                "manual".to_owned(),
                false,
                1_773_100_900,
            )
            .await
            .unwrap();

        let msg_after_boundary = MessageId::new("work:INBOX:903");
        store
            .upsert_message(UpsertMessageInput {
                id: msg_after_boundary.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(903),
                message_id_header: Some("<s-903@github.com>".to_owned()),
                thread_id: "t-903".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Late night deploy".to_owned(),
                from_name: Some("GitHub".to_owned()),
                from_addr: "notifications@github.com".to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: 1_773_187_200, // 2026-03-11 00:00:00 UTC (1s after Mar 10 23:59:59)
                snippet: "Deploy succeeded".to_owned(),
                text_body: "Deploy succeeded".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: true,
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
                authentication_results: None,
                reply_to: None,
                raw_size: 200,
            })
            .await
            .unwrap();

        // Pure structured: has:attachment + is:unread + is:starred + from:github
        let hits = store
            .search_messages(
                "from:github has:attachment is:unread is:starred".to_owned(),
                None,
                20,
            )
            .await
            .unwrap();
        assert_eq!(hits.len(), 1);
        assert_eq!(hits[0].id, msg_start_boundary);

        // Inclusive UTC single-day window: after:2026-03-10 before:2026-03-10
        let day_hits = store
            .search_messages("after:2026-03-10 before:2026-03-10".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(day_hits.len(), 1);
        assert_eq!(day_hits[0].id, msg_start_boundary);

        // Quoted from + to + category + is:read
        let promo_hits = store
            .search_messages(
                r#"from:"Cloud Weekly" to:bob@example.com category:promotions is:read"#.to_owned(),
                None,
                20,
            )
            .await
            .unwrap();
        assert_eq!(promo_hits.len(), 1);
        assert_eq!(promo_hits[0].id, msg_before_boundary);
    }

    #[tokio::test]
    async fn structured_search_account_resolution_and_intersection() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();
        store.upsert_account(personal_account()).await.unwrap();

        let work_msg = MessageId::new("work:INBOX:910");
        store
            .upsert_message(UpsertMessageInput {
                id: work_msg.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(910),
                message_id_header: None,
                thread_id: "t-910".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Quarterly roadmap".to_owned(),
                from_name: Some("Boss".to_owned()),
                from_addr: "boss@example.com".to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: 1_773_200_000,
                snippet: "Q2 priorities".to_owned(),
                text_body: "Q2 priorities".to_owned(),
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
                authentication_results: None,
                reply_to: None,
                raw_size: 120,
            })
            .await
            .unwrap();

        let personal_msg = MessageId::new("personal:INBOX:911");
        store
            .upsert_message(UpsertMessageInput {
                id: personal_msg.clone(),
                account_id: AccountId::new("personal"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(911),
                message_id_header: None,
                thread_id: "t-911".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Flight confirmation".to_owned(),
                from_name: Some("Airline".to_owned()),
                from_addr: "booking@airline.com".to_owned(),
                to: vec![EmailAddress::new(None, "me.personal@gmail.com")],
                cc: vec![],
                date_ts: 1_773_200_100,
                snippet: "Your boarding pass".to_owned(),
                text_body: "Your boarding pass".to_owned(),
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
                authentication_results: None,
                reply_to: None,
                raw_size: 120,
            })
            .await
            .unwrap();

        // By exact ID
        let by_id = store
            .search_messages("account:personal".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(by_id.len(), 1);
        assert_eq!(by_id[0].id, personal_msg);

        // By case-insensitive display name
        let by_name = store
            .search_messages(r#"account:"personal gmail""#.to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(by_name.len(), 1);
        assert_eq!(by_name[0].id, personal_msg);

        // By case-insensitive email address
        let by_email = store
            .search_messages("account:ME.PERSONAL@GMAIL.COM".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(by_email.len(), 1);
        assert_eq!(by_email[0].id, personal_msg);

        // Unknown account returns empty Vec (never leaks)
        let unknown = store
            .search_messages("account:does-not-exist".to_owned(), None, 20)
            .await
            .unwrap();
        assert!(unknown.is_empty());

        // Intersection with explicit account_id: disjoint -> empty
        let disjoint = store
            .search_messages(
                r#"account:"Personal Gmail""#.to_owned(),
                Some(AccountId::new("work")),
                20,
            )
            .await
            .unwrap();
        assert!(disjoint.is_empty());

        // Intersection with explicit account_id: matching -> returns message
        let matched = store
            .search_messages(
                r#"account:"Personal Gmail""#.to_owned(),
                Some(AccountId::new("personal")),
                20,
            )
            .await
            .unwrap();
        assert_eq!(matched.len(), 1);
        assert_eq!(matched[0].id, personal_msg);
    }

    #[tokio::test]
    async fn structured_search_combined_fts5_short_like_and_wildcard_escaping() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let msg_stripe = MessageId::new("work:INBOX:920");
        store
            .upsert_message(UpsertMessageInput {
                id: msg_stripe.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(920),
                message_id_header: None,
                thread_id: "t-920".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Stripe 发票 receipt for SQLite WAL cluster".to_owned(),
                from_name: Some("Stripe Billing".to_owned()),
                from_addr: "billing@stripe.com".to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: 1_773_300_000,
                snippet: "Your monthly 发票 is attached".to_owned(),
                text_body: "Detailed invoice body mentioning SQLite WAL storage.".to_owned(),
                html_body: None,
                attachments: vec![AttachmentMeta {
                    part_id: "1".to_owned(),
                    filename: "invoice.pdf".to_owned(),
                    content_type: "application/pdf".to_owned(),
                    size_bytes: 1024,
                    content_id: None,
                    is_inline: false,
                }],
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
                authentication_results: None,
                reply_to: None,
                raw_size: 1024,
            })
            .await
            .unwrap();

        let msg_literal_wildcards = MessageId::new("work:INBOX:921");
        store
            .upsert_message(UpsertMessageInput {
                id: msg_literal_wildcards.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(921),
                message_id_header: None,
                thread_id: "t-921".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Special %_\\ token".to_owned(),
                from_name: Some("Promo_Team".to_owned()),
                from_addr: "promo_team@shop.io".to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: 1_773_300_100,
                snippet: "Contains %_ literally".to_owned(),
                text_body: "Contains %_ literally".to_owned(),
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
                authentication_results: None,
                reply_to: None,
                raw_size: 200,
            })
            .await
            .unwrap();

        let msg_decoy = MessageId::new("work:INBOX:922");
        store
            .upsert_message(UpsertMessageInput {
                id: msg_decoy.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(922),
                message_id_header: None,
                thread_id: "t-922".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Special XXZ token".to_owned(),
                from_name: Some("PromoXTeam".to_owned()),
                from_addr: "promoxteam@shop.io".to_owned(),
                to: vec![EmailAddress::new(None, "alice@example.com")],
                cc: vec![],
                date_ts: 1_773_300_200,
                snippet: "Contains XX literally".to_owned(),
                text_body: "Contains XX literally".to_owned(),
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
                authentication_results: None,
                reply_to: None,
                raw_size: 200,
            })
            .await
            .unwrap();

        // Combined: structured + multi-term FTS5 (>= 3 chars) + short CJK LIKE (2 chars)
        let combined = store
            .search_messages(
                r#"from:stripe has:attachment "SQLite WAL" receipt 发票"#.to_owned(),
                None,
                20,
            )
            .await
            .unwrap();
        assert_eq!(combined.len(), 1);
        assert_eq!(combined[0].id, msg_stripe);

        // Short 2-char LIKE wildcard escaping: "%_" must match only literal "%_", not "XX"
        let escaped_short = store
            .search_messages("%_".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(escaped_short.len(), 1);
        assert_eq!(escaped_short[0].id, msg_literal_wildcards);

        // Operator LIKE wildcard escaping: "from:promo_team" must NOT match "promoxteam"
        let escaped_from = store
            .search_messages("from:promo_team".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(escaped_from.len(), 1);
        assert_eq!(escaped_from[0].id, msg_literal_wildcards);
    }

    #[tokio::test]
    async fn structured_search_to_json_no_key_false_positives_and_matches_cc() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let msg_id = MessageId::new("work:INBOX:930");
        store
            .upsert_message(UpsertMessageInput {
                id: msg_id.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(930),
                message_id_header: None,
                thread_id: "t-930".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Design review".to_owned(),
                from_name: Some("Alice".to_owned()),
                from_addr: "alice@example.com".to_owned(),
                to: vec![EmailAddress::new(None, "bob@example.com")],
                cc: vec![EmailAddress::new(
                    Some("Charlie CC".to_owned()),
                    "charlie@example.com",
                )],
                date_ts: 1_773_400_000,
                snippet: "Please review".to_owned(),
                text_body: "Please review".to_owned(),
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
                authentication_results: None,
                reply_to: None,
                raw_size: 120,
            })
            .await
            .unwrap();

        // JSON field names and null values must NOT false-match unrelated emails
        for bogus in ["to:name", "to:address", "to:null"] {
            let hits = store
                .search_messages(bogus.to_owned(), None, 20)
                .await
                .unwrap();
            assert!(
                hits.is_empty(),
                "expected no matches for `{bogus}`, got {}",
                hits.len()
            );
        }

        // Real to and cc values must match
        let by_to = store
            .search_messages("to:bob@example.com".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(by_to.len(), 1);
        assert_eq!(by_to[0].id, msg_id);

        let by_cc_name = store
            .search_messages(r#"to:"charlie cc""#.to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(by_cc_name.len(), 1);
        assert_eq!(by_cc_name[0].id, msg_id);

        let by_cc_addr = store
            .search_messages("to:CHARLIE@example.com".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(by_cc_addr.len(), 1);
        assert_eq!(by_cc_addr[0].id, msg_id);
    }

    #[tokio::test]
    async fn structured_search_non_ascii_uppercase_account_id_and_short_body_cjk() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let msg_id = MessageId::new("work:INBOX:931");
        store
            .upsert_message(UpsertMessageInput {
                id: msg_id.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(931),
                message_id_header: None,
                thread_id: "t-931".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Quarterly report".to_owned(),
                from_name: Some("Émilie Laurent".to_owned()),
                from_addr: "emilie@paris.fr".to_owned(),
                to: vec![EmailAddress::new(
                    Some("François".to_owned()),
                    "francois@lyon.fr",
                )],
                cc: vec![],
                date_ts: 1_773_400_100,
                snippet: "Summary attached".to_owned(),
                text_body: "Detailed 税务 compliance checklist inside.".to_owned(),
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
                authentication_results: None,
                reply_to: None,
                raw_size: 180,
            })
            .await
            .unwrap();

        // Non-ASCII uppercase must match SQLite ASCII lower() reliably
        let from_non_ascii = store
            .search_messages("from:Émilie".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(from_non_ascii.len(), 1);
        assert_eq!(from_non_ascii[0].id, msg_id);

        let to_non_ascii = store
            .search_messages("to:François".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(to_non_ascii.len(), 1);
        assert_eq!(to_non_ascii[0].id, msg_id);

        // Case-insensitive account ID
        let acct_upper = store
            .search_messages("account:WORK".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(acct_upper.len(), 1);
        assert_eq!(acct_upper[0].id, msg_id);

        // 2-char CJK term appearing ONLY in text_body (not subject or snippet)
        let body_cjk = store
            .search_messages("税务".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(body_cjk.len(), 1);
        assert_eq!(body_cjk[0].id, msg_id);
    }

    #[test]
    fn security_schema_migration_is_idempotent_on_legacy_db() {
        let conn = Connection::open_in_memory().unwrap();
        conn.execute_batch(
            "CREATE TABLE accounts (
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
            );",
        )
        .unwrap();

        crate::schema::initialize_schema(&conn).unwrap();
        crate::schema::initialize_schema(&conn).unwrap();

        let mut stmt = conn.prepare("PRAGMA table_info(messages)").unwrap();
        let cols: Vec<String> = stmt
            .query_map([], |r| r.get::<_, String>(1))
            .unwrap()
            .map(|r| r.unwrap())
            .collect();
        for expected in [
            "auth_spf",
            "auth_dkim",
            "auth_dmarc",
            "reply_to_addr",
            "security_risk_level",
        ] {
            assert!(
                cols.iter().any(|c| c == expected),
                "missing migrated column {expected}"
            );
        }
    }

    #[tokio::test]
    async fn security_upsert_and_get_message_detail_build_full_report() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let phish_id = MessageId::new("work:INBOX:990");
        store
            .upsert_message(UpsertMessageInput {
                id: phish_id.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(990),
                message_id_header: Some("<phish-990@example>".to_owned()),
                thread_id: "t-990".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Urgent: Verify your PayPal account".to_owned(),
                from_name: Some("PayPal Security".to_owned()),
                from_addr: "alert@xn--pypal-4ve.com".to_owned(),
                to: vec![EmailAddress::new(None, "user@example.com")],
                cc: vec![],
                date_ts: 1_773_500_000,
                snippet: "Click to verify".to_owned(),
                text_body: "Verify now".to_owned(),
                html_body: Some(
                    r#"<div>
                        <a href="https://evil-phish.example/login">https://www.paypal.com/verify</a>
                        <img src="https://track.evil-phish.example/pixel.gif" width="1" height="1" />
                    </div>"#
                        .to_owned(),
                ),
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
                authentication_results: Some(
                    "mx.google.com; spf=fail (bad ip); dkim=none; dmarc=fail (p=REJECT)".to_owned(),
                ),
                reply_to: Some("Support <scam.collect@gmail.com>".to_owned()),
                raw_size: 420,
            })
            .await
            .unwrap();

        let detail = store
            .get_message_detail(phish_id, false, true)
            .await
            .unwrap();
        assert_eq!(detail.security.auth.spf, plume_core::AuthCheckStatus::Fail);
        assert_eq!(detail.security.auth.dkim, plume_core::AuthCheckStatus::None);
        assert_eq!(
            detail.security.auth.dmarc,
            plume_core::AuthCheckStatus::Fail
        );
        assert_eq!(
            detail.security.reply_to.as_deref(),
            Some("scam.collect@gmail.com")
        );
        assert_eq!(
            detail.security.risk_level,
            plume_core::SecurityRiskLevel::High
        );
        assert_eq!(detail.security.mismatched_links.len(), 1);
        assert_eq!(detail.security.blocked_tracker_count, 1);
        assert_eq!(
            detail.security.tracker_hosts,
            vec!["track.evil-phish.example".to_owned()]
        );

        let clean_id = MessageId::new("work:INBOX:991");
        store
            .upsert_message(UpsertMessageInput {
                id: clean_id.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(991),
                message_id_header: Some("<clean-991@navicat.com.cn>".to_owned()),
                thread_id: "t-991".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Navicat renewal".to_owned(),
                from_name: Some("Navicat Offers".to_owned()),
                from_addr: "offers@marketing.navicat.com.cn".to_owned(),
                to: vec![EmailAddress::new(None, "user@example.com")],
                cc: vec![],
                date_ts: 1_773_500_100,
                snippet: "Renewal info".to_owned(),
                text_body: "Renewal info".to_owned(),
                html_body: Some(r#"<p><a href="https://navicat.com.cn/renew">https://www.navicat.com.cn/renew</a></p>"#.to_owned()),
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
                authentication_results: Some(
                    "mx.google.com; spf=pass; dkim=pass; dmarc=pass".to_owned(),
                ),
                reply_to: Some("support@navicat.com.cn".to_owned()),
                raw_size: 200,
            })
            .await
            .unwrap();

        let clean_detail = store
            .get_message_detail(clean_id, false, true)
            .await
            .unwrap();
        assert_eq!(
            clean_detail.security.auth.spf,
            plume_core::AuthCheckStatus::Pass
        );
        assert_eq!(
            clean_detail.security.auth.dkim,
            plume_core::AuthCheckStatus::Pass
        );
        assert_eq!(
            clean_detail.security.auth.dmarc,
            plume_core::AuthCheckStatus::Pass
        );
        assert_eq!(
            clean_detail.security.risk_level,
            plume_core::SecurityRiskLevel::None
        );
        assert!(clean_detail.security.signals.is_empty());
        assert_eq!(clean_detail.security.blocked_tracker_count, 0);
    }

    #[test]
    fn security_risk_level_is_monotonic_on_header_only_resync() {
        let mut conn = rusqlite::Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        upsert_account(&mut conn, &sample_account()).unwrap();

        let msg_id = MessageId::new("work:INBOX:995");
        let base_input = |html_body: Option<String>, auth: Option<String>| UpsertMessageInput {
            id: msg_id.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(995),
            message_id_header: Some("<mono-995@example>".to_owned()),
            thread_id: "t-995".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Check link".to_owned(),
            from_name: Some("Notice".to_owned()),
            from_addr: "notice@example.com".to_owned(),
            to: vec![EmailAddress::new(None, "user@example.com")],
            cc: vec![],
            date_ts: 1_773_500_200,
            snippet: "Check link".to_owned(),
            text_body: "Check link".to_owned(),
            html_body,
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
            authentication_results: auth,
            reply_to: None,
            raw_size: 250,
        };

        // Initial upsert with mismatched link in HTML body -> security_risk_level = 'high'
        upsert_message(
            &mut conn,
            &base_input(
                Some(
                    r#"<a href="https://evil.example/auth">https://www.paypal.com/verify</a>"#
                        .to_owned(),
                ),
                Some("mx.example.com; spf=fail".to_owned()),
            ),
        )
        .unwrap();

        let level_before: String = conn
            .query_row(
                "SELECT security_risk_level FROM messages WHERE id = ?1",
                params![msg_id.as_str()],
                |r| r.get(0),
            )
            .unwrap();
        assert_eq!(level_before, "high");

        // Header-only re-sync (html_body = None) with only spf=fail ('caution') MUST NOT downgrade 'high'
        upsert_message(
            &mut conn,
            &base_input(None, Some("mx.example.com; spf=fail".to_owned())),
        )
        .unwrap();

        let level_after: String = conn
            .query_row(
                "SELECT security_risk_level FROM messages WHERE id = ?1",
                params![msg_id.as_str()],
                |r| r.get(0),
            )
            .unwrap();
        assert_eq!(
            level_after, "high",
            "header-only re-sync with caution risk must not downgrade existing high risk"
        );
    }

    #[allow(clippy::too_many_arguments)]
    fn make_attachment_msg(
        id: &str,
        account_id: &str,
        folder_path: &str,
        uid: u32,
        subject: &str,
        from_name: Option<&str>,
        from_addr: &str,
        date_ts: i64,
        is_draft: bool,
        attachments: Vec<AttachmentMeta>,
    ) -> UpsertMessageInput {
        UpsertMessageInput {
            id: MessageId::new(id),
            account_id: AccountId::new(account_id),
            folder_path: FolderPath::new(folder_path),
            uid: MessageUid(uid),
            message_id_header: Some(format!("<{id}@example.com>")),
            thread_id: format!("thread-{id}"),
            in_reply_to: None,
            references: vec![],
            subject: subject.to_owned(),
            from_name: from_name.map(ToOwned::to_owned),
            from_addr: from_addr.to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts,
            snippet: "snippet".to_owned(),
            text_body: "body text".to_owned(),
            html_body: None,
            attachments,
            is_read: true,
            is_starred: false,
            is_draft,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 1024,
        }
    }

    #[tokio::test]
    async fn attachments_index_filters_exclusions_pagination_and_resync_preservation() {
        let store = Store::open_in_memory().unwrap();
        let work = sample_account();
        let personal = AccountConfig {
            id: AccountId::new("personal"),
            display_name: "Personal".to_owned(),
            email: EmailAddress::new(Some("Alice P".to_owned()), "alice@personal.example"),
            ..work.clone()
        };
        store.upsert_account(work).await.unwrap();
        store.upsert_account(personal).await.unwrap();

        // Register folders including a localized trash folder with special_use = Trash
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
                    FolderInfo {
                        account_id: AccountId::new("work"),
                        path: FolderPath::new("已删除"),
                        display_name: "Trash".to_owned(),
                        special_use: SpecialUse::Trash,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        // Work INBOX msg with PDF + inline logo + escaped-LIKE filename
        store
            .upsert_message(make_attachment_msg(
                "work:INBOX:1",
                "work",
                "INBOX",
                1,
                "Stripe March Invoice",
                Some("Stripe Billing"),
                "billing@stripe.com",
                1_740_000_300,
                false,
                vec![
                    AttachmentMeta {
                        part_id: "1.2".to_owned(),
                        filename: "invoice_100%_march.pdf".to_owned(),
                        content_type: "application/pdf".to_owned(),
                        size_bytes: 42_000,
                        content_id: None,
                        is_inline: false,
                    },
                    AttachmentMeta {
                        part_id: "1.3".to_owned(),
                        filename: "cid_logo.png".to_owned(),
                        content_type: "image/png".to_owned(),
                        size_bytes: 1_200,
                        content_id: Some("logo@stripe".to_owned()),
                        is_inline: true,
                    },
                ],
            ))
            .await
            .unwrap();

        // Personal INBOX msg with image + archive
        store
            .upsert_message(make_attachment_msg(
                "personal:INBOX:1",
                "personal",
                "INBOX",
                1,
                "Design Handoff",
                Some("Bob Designer"),
                "bob@studio.io",
                1_740_000_200,
                false,
                vec![
                    AttachmentMeta {
                        part_id: "2.1".to_owned(),
                        filename: "mockup.png".to_owned(),
                        content_type: "image/png".to_owned(),
                        size_bytes: 90_000,
                        content_id: None,
                        is_inline: false,
                    },
                    AttachmentMeta {
                        part_id: "2.2".to_owned(),
                        filename: "assets.zip".to_owned(),
                        content_type: "application/zip".to_owned(),
                        size_bytes: 250_000,
                        content_id: None,
                        is_inline: false,
                    },
                ],
            ))
            .await
            .unwrap();

        // Draft message with attachment -> MUST be excluded
        store
            .upsert_message(make_attachment_msg(
                "work:Drafts:1",
                "work",
                "Drafts",
                1,
                "Draft proposal",
                Some("Alice"),
                "alice@example.com",
                1_740_000_400,
                true,
                vec![AttachmentMeta {
                    part_id: "3.1".to_owned(),
                    filename: "draft.docx".to_owned(),
                    content_type:
                        "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
                            .to_owned(),
                    size_bytes: 12_000,
                    content_id: None,
                    is_inline: false,
                }],
            ))
            .await
            .unwrap();

        // Trashed message (via folder special_use = 'trash') -> MUST be excluded
        store
            .upsert_message(make_attachment_msg(
                "work:已删除:1",
                "work",
                "已删除",
                1,
                "Old report",
                Some("Carol"),
                "carol@example.com",
                1_740_000_500,
                false,
                vec![AttachmentMeta {
                    part_id: "4.1".to_owned(),
                    filename: "old_report.pdf".to_owned(),
                    content_type: "application/pdf".to_owned(),
                    size_bytes: 10_000,
                    content_id: None,
                    is_inline: false,
                }],
            ))
            .await
            .unwrap();

        // Metadata-only re-sync (empty attachments vec) MUST NOT wipe existing indexed attachments
        store
            .upsert_message(make_attachment_msg(
                "work:INBOX:1",
                "work",
                "INBOX",
                1,
                "Stripe March Invoice",
                Some("Stripe Billing"),
                "billing@stripe.com",
                1_740_000_300,
                false,
                vec![],
            ))
            .await
            .unwrap();

        let (_, counts) = store.smart_folder_counts().await.unwrap();
        assert_eq!(counts.attachments, 3);

        // All visible non-inline attachments ordered by date DESC, filename ASC, part_id ASC
        let all = store
            .list_attachments(ListAttachmentsQuery {
                category: Some(AttachmentCategory::All),
                account_id: None,
                query: None,
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();
        let names: Vec<&str> = all.iter().map(|a| a.filename.as_str()).collect();
        assert_eq!(
            names,
            vec!["invoice_100%_march.pdf", "assets.zip", "mockup.png"]
        );

        // Category filter
        let pdfs = store
            .list_attachments(ListAttachmentsQuery {
                category: Some(AttachmentCategory::PdfInvoice),
                account_id: None,
                query: None,
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();
        assert_eq!(pdfs.len(), 1);
        assert_eq!(pdfs[0].filename, "invoice_100%_march.pdf");
        assert_eq!(pdfs[0].category, AttachmentCategory::PdfInvoice);

        // Account filter
        let personal_only = store
            .list_attachments(ListAttachmentsQuery {
                category: None,
                account_id: Some(AccountId::new("personal")),
                query: None,
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();
        assert_eq!(personal_only.len(), 2);

        // Escaped LIKE query (`100%` must match literal `%`, not act as wildcard)
        let literal_pct = store
            .list_attachments(ListAttachmentsQuery {
                category: None,
                account_id: None,
                query: Some("100%".to_owned()),
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();
        assert_eq!(literal_pct.len(), 1);
        assert_eq!(literal_pct[0].filename, "invoice_100%_march.pdf");

        let no_wildcard_match = store
            .list_attachments(ListAttachmentsQuery {
                category: None,
                account_id: None,
                query: Some("mockup%png".to_owned()),
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();
        assert!(no_wildcard_match.is_empty());

        // Pagination
        let page2 = store
            .list_attachments(ListAttachmentsQuery {
                category: None,
                account_id: None,
                query: None,
                limit: 1,
                offset: 1,
            })
            .await
            .unwrap();
        assert_eq!(page2.len(), 1);
        assert_eq!(page2[0].filename, "assets.zip");

        // Deleting message cascades out of message_attachments
        store
            .delete_message(MessageId::new("work:INBOX:1"))
            .await
            .unwrap();
        let (_, counts_after_del) = store.smart_folder_counts().await.unwrap();
        assert_eq!(counts_after_del.attachments, 2);

        // Deleting account cleans up its attachments
        store
            .delete_account(AccountId::new("personal"))
            .await
            .unwrap();
        let (_, counts_after_acct) = store.smart_folder_counts().await.unwrap();
        assert_eq!(counts_after_acct.attachments, 0);
    }

    #[test]
    fn backfill_message_attachments_is_idempotent_and_uses_body_cache_key() {
        let mut conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        upsert_account(&mut conn, &sample_account()).unwrap();

        // Simulate a legacy v5 database row: messages.has_attachments = 1 + message_bodies.attachments_json,
        // with NO rows in message_attachments yet.
        let att_json = serde_json::to_string(&vec![
            AttachmentMeta {
                part_id: "1.2".to_owned(),
                filename: "receipt.pdf".to_owned(),
                content_type: "application/pdf".to_owned(),
                size_bytes: 8_192,
                content_id: None,
                is_inline: false,
            },
            AttachmentMeta {
                part_id: "1.3".to_owned(),
                filename: "sig.png".to_owned(),
                content_type: "image/png".to_owned(),
                size_bytes: 512,
                content_id: Some("cid-sig".to_owned()),
                is_inline: true,
            },
        ])
        .unwrap();

        conn.execute(
            "INSERT INTO messages (
                id, account_id, folder_path, uid, message_id_header, thread_id,
                subject, from_name, from_addr, date_ts, has_attachments
             ) VALUES (
                'work:INBOX:99', 'work', 'INBOX', 99, '<legacy-99@example.com>', 't-99',
                'Legacy Invoice', 'Vendor', 'billing@vendor.com', 1740000999, 1
             )",
            [],
        )
        .unwrap();
        conn.execute(
            "INSERT INTO message_bodies (
                account_id, message_id_key, text_body, html_body, attachments_json, cached_at_ts
             ) VALUES (
                'work', '<legacy-99@example.com>', 'body', NULL, ?1, 1740000999
             )",
            params![att_json],
        )
        .unwrap();

        let inserted_first = backfill_message_attachments_if_needed(&mut conn).unwrap();
        assert_eq!(inserted_first, 2);

        // Second call is an idempotent no-op
        let inserted_second = backfill_message_attachments_if_needed(&mut conn).unwrap();
        assert_eq!(inserted_second, 0);

        let items = list_attachments(
            &mut conn,
            &ListAttachmentsQuery {
                category: None,
                account_id: None,
                query: None,
                limit: 20,
                offset: 0,
            },
        )
        .unwrap();
        assert_eq!(items.len(), 1);
        assert_eq!(items[0].filename, "receipt.pdf");
        assert_eq!(items[0].category, AttachmentCategory::PdfInvoice);
        assert_eq!(items[0].message_id, MessageId::new("work:INBOX:99"));
    }

    #[test]
    fn reconcile_inline_cid_attachments_hides_cached_inline_images_and_clears_has_attachments() {
        let mut conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        upsert_account(&mut conn, &sample_account()).unwrap();

        let proton_atts = serde_json::to_string(&vec![
            AttachmentMeta {
                part_id: "0".to_owned(),
                filename: "logos-footer.png".to_owned(),
                content_type: "image/png".to_owned(),
                size_bytes: 5230,
                content_id: Some("90377afb6cfaf3afb659@mail.proton.me".to_owned()),
                is_inline: false,
            },
            AttachmentMeta {
                part_id: "1".to_owned(),
                filename: "facebook.png".to_owned(),
                content_type: "image/png".to_owned(),
                size_bytes: 1668,
                content_id: Some("91b06a6d262700d29a5c@mail.proton.me".to_owned()),
                is_inline: false,
            },
        ])
        .unwrap();
        let proton_html = r#"<html><img src="cid:90377afb6cfaf3afb659@mail.proton.me"><img src="cid:91b06a6d262700d29a5c@mail.proton.me"></html>"#;

        conn.execute(
            "INSERT INTO messages (
                id, account_id, folder_path, uid, message_id_header, thread_id,
                subject, from_name, from_addr, date_ts, has_attachments
             ) VALUES (
                'work:INBOX:5665', 'work', 'INBOX', 5665, '<proton-5665@mail.proton.me>', 't-5665',
                'You have 1 new message(s)', 'Proton', 'no-reply@mail.proton.me', 1740001000, 1
             )",
            [],
        )
        .unwrap();
        conn.execute(
            "INSERT INTO message_bodies (
                account_id, message_id_key, text_body, html_body, attachments_json, cached_at_ts
             ) VALUES (
                'work', '<proton-5665@mail.proton.me>', 'body', ?1, ?2, 1740001000
             )",
            params![proton_html, proton_atts],
        )
        .unwrap();
        for (pid, fname) in [("0", "logos-footer.png"), ("1", "facebook.png")] {
            conn.execute(
                "INSERT INTO message_attachments (
                    message_id, account_id, part_id, filename, content_type, size_bytes,
                    category, is_inline, sender_name, sender_addr, subject, message_date_ts
                 ) VALUES (
                    'work:INBOX:5665', 'work', ?1, ?2, 'image/png', 2000,
                    'images', 0, 'Proton', 'no-reply@mail.proton.me', 'You have 1 new message(s)', 1740001000
                 )",
                params![pid, fname],
            )
            .unwrap();
        }

        let reconciled_first = reconcile_inline_cid_attachments(&mut conn).unwrap();
        assert_eq!(reconciled_first, 2);
        let reconciled_second = reconcile_inline_cid_attachments(&mut conn).unwrap();
        assert_eq!(reconciled_second, 0);

        let items = list_attachments(
            &mut conn,
            &ListAttachmentsQuery {
                category: None,
                account_id: None,
                query: None,
                limit: 20,
                offset: 0,
            },
        )
        .unwrap();
        assert!(
            items.is_empty(),
            "inline CID images must not appear in Attachments Hub"
        );

        let has_att: i32 = conn
            .query_row(
                "SELECT has_attachments FROM messages WHERE id = 'work:INBOX:5665'",
                [],
                |r| r.get(0),
            )
            .unwrap();
        assert_eq!(
            has_att, 0,
            "has_attachments must be cleared when only inline CID images existed"
        );
    }

    #[tokio::test]
    async fn upsert_message_persists_attachment_only_body_and_preserves_attachments_json_on_conflict()
     {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let mut msg = make_attachment_msg(
            "work:INBOX:501",
            "work",
            "INBOX",
            501,
            "Scan attached",
            Some("Scanner"),
            "scanner@office.example",
            1_740_100_000,
            false,
            vec![AttachmentMeta {
                part_id: "1.1".to_owned(),
                filename: "scan.pdf".to_owned(),
                content_type: "application/pdf".to_owned(),
                size_bytes: 16_384,
                content_id: None,
                is_inline: false,
            }],
        );
        msg.text_body = String::new();
        msg.html_body = None;

        store.upsert_message(msg.clone()).await.unwrap();

        // Attachment-only email must have its attachments persisted in message_bodies
        let detail = store
            .get_message_detail(MessageId::new("work:INBOX:501"), false, true)
            .await
            .unwrap();
        assert_eq!(detail.attachments.len(), 1);
        assert_eq!(detail.attachments[0].filename, "scan.pdf");

        // Subsequent body/header update with empty attachments vec must NOT wipe message_bodies.attachments_json
        let mut resync = msg;
        resync.text_body = "Added plain text".to_owned();
        resync.attachments = vec![];
        store.upsert_message(resync).await.unwrap();

        let detail_after = store
            .get_message_detail(MessageId::new("work:INBOX:501"), false, true)
            .await
            .unwrap();
        assert_eq!(detail_after.text_body, "Added plain text");
        assert_eq!(detail_after.attachments.len(), 1);
        assert_eq!(detail_after.attachments[0].filename, "scan.pdf");
    }

    #[tokio::test]
    async fn attachments_dedup_multi_folder_exclude_trashed_siblings_and_localized_folders() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let pdf_att = |part_id: &str, name: &str| AttachmentMeta {
            part_id: part_id.to_owned(),
            filename: name.to_owned(),
            content_type: "application/pdf".to_owned(),
            size_bytes: 20_480,
            content_id: None,
            is_inline: false,
        };

        // (a) Multi-folder Gmail duplicate: same message_id_header in [Gmail]/All Mail, INBOX (canonical), and non-canonical synthetic ID
        let mut all_mail_copy = make_attachment_msg(
            "work:[Gmail]/All Mail:700",
            "work",
            "[Gmail]/All Mail",
            700,
            "Quarterly Invoice",
            Some("Acme"),
            "billing@acme.io",
            1_740_200_100,
            false,
            vec![pdf_att("1.2", "q1_invoice.pdf")],
        );
        all_mail_copy.message_id_header = Some("<dup-invoice@acme.io>".to_owned());

        let mut inbox_canonical = make_attachment_msg(
            "work:INBOX:701",
            "work",
            "INBOX",
            701,
            "Quarterly Invoice",
            Some("Acme"),
            "billing@acme.io",
            1_740_200_100,
            false,
            vec![pdf_att("1.2", "q1_invoice.pdf")],
        );
        inbox_canonical.message_id_header = Some("<dup-invoice@acme.io>".to_owned());

        let mut synthetic_copy = make_attachment_msg(
            "synthetic-dup-id",
            "work",
            "INBOX",
            702,
            "Quarterly Invoice",
            Some("Acme"),
            "billing@acme.io",
            1_740_200_200,
            false,
            vec![pdf_att("1.2", "q1_invoice.pdf")],
        );
        synthetic_copy.message_id_header = Some("<dup-invoice@acme.io>".to_owned());

        store.upsert_message(all_mail_copy).await.unwrap();
        store.upsert_message(inbox_canonical).await.unwrap();
        store.upsert_message(synthetic_copy).await.unwrap();

        // (b) Trashed sibling exclusion: message in [Gmail]/All Mail whose sibling is in [Gmail]/Trash
        let mut all_mail_trashed = make_attachment_msg(
            "work:[Gmail]/All Mail:800",
            "work",
            "[Gmail]/All Mail",
            800,
            "Deleted Receipt",
            Some("Shop"),
            "shop@example.com",
            1_740_200_300,
            false,
            vec![pdf_att("2.1", "trashed_sibling.pdf")],
        );
        all_mail_trashed.message_id_header = Some("  <trashed-sib@example.com>  ".to_owned());

        let mut trash_sibling = make_attachment_msg(
            "work:[Gmail]/Trash:801",
            "work",
            "[Gmail]/Trash",
            801,
            "Deleted Receipt",
            Some("Shop"),
            "shop@example.com",
            1_740_200_300,
            false,
            vec![pdf_att("2.1", "trashed_sibling.pdf")],
        );
        trash_sibling.message_id_header = Some("<trashed-sib@example.com>".to_owned());

        store.upsert_message(all_mail_trashed).await.unwrap();
        store.upsert_message(trash_sibling).await.unwrap();

        // (c) Localized Trash / Bin / Drafts folders WITHOUT `folders` table special_use entries -> MUST be excluded
        for (idx, (folder, fname)) in [
            ("废纸篓", "feizhilou.pdf"),
            ("[Gmail]/Bin", "gmail_bin.pdf"),
            ("Bin", "root_bin.pdf"),
            ("INBOX.Bin", "dot_bin.pdf"),
            ("草稿箱", "caogao.pdf"),
            ("已删除邮件", "yishanchu.pdf"),
            ("Deleted Items", "deleted_items.pdf"),
        ]
        .iter()
        .enumerate()
        {
            let uid = 900 + idx as u32;
            let id = format!("work:{folder}:{uid}");
            store
                .upsert_message(make_attachment_msg(
                    &id,
                    "work",
                    folder,
                    uid,
                    "Hidden folder doc",
                    Some("User"),
                    "u@example.com",
                    1_740_200_400 + idx as i64,
                    false,
                    vec![pdf_att("3.1", fname)],
                ))
                .await
                .unwrap();
        }

        // Control: custom folder containing "bin" substring (`Archive/Binary`) MUST NOT be excluded
        store
            .upsert_message(make_attachment_msg(
                "work:Archive/Binary:950",
                "work",
                "Archive/Binary",
                950,
                "Release artifact",
                Some("CI"),
                "ci@example.com",
                1_740_200_050,
                false,
                vec![pdf_att("4.1", "release_notes.pdf")],
            ))
            .await
            .unwrap();

        let (_, counts) = store.smart_folder_counts().await.unwrap();
        let listed = store
            .list_attachments(ListAttachmentsQuery {
                category: Some(AttachmentCategory::All),
                account_id: None,
                query: None,
                limit: 50,
                offset: 0,
            })
            .await
            .unwrap();

        assert_eq!(counts.attachments, 2);
        assert_eq!(listed.len(), 2);
        assert_eq!(listed[0].filename, "q1_invoice.pdf");
        assert_eq!(
            listed[0].message_id,
            MessageId::new("work:INBOX:701"),
            "dedup must prefer canonical server UID in INBOX over All Mail and synthetic IDs"
        );
        assert_eq!(listed[1].filename, "release_notes.pdf");
    }

    fn make_pdf_att(part_id: &str, filename: &str) -> AttachmentMeta {
        AttachmentMeta {
            part_id: part_id.to_owned(),
            filename: filename.to_owned(),
            content_type: "application/pdf".to_owned(),
            size_bytes: 12_345,
            is_inline: false,
            content_id: None,
        }
    }

    #[tokio::test]
    async fn briefing_and_rag_collect_candidates_excludes_trash_drafts_junk_dedups_and_orders() {
        let store = Store::open_in_memory().unwrap();
        let now_ts = 1_740_300_000i64;
        let acct = sample_account();
        let work = acct.id.clone();
        store.upsert_account(acct).await.unwrap();
        store
            .upsert_folders(
                work.clone(),
                vec![
                    FolderInfo {
                        account_id: work.clone(),
                        path: FolderPath::new("INBOX"),
                        display_name: "Inbox".to_owned(),
                        special_use: SpecialUse::Inbox,
                        unread_count: 0,
                        total_count: 0,
                    },
                    FolderInfo {
                        account_id: work.clone(),
                        path: FolderPath::new("CustomJunk"),
                        display_name: "Custom Junk".to_owned(),
                        special_use: SpecialUse::Junk,
                        unread_count: 0,
                        total_count: 0,
                    },
                    FolderInfo {
                        account_id: work.clone(),
                        path: FolderPath::new("[Gmail]/Trash"),
                        display_name: "Trash".to_owned(),
                        special_use: SpecialUse::Trash,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        // 1. Old needs_reply message (outside 24h window, still MUST be included & ranked first)
        let mut urgent = make_attachment_msg(
            "work:INBOX:1",
            "work",
            "INBOX",
            1,
            "Need Q2 sign-off",
            Some("Alice"),
            "alice@work.io",
            now_ts - 72 * 3600,
            false,
            vec![make_pdf_att("1.1", "q2_plan.pdf")],
        );
        urgent.needs_reply = true;
        urgent.text_body = "x".repeat(650); // verify excerpt is bounded <= 500 chars
        store.upsert_message(urgent).await.unwrap();

        // 2. Due follow-up message (outside 24h window, included & ranked after needs_reply)
        let mut due_fu = make_attachment_msg(
            "work:INBOX:2",
            "work",
            "INBOX",
            2,
            "Follow up with legal",
            Some("Bob"),
            "bob@work.io",
            now_ts - 48 * 3600,
            false,
            vec![],
        );
        due_fu.follow_up_at_ts = Some(now_ts - 3600);
        due_fu.is_read = true;
        store.upsert_message(due_fu).await.unwrap();

        // 3. Recent unread message with multi-folder duplicate in All Mail
        let mut recent_inbox = make_attachment_msg(
            "work:INBOX:3",
            "work",
            "INBOX",
            3,
            "Stripe Invoice #4092",
            Some("Stripe"),
            "billing@stripe.com",
            now_ts - 3600,
            false,
            vec![make_pdf_att("3.1", "stripe_inv_4092.pdf")],
        );
        recent_inbox.message_id_header = Some("<dup-brief@stripe.com>".to_owned());
        let mut recent_all = make_attachment_msg(
            "work:[Gmail]/All Mail:30",
            "work",
            "[Gmail]/All Mail",
            30,
            "Stripe Invoice #4092",
            Some("Stripe"),
            "billing@stripe.com",
            now_ts - 3600,
            false,
            vec![make_pdf_att("3.1", "stripe_inv_4092.pdf")],
        );
        recent_all.message_id_header = Some("<dup-brief@stripe.com>".to_owned());
        store.upsert_message(recent_all).await.unwrap();
        store.upsert_message(recent_inbox).await.unwrap();

        // 4. Old read message with no flags -> outside 24h window -> MUST be excluded
        let mut old_plain = make_attachment_msg(
            "work:INBOX:4",
            "work",
            "INBOX",
            4,
            "Old newsletter",
            Some("News"),
            "news@example.com",
            now_ts - 100 * 3600,
            false,
            vec![],
        );
        old_plain.is_read = true;
        store.upsert_message(old_plain).await.unwrap();

        // 5. Draft, Junk, localized Trash, and trashed sibling -> ALL MUST be excluded
        let draft = make_attachment_msg(
            "work:INBOX:5",
            "work",
            "INBOX",
            5,
            "Unfinished draft",
            Some("Me"),
            "me@work.io",
            now_ts - 60,
            true,
            vec![],
        );
        let junk = make_attachment_msg(
            "work:CustomJunk:6",
            "work",
            "CustomJunk",
            6,
            "Spam offer",
            Some("Spammer"),
            "spam@bad.example",
            now_ts - 60,
            false,
            vec![],
        );
        let zh_junk = make_attachment_msg(
            "work:垃圾邮件:7",
            "work",
            "垃圾邮件",
            7,
            "广告推广",
            Some("Promo"),
            "promo@bad.example",
            now_ts - 60,
            false,
            vec![],
        );
        let mut trashed_all = make_attachment_msg(
            "work:[Gmail]/All Mail:8",
            "work",
            "[Gmail]/All Mail",
            8,
            "Trashed copy",
            Some("Shop"),
            "shop@example.com",
            now_ts - 60,
            false,
            vec![],
        );
        trashed_all.message_id_header = Some("<trashed-brief@example.com>".to_owned());
        let mut trashed_bin = make_attachment_msg(
            "work:[Gmail]/Trash:9",
            "work",
            "[Gmail]/Trash",
            9,
            "Trashed copy",
            Some("Shop"),
            "shop@example.com",
            now_ts - 60,
            false,
            vec![],
        );
        trashed_bin.message_id_header = Some("<trashed-brief@example.com>".to_owned());

        for msg in [draft, junk, zh_junk, trashed_all, trashed_bin] {
            store.upsert_message(msg).await.unwrap();
        }

        let candidates = store
            .collect_briefing_candidates(24, now_ts, 20)
            .await
            .unwrap();

        assert_eq!(candidates.len(), 3, "got {candidates:?}");
        assert_eq!(candidates[0].message_id, MessageId::new("work:INBOX:1"));
        assert!(candidates[0].excerpt.chars().count() <= 500);
        assert_eq!(candidates[0].attachment_names, vec!["q2_plan.pdf"]);
        assert_eq!(candidates[1].message_id, MessageId::new("work:INBOX:2"));
        assert_eq!(candidates[2].message_id, MessageId::new("work:INBOX:3"));
        assert_eq!(candidates[2].attachment_names, vec!["stripe_inv_4092.pdf"]);
    }

    #[tokio::test]
    async fn briefing_and_rag_retrieve_context_handles_fts5_cjk_attachments_intents_and_fallback() {
        let store = Store::open_in_memory().unwrap();
        let now_ts = 1_740_300_000i64;
        store.upsert_account(sample_account()).await.unwrap();

        // 1. Chinese sender + PDF attachment
        let mut lin_msg = make_attachment_msg(
            "work:INBOX:101",
            "work",
            "INBOX",
            101,
            "Q2 产品路线图更新",
            Some("林知遥"),
            "lin@studio.cn",
            now_ts - 1800,
            false,
            vec![make_pdf_att("1.1", "Q2_产品报价单.pdf")],
        );
        lin_msg.text_body = "你好，附件是最新版本的季度产品报价单，请查收。".to_owned();
        store.upsert_message(lin_msg).await.unwrap();

        // 2. Billing / 2-char CJK invoice email
        let mut inv_msg = make_attachment_msg(
            "work:INBOX:102",
            "work",
            "INBOX",
            102,
            "二月云服务发票已开具",
            Some("Cloud Billing"),
            "billing@cloud.cn",
            now_ts - 3600,
            false,
            vec![make_pdf_att("2.1", "feb_invoice_2026.pdf")],
        );
        inv_msg.text_body = "您的电子发票金额为 1280 元，请下载附件。".to_owned();
        store.upsert_message(inv_msg).await.unwrap();

        // 3. Needs-reply English email
        let mut reply_msg = make_attachment_msg(
            "work:INBOX:103",
            "work",
            "INBOX",
            103,
            "Can we confirm Friday's architecture review?",
            Some("Marcus"),
            "marcus@partner.io",
            now_ts - 7200,
            false,
            vec![],
        );
        reply_msg.needs_reply = true;
        reply_msg.text_body = "Let me know if 2pm works for you.".to_owned();
        store.upsert_message(reply_msg).await.unwrap();

        // 4. Trashed copy mentioning 林知遥 -> MUST NOT be returned
        let trashed_lin = make_attachment_msg(
            "work:已删除邮件:104",
            "work",
            "已删除邮件",
            104,
            "林知遥旧附件",
            Some("林知遥"),
            "lin@studio.cn",
            now_ts - 60,
            false,
            vec![make_pdf_att("4.1", "old_deleted.pdf")],
        );
        store.upsert_message(trashed_lin).await.unwrap();

        // Query A: Chinese entity + attachment intent
        let res_lin = store
            .retrieve_inbox_rag_context("林知遥发了什么附件？".to_owned(), None, 5)
            .await
            .unwrap();
        assert!(!res_lin.is_empty());
        assert_eq!(res_lin[0].message_id, MessageId::new("work:INBOX:101"));
        assert!(
            res_lin
                .iter()
                .all(|c| c.message_id != MessageId::new("work:已删除邮件:104"))
        );

        // Query B: 2-char CJK billing query ("发票")
        let res_inv = store
            .retrieve_inbox_rag_context("最近有哪些发票？".to_owned(), None, 5)
            .await
            .unwrap();
        assert!(!res_inv.is_empty());
        assert_eq!(res_inv[0].message_id, MessageId::new("work:INBOX:102"));

        // Query C: Attachment filename match ("feb_invoice_2026")
        let res_att = store
            .retrieve_inbox_rag_context("Where is feb_invoice_2026?".to_owned(), None, 5)
            .await
            .unwrap();
        assert!(!res_att.is_empty());
        assert_eq!(res_att[0].message_id, MessageId::new("work:INBOX:102"));

        // Query D: Reply intent boost
        let res_reply = store
            .retrieve_inbox_rag_context("What emails need a reply?".to_owned(), None, 5)
            .await
            .unwrap();
        assert!(!res_reply.is_empty());
        assert_eq!(res_reply[0].message_id, MessageId::new("work:INBOX:103"));

        // Query E: Broad / zero-keyword-hit fallback returns recent non-trash emails (<= 8)
        let res_fallback = store
            .retrieve_inbox_rag_context("zzzznonexistenttoken999".to_owned(), None, 10)
            .await
            .unwrap();
        assert_eq!(res_fallback.len(), 3);
        assert_eq!(res_fallback[0].message_id, MessageId::new("work:INBOX:101"));

        // Query F: Account filter isolates results to the requested account
        store.upsert_account(personal_account()).await.unwrap();
        let personal_msg = make_attachment_msg(
            "personal:INBOX:201",
            "personal",
            "INBOX",
            201,
            "林知遥私人聚餐",
            Some("林知遥"),
            "lin@personal.cn",
            now_ts - 300,
            false,
            vec![],
        );
        store.upsert_message(personal_msg).await.unwrap();

        let res_personal = store
            .retrieve_inbox_rag_context("林知遥".to_owned(), Some(AccountId::new("personal")), 5)
            .await
            .unwrap();
        assert_eq!(res_personal.len(), 1);
        assert_eq!(
            res_personal[0].message_id,
            MessageId::new("personal:INBOX:201")
        );
    }

    #[tokio::test]
    async fn retrieve_inbox_rag_context_isolates_entity_queries_expands_billing_and_prefilters_fts()
    {
        let store = Store::open_in_memory().unwrap();
        let now_ts = 1_740_300_000i64;
        store.upsert_account(sample_account()).await.unwrap();

        // 1. 林知遥 emails (both with attachments)
        let mut lin_1 = make_attachment_msg(
            "work:INBOX:201",
            "work",
            "INBOX",
            201,
            "Re: Plume macOS 原生客户端视觉与交互定稿评审",
            Some("林知遥"),
            "zhiyao.lin@studio.example.com",
            now_ts - 900,
            false,
            vec![make_pdf_att("1.1", "Plume-HIG-Checklist.txt")],
        );
        lin_1.needs_reply = true;
        lin_1.text_body = "附件是更新后的图标规范与快捷键对照表。".to_owned();
        store.upsert_message(lin_1).await.unwrap();

        let mut lin_2 = make_attachment_msg(
            "work:INBOX:200",
            "work",
            "INBOX",
            200,
            "Plume macOS 原生客户端视觉与交互定稿评审",
            Some("林知遥"),
            "zhiyao.lin@studio.example.com",
            now_ts - 14_400,
            false,
            vec![make_pdf_att("1.2", "Plume-Icon-Preview.png")],
        );
        lin_2.is_read = true;
        lin_2.text_body = "我整理了首版 macOS SwiftUI 界面走查清单。".to_owned();
        store.upsert_message(lin_2).await.unwrap();

        // 2. Unrelated Stripe receipt with PDF attachment
        let mut stripe = make_attachment_msg(
            "work:INBOX:110",
            "work",
            "INBOX",
            110,
            "Your Stripe receipt for December 2026",
            Some("Stripe Billing"),
            "billing@stripe.com",
            now_ts - 3_900,
            false,
            vec![make_pdf_att("2.1", "Stripe-Receipt-2026-12.pdf")],
        );
        stripe.is_read = true;
        stripe.text_body = "Thank you for your payment of $49.00.".to_owned();
        store.upsert_message(stripe).await.unwrap();

        // 3. Unrelated CloudOps renewal quote (no 'invoice'/'bill' in subject, only 'Renewal Quote' + billing sender + invoice PDF)
        let mut cloudops = make_attachment_msg(
            "work:INBOX:203",
            "work",
            "INBOX",
            203,
            "Q1 Cloud Infrastructure Renewal Quote",
            Some("CloudOps Billing"),
            "billing@cloudops.io",
            now_ts - 86_400,
            false,
            vec![make_pdf_att("3.1", "CloudOps-Q1-Invoice-2026.pdf")],
        );
        cloudops.is_read = true;
        cloudops.text_body =
            "Please review the attached Q1 renewal quote before Friday.".to_owned();
        store.upsert_message(cloudops).await.unwrap();

        // A. Entity + attachment intent MUST NOT be polluted by unrelated attachment emails
        let res_lin = store
            .retrieve_inbox_rag_context("林知遥发了什么附件？".to_owned(), None, 10)
            .await
            .unwrap();
        let lin_ids: Vec<&str> = res_lin.iter().map(|c| c.message_id.as_str()).collect();
        assert_eq!(
            lin_ids,
            vec!["work:INBOX:201", "work:INBOX:200"],
            "entity query must NOT be diluted by Stripe/CloudOps attachment emails, got: {lin_ids:?}"
        );

        // B. Billing intent query ("最近有哪些发票或账单？") MUST find BOTH Stripe and CloudOps
        let res_bills = store
            .retrieve_inbox_rag_context("最近有哪些发票或账单？".to_owned(), None, 10)
            .await
            .unwrap();
        let bill_ids: Vec<&str> = res_bills.iter().map(|c| c.message_id.as_str()).collect();
        assert!(
            bill_ids.contains(&"work:INBOX:110") && bill_ids.contains(&"work:INBOX:203"),
            "expected both Stripe (110) and CloudOps (203) for billing query, got: {bill_ids:?}"
        );
        assert!(
            !bill_ids.contains(&"work:INBOX:201") && !bill_ids.contains(&"work:INBOX:200"),
            "non-billing emails must not appear in billing query, got: {bill_ids:?}"
        );

        // C. FTS5 pre-filter: 65 trashed messages matching a keyword must not crowd out a visible inbox match
        for i in 0..65u32 {
            let mut trash_msg = make_attachment_msg(
                &format!("work:Trash:{}", 500 + i),
                "work",
                "Trash",
                500 + i,
                "ProjectOrion archived thread",
                Some("Old Bot"),
                "bot@example.com",
                now_ts - 10 - i as i64,
                false,
                vec![],
            );
            trash_msg.text_body = "ProjectOrion noisy trashed copy".to_owned();
            store.upsert_message(trash_msg).await.unwrap();
        }
        let mut live_orion = make_attachment_msg(
            "work:INBOX:900",
            "work",
            "INBOX",
            900,
            "ProjectOrion final signoff",
            Some("Alice"),
            "alice@example.com",
            now_ts - 500_000,
            false,
            vec![],
        );
        live_orion.text_body = "ProjectOrion live visible message".to_owned();
        store.upsert_message(live_orion).await.unwrap();

        let res_orion = store
            .retrieve_inbox_rag_context("ProjectOrion".to_owned(), None, 5)
            .await
            .unwrap();
        assert_eq!(res_orion.len(), 1);
        assert_eq!(res_orion[0].message_id, MessageId::new("work:INBOX:900"));
    }

    #[tokio::test]
    async fn pinned_messages_sort_first_and_vip_filter_and_search_work_end_to_end() {
        let dir =
            std::env::temp_dir().join(format!("plume-pin-vip-{}", uuid::Uuid::new_v4().simple()));
        std::fs::create_dir_all(&dir).unwrap();
        let store = Store::open(&dir.join("test.db")).unwrap();
        let now = 1_767_000_000i64;

        let acct = AccountConfig {
            id: AccountId::new("work"),
            display_name: "Work".to_owned(),
            email: EmailAddress::new(None, "me@work.example"),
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
        };
        store.upsert_account(acct).await.unwrap();

        let older_vip = make_attachment_msg(
            "work:INBOX:1",
            "work",
            "INBOX",
            1,
            "Quarterly Architecture Review",
            Some("Lin"),
            "lin@work.example",
            now - 3600,
            false,
            vec![],
        );
        let newer_regular = make_attachment_msg(
            "work:INBOX:2",
            "work",
            "INBOX",
            2,
            "Status Update",
            Some("Bob"),
            "bob@work.example",
            now - 60,
            false,
            vec![],
        );
        store.upsert_message(older_vip).await.unwrap();
        store.upsert_message(newer_regular).await.unwrap();

        // Mark older message pinned and sender VIP
        let pinned_summary = store
            .set_message_flags(
                MessageId::new("work:INBOX:1"),
                MessageFlagsUpdate {
                    pinned: Some(true),
                    ..Default::default()
                },
            )
            .await
            .unwrap();
        assert!(pinned_summary.is_pinned);

        let vip_pref = store
            .set_sender_vip("LIN@work.example".to_owned(), true, now)
            .await
            .unwrap()
            .expect("vip preference stored");
        assert_eq!(vip_pref.is_vip, Some(true));

        // 1. Unified inbox sorts pinned message before newer unpinned message
        let listed = store
            .list_messages(ListMessagesQuery {
                smart_folder: Some(SmartFolder::UnifiedInbox),
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: None,
                label_id: None,
                limit: 20,
                offset: 0,
            })
            .await
            .unwrap();
        assert_eq!(listed.len(), 2);
        assert_eq!(listed[0].id.as_str(), "work:INBOX:1");
        assert!(listed[0].is_pinned);
        assert!(listed[0].is_vip);

        // 2. category_filter = "vip" and SmartFolderCounts.inbox_vip reflect VIP state
        let vip_only = store
            .list_messages(ListMessagesQuery {
                smart_folder: Some(SmartFolder::UnifiedInbox),
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: Some("vip".to_owned()),
                label_id: None,
                limit: 20,
                offset: 0,
            })
            .await
            .unwrap();
        assert_eq!(vip_only.len(), 1);
        assert_eq!(vip_only[0].id.as_str(), "work:INBOX:1");

        let (_, counts) = store.smart_folder_counts().await.unwrap();
        assert_eq!(counts.inbox_vip, 1);

        // 3. Search 2.0 supports both is:pinned and is:vip
        let found = store
            .search_messages("is:pinned is:vip".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(found.len(), 1);
        assert_eq!(found[0].id.as_str(), "work:INBOX:1");

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn saved_searches_crud_validation_and_ordering() {
        let store = Store::open_in_memory().unwrap();

        // Empty name or query rejected
        let err_name = store
            .upsert_saved_search(
                SavedSearch {
                    id: String::new(),
                    name: "   ".to_owned(),
                    query: "is:unread".to_owned(),
                    icon: String::new(),
                    color: String::new(),
                    position: 0,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_700_000_000,
            )
            .await
            .unwrap_err();
        assert!(matches!(err_name, StoreError::InvalidState(_)));

        let err_query = store
            .upsert_saved_search(
                SavedSearch {
                    id: String::new(),
                    name: "Unread".to_owned(),
                    query: "   ".to_owned(),
                    icon: String::new(),
                    color: String::new(),
                    position: 0,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_700_000_000,
            )
            .await
            .unwrap_err();
        assert!(matches!(err_query, StoreError::InvalidState(_)));

        // Insert with blank id generates UUID and defaults icon/color
        let s1 = store
            .upsert_saved_search(
                SavedSearch {
                    id: String::new(),
                    name: "  VIP Unread  ".to_owned(),
                    query: "  is:vip is:unread ".to_owned(),
                    icon: String::new(),
                    color: "unknown-color".to_owned(),
                    position: 2,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_700_000_100,
            )
            .await
            .unwrap();
        assert!(!s1.id.is_empty());
        assert_eq!(s1.name, "VIP Unread");
        assert_eq!(s1.query, "is:vip is:unread");
        assert_eq!(s1.icon, "bookmark.fill");
        assert_eq!(s1.color, "indigo");
        assert_eq!(s1.created_at_ts, 1_700_000_100);

        let s2 = store
            .upsert_saved_search(
                SavedSearch {
                    id: "view-invoices".to_owned(),
                    name: "Invoices".to_owned(),
                    query: "has:attachment category:updates".to_owned(),
                    icon: "doc.text.fill".to_owned(),
                    color: "teal".to_owned(),
                    position: 1,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_700_000_200,
            )
            .await
            .unwrap();
        assert_eq!(s2.id, "view-invoices");
        assert_eq!(s2.color, "teal");

        // Ordered by position ASC
        let listed = store.list_saved_searches().await.unwrap();
        assert_eq!(listed.len(), 2);
        assert_eq!(listed[0].id, "view-invoices");
        assert_eq!(listed[1].id, s1.id);

        // Update preserves created_at_ts
        let updated = store
            .upsert_saved_search(
                SavedSearch {
                    id: s1.id.clone(),
                    name: "VIP Focus".to_owned(),
                    query: "is:vip".to_owned(),
                    icon: "crown.fill".to_owned(),
                    color: "amber".to_owned(),
                    position: 0,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_700_000_500,
            )
            .await
            .unwrap();
        assert_eq!(updated.created_at_ts, 1_700_000_100);
        assert_eq!(updated.updated_at_ts, 1_700_000_500);
        assert_eq!(updated.color, "amber");

        // Delete
        assert!(store.delete_saved_search(s1.id.clone()).await.unwrap());
        assert!(!store.delete_saved_search(s1.id).await.unwrap());
        assert_eq!(store.list_saved_searches().await.unwrap().len(), 1);
    }

    #[tokio::test]
    async fn reply_templates_crud_shortcut_normalization_and_usage_ordering() {
        let store = Store::open_in_memory().unwrap();

        // Empty title or body rejected
        assert!(matches!(
            store
                .upsert_reply_template(
                    ReplyTemplate {
                        id: String::new(),
                        title: "  ".to_owned(),
                        shortcut: "/ack".to_owned(),
                        body: "Hello".to_owned(),
                        usage_count: 0,
                        created_at_ts: 0,
                        updated_at_ts: 0,
                    },
                    1_700_000_000,
                )
                .await
                .unwrap_err(),
            StoreError::InvalidState(_)
        ));
        assert!(matches!(
            store
                .upsert_reply_template(
                    ReplyTemplate {
                        id: String::new(),
                        title: "Ack".to_owned(),
                        shortcut: "/ack".to_owned(),
                        body: "   ".to_owned(),
                        usage_count: 0,
                        created_at_ts: 0,
                        updated_at_ts: 0,
                    },
                    1_700_000_000,
                )
                .await
                .unwrap_err(),
            StoreError::InvalidState(_)
        ));

        let t1 = store
            .upsert_reply_template(
                ReplyTemplate {
                    id: String::new(),
                    title: "  Quick Ack ".to_owned(),
                    shortcut: "  /ACK  ".to_owned(),
                    body: "Hi {{sender_name}}, received!".to_owned(),
                    usage_count: 0,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_700_000_100,
            )
            .await
            .unwrap();
        assert!(!t1.id.is_empty());
        assert_eq!(t1.title, "Quick Ack");
        assert_eq!(t1.shortcut, "ack");

        let t2 = store
            .upsert_reply_template(
                ReplyTemplate {
                    id: "tpl-meet".to_owned(),
                    title: "Meeting".to_owned(),
                    shortcut: "//Meet".to_owned(),
                    body: "Let's meet tomorrow.".to_owned(),
                    usage_count: 0,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_700_000_200,
            )
            .await
            .unwrap();
        assert_eq!(t2.shortcut, "meet");

        // Record use on t1 -> t1 rises above t2
        let used = store
            .record_reply_template_use(t1.id.clone(), 1_700_000_300)
            .await
            .unwrap();
        assert_eq!(used.usage_count, 1);
        assert_eq!(used.updated_at_ts, 1_700_000_300);

        let listed = store.list_reply_templates().await.unwrap();
        assert_eq!(listed.len(), 2);
        assert_eq!(listed[0].id, t1.id);
        assert_eq!(listed[1].id, "tpl-meet");

        // Recording use on missing id returns NotFound
        assert!(matches!(
            store
                .record_reply_template_use("non-existent".to_owned(), 1_700_000_400)
                .await
                .unwrap_err(),
            StoreError::NotFound(_)
        ));

        // Delete
        assert!(
            store
                .delete_reply_template("tpl-meet".to_owned())
                .await
                .unwrap()
        );
        assert!(
            !store
                .delete_reply_template("tpl-meet".to_owned())
                .await
                .unwrap()
        );
    }

    #[tokio::test]
    async fn sender_profile_aggregates_visible_messages_attachments_and_flags() {
        let store = Store::open_in_memory().unwrap();
        let acct = sample_account();
        store.upsert_account(acct.clone()).await.unwrap();
        store
            .upsert_folders(
                acct.id.clone(),
                vec![
                    FolderInfo {
                        account_id: acct.id.clone(),
                        path: FolderPath::new("INBOX"),
                        display_name: "Inbox".to_owned(),
                        special_use: SpecialUse::Inbox,
                        unread_count: 0,
                        total_count: 0,
                    },
                    FolderInfo {
                        account_id: acct.id.clone(),
                        path: FolderPath::new("Trash"),
                        display_name: "Trash".to_owned(),
                        special_use: SpecialUse::Trash,
                        unread_count: 0,
                        total_count: 0,
                    },
                    FolderInfo {
                        account_id: acct.id.clone(),
                        path: FolderPath::new("Drafts"),
                        display_name: "Drafts".to_owned(),
                        special_use: SpecialUse::Drafts,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        let make_msg = |uid: u32,
                        folder: &str,
                        ts: i64,
                        is_read: bool,
                        is_draft: bool,
                        name: Option<&str>,
                        atts: Vec<AttachmentMeta>| {
            UpsertMessageInput {
                id: MessageId::new(format!("work:{folder}:{uid}")),
                account_id: acct.id.clone(),
                folder_path: FolderPath::new(folder),
                uid: MessageUid(uid),
                message_id_header: None,
                thread_id: format!("t-{uid}"),
                in_reply_to: None,
                references: vec![],
                subject: format!("Subject {uid}"),
                from_name: name.map(str::to_owned),
                from_addr: "Bob@Example.com".to_owned(),
                to: vec![],
                cc: vec![],
                date_ts: ts,
                snippet: "snippet".to_owned(),
                text_body: "body".to_owned(),
                html_body: None,
                attachments: atts,
                is_read,
                is_starred: false,
                is_draft,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 256,
            }
        };

        // Visible msg 1 (older, read, 1 non-inline + 1 inline attachment)
        store
            .upsert_message(make_msg(
                1,
                "INBOX",
                1_700_000_100,
                true,
                false,
                Some("Bob Old"),
                vec![
                    AttachmentMeta {
                        part_id: "p1".to_owned(),
                        filename: "invoice.pdf".to_owned(),
                        content_type: "application/pdf".to_owned(),
                        size_bytes: 1000,
                        content_id: None,
                        is_inline: false,
                    },
                    AttachmentMeta {
                        part_id: "p2".to_owned(),
                        filename: "logo.png".to_owned(),
                        content_type: "image/png".to_owned(),
                        size_bytes: 200,
                        content_id: Some("cid:logo".to_owned()),
                        is_inline: true,
                    },
                ],
            ))
            .await
            .unwrap();

        // Visible msg 2 (newer, unread, 1 non-inline attachment)
        store
            .upsert_message(make_msg(
                2,
                "INBOX",
                1_700_000_500,
                false,
                false,
                Some("Bob Latest"),
                vec![AttachmentMeta {
                    part_id: "p1".to_owned(),
                    filename: "spec.docx".to_owned(),
                    content_type: "application/octet-stream".to_owned(),
                    size_bytes: 2048,
                    content_id: None,
                    is_inline: false,
                }],
            ))
            .await
            .unwrap();

        // Excluded: Trash message with attachment
        store
            .upsert_message(make_msg(
                3,
                "Trash",
                1_700_000_900,
                false,
                false,
                Some("Bob Trash"),
                vec![AttachmentMeta {
                    part_id: "p1".to_owned(),
                    filename: "deleted.pdf".to_owned(),
                    content_type: "application/pdf".to_owned(),
                    size_bytes: 500,
                    content_id: None,
                    is_inline: false,
                }],
            ))
            .await
            .unwrap();

        // Excluded: Draft message
        store
            .upsert_message(make_msg(
                4,
                "Drafts",
                1_700_000_950,
                false,
                true,
                Some("Bob Draft"),
                vec![],
            ))
            .await
            .unwrap();

        store
            .set_sender_vip("bob@example.com".to_owned(), true, 1_700_001_000)
            .await
            .unwrap();
        store
            .trust_sender("bob@example.com".to_owned())
            .await
            .unwrap();

        let profile = store
            .get_sender_profile("  BOB@EXAMPLE.COM ".to_owned(), 5)
            .await
            .unwrap();
        assert_eq!(profile.sender_addr, "bob@example.com");
        assert_eq!(profile.sender_name.as_deref(), Some("Bob Latest"));
        assert_eq!(profile.total_messages, 2);
        assert_eq!(profile.unread_messages, 1);
        assert_eq!(profile.attachment_count, 2);
        assert_eq!(profile.first_seen_ts, Some(1_700_000_100));
        assert_eq!(profile.last_seen_ts, Some(1_700_000_500));
        assert!(profile.is_vip);
        assert!(profile.is_trusted_remote);
        assert!(profile.preference.is_some());
        assert_eq!(profile.recent_messages.len(), 2);
        assert_eq!(profile.recent_messages[0].id.as_str(), "work:INBOX:2");
        assert_eq!(profile.recent_messages[1].id.as_str(), "work:INBOX:1");

        // Clamping recent_limit=1
        let limited = store
            .get_sender_profile("bob@example.com".to_owned(), 1)
            .await
            .unwrap();
        assert_eq!(limited.recent_messages.len(), 1);
        assert_eq!(limited.recent_messages[0].id.as_str(), "work:INBOX:2");
    }

    #[tokio::test]
    async fn custom_labels_schema_v7_crud_hydration_search_and_cascade() {
        // 1. Schema v7 idempotency on raw connection
        let mut conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        let max_version: i64 = conn
            .query_row("SELECT MAX(version) FROM schema_version", [], |r| r.get(0))
            .unwrap();
        assert!(max_version >= 7);

        let acct = AccountId::new("work");
        upsert_account(&mut conn, &sample_account()).unwrap();

        let mk_msg = |uid: u32, thread_id: &str, subject: &str, is_read: bool| UpsertMessageInput {
            id: MessageId::new(format!("work:INBOX:{uid}")),
            account_id: acct.clone(),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(uid),
            message_id_header: Some(format!("<lbl-{uid}@example.com>")),
            thread_id: thread_id.to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: subject.to_owned(),
            from_name: Some("Alice".to_owned()),
            from_addr: "alice@example.com".to_owned(),
            to: vec![EmailAddress::new(None, "me@example.com")],
            cc: vec![],
            date_ts: 1_767_000_000 + (uid as i64) * 60,
            snippet: format!("Snippet for {subject}"),
            text_body: format!("Body text for {subject}"),
            html_body: None,
            attachments: vec![],
            is_read,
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
            authentication_results: None,
            reply_to: None,
            raw_size: 256,
        };

        let m1 = MessageId::new("work:INBOX:1");
        let m2 = MessageId::new("work:INBOX:2");
        let m3 = MessageId::new("work:INBOX:3");
        upsert_message(&mut conn, &mk_msg(1, "thread-a", "Q4 Launch Plan", false)).unwrap();
        upsert_message(
            &mut conn,
            &mk_msg(2, "thread-a", "Re: Q4 Launch Plan", true),
        )
        .unwrap();
        upsert_message(
            &mut conn,
            &mk_msg(3, "thread-b", "Quarterly Invoice", false),
        )
        .unwrap();

        // 2. CRUD: create with auto-UUID, ordering, update preserving created_at_ts
        let l_launch = upsert_label(
            &mut conn,
            &MailLabel {
                id: String::new(),
                name: "  Q4 Launch  ".to_owned(),
                color: "TEAL".to_owned(),
                position: 2,
                message_count: 0,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_767_001_000,
        )
        .unwrap();
        assert!(!l_launch.id.is_empty());
        assert_eq!(l_launch.name, "Q4 Launch");
        assert_eq!(l_launch.color, "teal");
        assert_eq!(l_launch.created_at_ts, 1_767_001_000);

        let l_finance = upsert_label(
            &mut conn,
            &MailLabel {
                id: "lbl-finance".to_owned(),
                name: "Finance".to_owned(),
                color: "invalid-color".to_owned(),
                position: 1,
                message_count: 0,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_767_001_100,
        )
        .unwrap();
        assert_eq!(l_finance.id, "lbl-finance");
        assert_eq!(l_finance.color, "indigo");

        // Duplicate name (case-insensitive) owned by another label fails
        let dup_err = upsert_label(
            &mut conn,
            &MailLabel {
                id: String::new(),
                name: "finance".to_owned(),
                color: "amber".to_owned(),
                position: 3,
                message_count: 0,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_767_001_200,
        );
        assert!(matches!(dup_err, Err(StoreError::InvalidState(_))));

        // Updating existing label preserves created_at_ts and allows re-casing its own name
        let l_finance_updated = upsert_label(
            &mut conn,
            &MailLabel {
                id: "lbl-finance".to_owned(),
                name: "FINANCE".to_owned(),
                color: "amber".to_owned(),
                position: 1,
                message_count: 0,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_767_002_000,
        )
        .unwrap();
        assert_eq!(l_finance_updated.created_at_ts, 1_767_001_100);
        assert_eq!(l_finance_updated.updated_at_ts, 1_767_002_000);
        assert_eq!(l_finance_updated.color, "amber");

        // Ordering: position ASC (Finance pos 1 before Q4 Launch pos 2)
        let listed = list_labels(&mut conn).unwrap();
        assert_eq!(listed.len(), 2);
        assert_eq!(listed[0].id, "lbl-finance");
        assert_eq!(listed[1].id, l_launch.id);

        // 3. set_message_labels: atomic replace, ignores nonexistent label ID, errors on unknown msg
        let missing_msg = set_message_labels(
            &mut conn,
            &MessageId::new("work:INBOX:999"),
            std::slice::from_ref(&l_launch.id),
            1_767_003_000,
        );
        assert!(matches!(missing_msg, Err(StoreError::NotFound(_))));

        let m1_labels = set_message_labels(
            &mut conn,
            &m1,
            &[
                l_launch.id.clone(),
                "lbl-finance".to_owned(),
                "nonexistent-label".to_owned(),
            ],
            1_767_003_000,
        )
        .unwrap();
        assert_eq!(m1_labels.len(), 2);
        assert_eq!(m1_labels[0].id, "lbl-finance");
        assert_eq!(m1_labels[1].id, l_launch.id);

        // 4. batch_set_message_labels: add and remove
        let added_count = batch_set_message_labels(
            &mut conn,
            &[m2.clone(), m3.clone()],
            std::slice::from_ref(&l_launch.id),
            &[],
            1_767_003_100,
        )
        .unwrap();
        assert_eq!(added_count, 2);

        // Re-adding same label is idempotent -> 0 affected
        let readd_count = batch_set_message_labels(
            &mut conn,
            std::slice::from_ref(&m2),
            std::slice::from_ref(&l_launch.id),
            &[],
            1_767_003_200,
        )
        .unwrap();
        assert_eq!(readd_count, 0);

        // Swap on m3: remove Q4 Launch, add Finance
        let swapped = batch_set_message_labels(
            &mut conn,
            std::slice::from_ref(&m3),
            &["lbl-finance".to_owned()],
            std::slice::from_ref(&l_launch.id),
            1_767_003_300,
        )
        .unwrap();
        assert_eq!(swapped, 1);

        // Verify counts in list_labels (Finance: m1, m3 -> 2; Q4 Launch: m1, m2 -> 2)
        let listed_counts = list_labels(&mut conn).unwrap();
        assert_eq!(listed_counts[0].message_count, 2);
        assert_eq!(listed_counts[1].message_count, 2);

        // 5. Hydration on list_messages, get_message_summary, get_message_detail, get_thread, search_messages
        let by_label = list_messages(
            &mut conn,
            &ListMessagesQuery {
                smart_folder: None,
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: None,
                label_id: Some("lbl-finance".to_owned()),
                limit: 20,
                offset: 0,
            },
        )
        .unwrap();
        let by_label_ids: Vec<&str> = by_label.iter().map(|m| m.id.as_str()).collect();
        assert_eq!(by_label_ids, vec!["work:INBOX:3", "work:INBOX:1"]);
        assert_eq!(by_label[1].labels.len(), 2);

        let sum_m1 = get_message_summary(&mut conn, &m1).unwrap();
        assert_eq!(sum_m1.labels.len(), 2);

        let det_m1 = get_message_detail(&mut conn, &m1, false, true).unwrap();
        assert_eq!(det_m1.summary.labels.len(), 2);

        let thread_a = get_thread(&mut conn, &m1).unwrap();
        assert_eq!(thread_a.len(), 2);
        assert_eq!(thread_a[0].labels.len(), 2);
        assert_eq!(thread_a[1].labels.len(), 1);
        assert_eq!(thread_a[1].labels[0].id, l_launch.id);

        // 6. search_messages with `label:` (multi-word, combined with `is:unread`, and by label ID)
        let search_multi =
            search_messages(&mut conn, r#"label:"q4 launch" is:unread"#, None, 20).unwrap();
        assert_eq!(search_multi.len(), 1);
        assert_eq!(search_multi[0].id, m1);
        assert_eq!(search_multi[0].labels.len(), 2);

        let search_by_id = search_messages(&mut conn, "label:lbl-finance", None, 20).unwrap();
        assert_eq!(search_by_id.len(), 2);

        let search_both =
            search_messages(&mut conn, r#"label:finance label:"Q4 Launch""#, None, 20).unwrap();
        assert_eq!(search_both.len(), 1);
        assert_eq!(search_both[0].id, m1);

        // 6b. Moving a labeled message to Trash excludes it from list_labels count & list_messages(label_id)
        conn.execute(
            "UPDATE messages SET folder_path = 'Trash' WHERE id = ?1",
            params![m3.as_str()],
        )
        .unwrap();
        let counts_after_trash = list_labels(&mut conn).unwrap();
        assert_eq!(counts_after_trash[0].message_count, 1); // Finance: m1 only (m3 is in Trash)
        let by_label_after_trash = list_messages(
            &mut conn,
            &ListMessagesQuery {
                smart_folder: None,
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: None,
                label_id: Some("lbl-finance".to_owned()),
                limit: 20,
                offset: 0,
            },
        )
        .unwrap();
        let by_label_after_trash_ids: Vec<&str> =
            by_label_after_trash.iter().map(|m| m.id.as_str()).collect();
        assert_eq!(by_label_after_trash_ids, vec!["work:INBOX:1"]);

        // 7. ON DELETE CASCADE on delete_message and delete_label
        delete_message(&mut conn, &m3).unwrap();
        let orphan_after_msg: i64 = conn
            .query_row(
                "SELECT COUNT(*) FROM message_labels WHERE message_id = ?1",
                params![m3.as_str()],
                |r| r.get(0),
            )
            .unwrap();
        assert_eq!(orphan_after_msg, 0);
        let counts_after_msg = list_labels(&mut conn).unwrap();
        assert_eq!(counts_after_msg[0].message_count, 1); // Finance now only on m1

        assert!(delete_label(&mut conn, &l_launch.id).unwrap());
        assert!(!delete_label(&mut conn, &l_launch.id).unwrap());
        let orphan_after_lbl: i64 = conn
            .query_row(
                "SELECT COUNT(*) FROM message_labels WHERE label_id = ?1",
                params![&l_launch.id],
                |r| r.get(0),
            )
            .unwrap();
        assert_eq!(orphan_after_lbl, 0);
        let m1_after_del = get_message_summary(&mut conn, &m1).unwrap();
        assert_eq!(m1_after_del.labels.len(), 1);
        assert_eq!(m1_after_del.labels[0].id, "lbl-finance");
    }

    #[tokio::test]
    async fn unicode_label_folding_and_ensure_label_by_name() {
        let mut conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        upsert_account(&mut conn, &sample_account()).unwrap();

        let acct = AccountId::new("work");
        let msg_id = MessageId::new("work:INBOX:10");
        upsert_message(
            &mut conn,
            &UpsertMessageInput {
                id: msg_id.clone(),
                account_id: acct.clone(),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(10),
                message_id_header: Some("<uni-10@example.com>".to_owned()),
                thread_id: "thread-uni".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Réunion Équipe".to_owned(),
                from_name: Some("Claire".to_owned()),
                from_addr: "claire@example.com".to_owned(),
                to: vec![EmailAddress::new(None, "me@example.com")],
                cc: vec![],
                date_ts: 1_767_100_000,
                snippet: "Agenda".to_owned(),
                text_body: "Agenda details".to_owned(),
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
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            },
        )
        .unwrap();

        // Create "Équipe" with explicit color "teal"
        let equipe = upsert_label(
            &mut conn,
            &MailLabel {
                id: "lbl-equipe".to_owned(),
                name: "Équipe".to_owned(),
                color: "teal".to_owned(),
                position: 3,
                message_count: 0,
                created_at_ts: 1_767_100_000,
                updated_at_ts: 1_767_100_000,
            },
            1_767_100_000,
        )
        .unwrap();

        // Unicode duplicate rejection: "équipe" must be rejected!
        let dup_err = upsert_label(
            &mut conn,
            &MailLabel {
                id: String::new(),
                name: "équipe".to_owned(),
                color: "red".to_owned(),
                position: 0,
                message_count: 0,
                created_at_ts: 1_767_100_010,
                updated_at_ts: 1_767_100_010,
            },
            1_767_100_010,
        );
        assert!(
            dup_err.is_err(),
            "lowercase Unicode duplicate must be rejected"
        );

        // Attach "Équipe" to message and search with lowercase "label:équipe"
        set_message_labels(
            &mut conn,
            &msg_id,
            std::slice::from_ref(&equipe.id),
            1_767_100_020,
        )
        .unwrap();
        let found = search_messages(&mut conn, "label:équipe", None, 20).unwrap();
        assert_eq!(found.len(), 1);
        assert_eq!(found[0].id, msg_id);

        // ensure_label_by_name reuses existing Unicode label preserving color & position
        let reused = ensure_label_by_name(&mut conn, "équipe", 1_767_100_030).unwrap();
        assert_eq!(reused.id, equipe.id);
        assert_eq!(reused.name, "Équipe");
        assert_eq!(reused.color, "teal");
        assert_eq!(reused.position, 3);

        // ensure_label_by_name creates a new label with deterministic preset color
        let created_a = ensure_label_by_name(&mut conn, "重要项目", 1_767_100_040).unwrap();
        assert_eq!(created_a.name, "重要项目");
        assert!(plume_core::LABEL_PRESET_COLORS.contains(&created_a.color.as_str()));
        let created_again = ensure_label_by_name(&mut conn, "重要项目", 1_767_100_050).unwrap();
        assert_eq!(created_again.id, created_a.id);
        assert_eq!(created_again.color, created_a.color);
    }

    #[tokio::test]
    async fn schema_v8_muted_threads_crud_hydration_and_search() {
        let conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        let max_version: i64 = conn
            .query_row("SELECT MAX(version) FROM schema_version", [], |r| r.get(0))
            .unwrap();
        assert!(max_version >= 8);

        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let acct = AccountId::new("work");
        let mk_msg = |uid: u32, thread_id: &str, subject: &str, is_read: bool| UpsertMessageInput {
            id: MessageId::new(format!("work:INBOX:{uid}")),
            account_id: acct.clone(),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(uid),
            message_id_header: Some(format!("<mute-{uid}@example.com>")),
            thread_id: thread_id.to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: subject.to_owned(),
            from_name: Some("Noisy Group".to_owned()),
            from_addr: "group@example.com".to_owned(),
            to: vec![EmailAddress::new(None, "me@example.com")],
            cc: vec![],
            date_ts: 1_767_200_000 + (uid as i64) * 60,
            snippet: format!("Snippet {subject}"),
            text_body: format!("Body {subject}"),
            html_body: None,
            attachments: vec![],
            is_read,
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
            authentication_results: None,
            reply_to: None,
            raw_size: 128,
        };

        let m1 = MessageId::new("work:INBOX:1");
        let m2 = MessageId::new("work:INBOX:2");
        let m3 = MessageId::new("work:INBOX:3");
        let mut m1_input = mk_msg(1, "thread-noisy", "All-hands CC", false);
        m1_input.needs_reply = true;
        store.upsert_message(m1_input).await.unwrap();
        let mut m2_input = mk_msg(2, "thread-noisy", "Re: All-hands CC", true);
        m2_input.needs_reply = true;
        store.upsert_message(m2_input).await.unwrap();
        store
            .upsert_message(mk_msg(3, "thread-quiet", "Direct Note", false))
            .await
            .unwrap();

        // Empty thread_id is rejected
        assert!(
            store
                .set_thread_muted("   ".to_owned(), true, 1_767_200_500)
                .await
                .is_err()
        );
        assert!(
            !store
                .is_thread_muted("thread-noisy".to_owned())
                .await
                .unwrap()
        );
        assert!(store.list_muted_threads().await.unwrap().is_empty());

        // Mute thread-noisy: marks existing unread messages read and hydrates is_muted = true
        let muted = store
            .set_thread_muted("thread-noisy".to_owned(), true, 1_767_200_500)
            .await
            .unwrap();
        assert!(muted);
        assert!(
            store
                .is_thread_muted("thread-noisy".to_owned())
                .await
                .unwrap()
        );
        assert_eq!(
            store.list_muted_threads().await.unwrap(),
            vec!["thread-noisy".to_owned()]
        );

        let s1 = store.get_message_summary(m1.clone()).await.unwrap();
        assert!(s1.is_muted);
        assert!(s1.is_read, "muting must mark existing unread messages read");
        assert!(
            !s1.needs_reply,
            "muting must clear needs_reply on existing messages"
        );

        let d2 = store
            .get_message_detail(m2.clone(), false, true)
            .await
            .unwrap();
        assert!(d2.summary.is_muted);
        assert!(d2.summary.is_read);
        assert!(
            !d2.summary.needs_reply,
            "muting must clear needs_reply even on already-read messages"
        );

        let thread = store.get_thread(m1.clone()).await.unwrap();
        assert_eq!(thread.len(), 2);
        assert!(
            thread
                .iter()
                .all(|m| m.is_muted && m.is_read && !m.needs_reply)
        );

        let listed = store
            .list_messages(ListMessagesQuery {
                smart_folder: None,
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: None,
                label_id: None,
                limit: 20,
                offset: 0,
            })
            .await
            .unwrap();
        let m3_listed = listed.iter().find(|m| m.id == m3).unwrap();
        assert!(!m3_listed.is_muted);
        assert!(!m3_listed.is_read);

        let profile = store
            .get_sender_profile("group@example.com".to_owned(), 10)
            .await
            .unwrap();
        assert!(
            profile
                .recent_messages
                .iter()
                .find(|m| m.id == m1)
                .unwrap()
                .is_muted
        );

        // Search `is:muted` returns only the muted thread's messages
        let found_muted = store
            .search_messages("is:muted".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(found_muted.len(), 2);
        assert!(
            found_muted
                .iter()
                .all(|m| m.thread_id == "thread-noisy" && m.is_muted)
        );

        // Unmute clears muted state
        let unmuted = store
            .set_thread_muted("thread-noisy".to_owned(), false, 1_767_200_600)
            .await
            .unwrap();
        assert!(!unmuted);
        assert!(
            !store
                .is_thread_muted("thread-noisy".to_owned())
                .await
                .unwrap()
        );
        assert!(store.list_muted_threads().await.unwrap().is_empty());

        let s1_after = store.get_message_summary(m1).await.unwrap();
        assert!(!s1_after.is_muted);

        let found_after_unmute = store
            .search_messages("is:muted".to_owned(), None, 20)
            .await
            .unwrap();
        assert!(found_after_unmute.is_empty());
    }

    #[tokio::test]
    async fn search_from_unicode_case_folding_matches_accented_sender_name() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_account(sample_account()).await.unwrap();

        let acct = AccountId::new("work");
        store
            .upsert_message(UpsertMessageInput {
                id: MessageId::new("work:INBOX:701"),
                account_id: acct.clone(),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(701),
                message_id_header: Some("<uni-701@example.com>".to_owned()),
                thread_id: "thread-uni-701".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Bonjour".to_owned(),
                from_name: Some("Équipe Produit".to_owned()),
                from_addr: "team@example.com".to_owned(),
                to: vec![EmailAddress::new(
                    Some("Élodie".to_owned()),
                    "elodie@example.com",
                )],
                cc: vec![],
                date_ts: 1_767_300_000,
                snippet: "Mise à jour".to_owned(),
                text_body: "Bonjour".to_owned(),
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
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();

        let found_from = store
            .search_messages("from:équipe".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(found_from.len(), 1);
        assert_eq!(found_from[0].id, MessageId::new("work:INBOX:701"));

        let found_to = store
            .search_messages("to:élodie".to_owned(), None, 20)
            .await
            .unwrap();
        assert_eq!(found_to.len(), 1);
        assert_eq!(found_to[0].id, MessageId::new("work:INBOX:701"));
    }

    #[test]
    fn schema_cleanup_and_queries_exclude_gmail_emoji_reaction_metadata() {
        let mut conn = rusqlite::Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        upsert_account(&mut conn, &sample_account()).unwrap();
        let msg_id = MessageId::new("work:INBOX:1412");

        // Simulate a legacy DB that already indexed a Gmail emoji reaction as attachment.bin
        upsert_message(
            &mut conn,
            &UpsertMessageInput {
                id: msg_id.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(1412),
                message_id_header: Some("<react-1412@mail.gmail.com>".to_owned()),
                thread_id: "thread-react".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Re: 今天你还好吗".to_owned(),
                from_name: Some("xueping cen".to_owned()),
                from_addr: "cenxueping1998@gmail.com".to_owned(),
                to: vec![EmailAddress::new(None, "me@example.com")],
                cc: vec![],
                date_ts: 1_767_000_000,
                snippet: "👍".to_owned(),
                text_body: "👍".to_owned(),
                html_body: None,
                is_read: true,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                attachments: vec![AttachmentMeta {
                    part_id: "0".to_owned(),
                    filename: "attachment.bin".to_owned(),
                    content_type: "text/vnd.google.email-reaction+json".to_owned(),
                    size_bytes: 40,
                    content_id: None,
                    is_inline: false,
                }],
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 400,
            },
        )
        .unwrap();

        // New upsert already skips indexing it AND get_message_detail filters it out
        let listed = list_attachments(&mut conn, &ListAttachmentsQuery::default()).unwrap();
        assert!(listed.is_empty());
        let detail = get_message_detail(&mut conn, &msg_id, false, true).unwrap();
        assert!(detail.attachments.is_empty());

        // Simulate legacy dirty row already sitting in message_attachments before upgrade
        conn.execute(
            "INSERT INTO message_attachments (
                message_id, account_id, part_id, filename, content_type, size_bytes,
                category, is_inline, sender_name, sender_addr, subject, message_date_ts
             ) VALUES (?1, 'work', '0', 'attachment.bin', 'text/vnd.google.email-reaction+json', 40, 'documents', 0, 'xueping', 'cen@gmail.com', 'Re: hi', 1767000000)",
            params![msg_id.as_str()],
        )
        .unwrap();
        conn.execute(
            "UPDATE messages SET has_attachments = 1 WHERE id = ?1",
            params![msg_id.as_str()],
        )
        .unwrap();

        // Re-running initialize_schema purges the dirty row and clears has_attachments = 0
        crate::schema::initialize_schema(&conn).unwrap();
        let remaining: i64 = conn
            .query_row("SELECT COUNT(*) FROM message_attachments", [], |r| r.get(0))
            .unwrap();
        assert_eq!(remaining, 0);
        let summary = get_message_summary(&mut conn, &msg_id).unwrap();
        assert!(!summary.has_attachments);
    }

    #[test]
    fn storage_breakdown_prune_ai_cache_and_vacuum_preserve_attachment_metadata() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = std::path::PathBuf::from(format!("/tmp/plume-storage-test-{short}"));
        std::fs::create_dir_all(&dir).unwrap();
        let db_path = dir.join("test.db");
        let cache_dir = dir.join("attachment-cache");
        std::fs::create_dir_all(cache_dir.join("work")).unwrap();

        let mut conn = Connection::open(&db_path).unwrap();
        crate::schema::initialize_schema(&conn).unwrap();

        let acct = AccountConfig {
            id: AccountId::new("work"),
            display_name: "Work".to_owned(),
            email: EmailAddress::new(Some("Alex".to_owned()), "alex@example.com"),
            color: plume_core::AccountColor::Indigo,
            protocol: plume_core::AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        };
        upsert_account(&mut conn, &acct).unwrap();

        let msg_id = MessageId::new("work:INBOX:10");
        upsert_message(
            &mut conn,
            &UpsertMessageInput {
                id: msg_id.clone(),
                account_id: AccountId::new("work"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(10),
                message_id_header: Some("<msg10@example.com>".to_owned()),
                thread_id: "t10".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Quarterly Report".to_owned(),
                from_name: Some("Finance".to_owned()),
                from_addr: "finance@example.com".to_owned(),
                to: vec![EmailAddress::new(None, "alex@example.com")],
                cc: vec![],
                date_ts: 1_767_000_000,
                snippet: "Attached Q4 PDF".to_owned(),
                text_body: "A".repeat(4096),
                html_body: Some("<p>Report</p>".to_owned()),
                attachments: vec![AttachmentMeta {
                    part_id: "2".to_owned(),
                    filename: "Q4-Report.pdf".to_owned(),
                    content_type: "application/pdf".to_owned(),
                    size_bytes: 12_000,
                    is_inline: false,
                    content_id: None,
                }],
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
                authentication_results: None,
                reply_to: None,
                raw_size: 20_000,
            },
        )
        .unwrap();

        // Populate AI cache with substantial payload so VACUUM reclaims pages after clear
        let big_ai_payload = "x".repeat(64 * 1024);
        for i in 0..4 {
            set_ai_cache(
                &mut conn,
                &format!("summary:{i}"),
                "ai.summarize",
                &big_ai_payload,
            )
            .unwrap();
        }

        // Create two cached attachment files: one 45 days old, one recent
        let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
        let old_file = cache_dir.join("work").join("old-report.bin");
        let fresh_file = cache_dir.join("work").join("fresh-report.bin");
        std::fs::write(&old_file, vec![1u8; 8192]).unwrap();
        std::fs::write(&fresh_file, vec![2u8; 4096]).unwrap();
        let old_mtime = std::time::UNIX_EPOCH
            + std::time::Duration::from_secs((now_ts - 45 * 86_400).max(0) as u64);
        std::fs::OpenOptions::new()
            .write(true)
            .open(&old_file)
            .unwrap()
            .set_modified(old_mtime)
            .unwrap();

        // 1. Storage breakdown reflects DB, bodies, attachments, AI cache, and per-account stats
        let stats = compute_storage_breakdown(&mut conn, Some(&db_path), Some(&cache_dir)).unwrap();
        assert!(stats.db_bytes > 0);
        assert_eq!(stats.message_count, 1);
        assert_eq!(stats.cached_body_count, 1);
        assert!(stats.cached_body_bytes >= 4096);
        assert_eq!(stats.cached_attachment_count, 2);
        assert_eq!(stats.cached_attachment_bytes, 8192 + 4096);
        assert_eq!(stats.ai_cache_count, 4);
        assert!(stats.ai_cache_bytes >= 4 * 64 * 1024);
        assert_eq!(stats.accounts.len(), 1);
        assert_eq!(stats.accounts[0].attachment_count, 2);
        assert_eq!(stats.accounts[0].attachment_bytes, 8192 + 4096);

        // 2. Prune older than 30 days removes only the 45-day-old file and keeps message_attachments metadata
        let (pruned, reclaimed_att) = prune_attachment_cache(&cache_dir, 30, now_ts).unwrap();
        assert_eq!(pruned, 1);
        assert_eq!(reclaimed_att, 8192);
        assert!(!old_file.exists());
        assert!(fresh_file.exists());
        let listed_attachments =
            list_attachments(&mut conn, &ListAttachmentsQuery::default()).unwrap();
        assert_eq!(listed_attachments.len(), 1);
        assert_eq!(listed_attachments[0].filename, "Q4-Report.pdf");

        // 3. Prune with older_than_days = 0 clears remaining cached attachment files
        let (pruned_all, reclaimed_all) = prune_attachment_cache(&cache_dir, 0, now_ts).unwrap();
        assert_eq!(pruned_all, 1);
        assert_eq!(reclaimed_all, 4096);
        assert!(!fresh_file.exists());

        // 4. Clear AI cache removes rows and reports reclaimed bytes
        let (cleared_ai, reclaimed_ai) = clear_ai_cache(&mut conn).unwrap();
        assert_eq!(cleared_ai, 4);
        assert!(reclaimed_ai >= 4 * 64 * 1024);

        // 5. VACUUM reclaims fragmented SQLite pages
        let vac = vacuum_database(&mut conn, Some(&db_path)).unwrap();
        assert!(vac.before_bytes > vac.after_bytes);
        assert_eq!(vac.reclaimed_bytes, vac.before_bytes - vac.after_bytes);

        drop(conn);
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn offline_mutation_queue_crud_coalescing_backoff_and_discard() {
        let mut conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();

        let acct = AccountConfig {
            id: AccountId::new("icloud"),
            display_name: "iCloud Mail".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@icloud.com"),
            protocol: AccountProtocol::ImapSmtp,
            color: AccountColor::Blue,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        };
        upsert_account(&mut conn, &acct).unwrap();

        let t0 = 1_767_000_000i64;
        let msg_id = MessageId::new("icloud:INBOX:42");

        // 1. Enqueue mark-read flag mutation
        let m1 = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_id.clone(),
                FolderPath::new("INBOX"),
                MessageUid(42),
                "Flight itinerary".to_owned(),
                OfflineMutationPayload::SetFlags {
                    read: Some(true),
                    starred: None,
                },
                Some("network unreachable".to_owned()),
            ),
            t0,
        )
        .unwrap()
        .unwrap();
        assert_eq!(m1.status, OfflineMutationStatus::Pending);
        assert_eq!(m1.account_display_name.as_deref(), Some("iCloud Mail"));
        assert_eq!(m1.next_retry_ts, Some(t0 + 15));

        // 2. Coalesce incoming star + mark-unread onto the same message
        let m1_coalesced = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_id.clone(),
                FolderPath::new("INBOX"),
                MessageUid(42),
                "Flight itinerary".to_owned(),
                OfflineMutationPayload::SetFlags {
                    read: Some(false),
                    starred: Some(true),
                },
                Some("still offline".to_owned()),
            ),
            t0 + 5,
        )
        .unwrap()
        .unwrap();
        assert_eq!(m1_coalesced.id, m1.id);
        assert_eq!(
            m1_coalesced.payload,
            OfflineMutationPayload::SetFlags {
                read: Some(false),
                starred: Some(true),
            }
        );
        assert_eq!(list_offline_mutations(&mut conn).unwrap().total_count, 1);

        // 3. Delete supersedes earlier SetFlags on the same message
        let del = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_id.clone(),
                FolderPath::new("INBOX"),
                MessageUid(42),
                "Flight itinerary".to_owned(),
                OfflineMutationPayload::DeleteMessage,
                Some("connection reset".to_owned()),
            ),
            t0 + 10,
        )
        .unwrap()
        .unwrap();
        assert_eq!(del.kind, OfflineMutationKind::DeleteMessage);
        let snap = list_offline_mutations(&mut conn).unwrap();
        assert_eq!(snap.total_count, 1);
        assert_eq!(snap.items[0].id, del.id);

        // 4. Due selection respects next_retry_ts
        assert!(
            list_due_offline_mutations(&mut conn, t0 + 20, 10)
                .unwrap()
                .is_empty()
        );
        let due = list_due_offline_mutations(&mut conn, t0 + 25, 10).unwrap();
        assert_eq!(due.len(), 1);
        assert_eq!(due[0].id, del.id);

        // 5. Mark retrying -> reschedule until max_attempts -> transitions to Failed
        let mut ts = t0 + 25;
        for attempt in 1..OFFLINE_MUTATION_MAX_ATTEMPTS {
            let claimed = mark_offline_mutation_retrying(&mut conn, &del.id, ts)
                .unwrap()
                .unwrap();
            assert_eq!(claimed.status, OfflineMutationStatus::Retrying);
            let resched = reschedule_offline_mutation(
                &mut conn,
                &del.id,
                "timeout",
                ts,
                Some(claimed.updated_at_ts),
            )
            .unwrap()
            .unwrap();
            assert_eq!(resched.status, OfflineMutationStatus::Pending);
            assert_eq!(resched.attempts, attempt);
            let expected_delay = next_retry_delay_secs(attempt - 1);
            assert_eq!(resched.next_retry_ts, Some(ts + expected_delay));
            ts += expected_delay;
        }
        let final_claim = mark_offline_mutation_retrying(&mut conn, &del.id, ts)
            .unwrap()
            .unwrap();
        let failed = reschedule_offline_mutation(
            &mut conn,
            &del.id,
            "expunged",
            ts,
            Some(final_claim.updated_at_ts),
        )
        .unwrap()
        .unwrap();
        assert_eq!(failed.status, OfflineMutationStatus::Failed);
        assert_eq!(failed.attempts, OFFLINE_MUTATION_MAX_ATTEMPTS);
        assert_eq!(failed.next_retry_ts, None);

        let snap_failed = list_offline_mutations(&mut conn).unwrap();
        assert_eq!(snap_failed.failed_count, 1);
        assert_eq!(snap_failed.pending_count, 0);

        // 6. Manual force_retry resets exhausted attempts and schedules immediately
        let forced = force_retry_offline_mutations(&mut conn, Some(&del.id), ts + 10).unwrap();
        assert_eq!(forced.len(), 1);
        assert_eq!(forced[0].status, OfflineMutationStatus::Pending);
        assert_eq!(forced[0].attempts, 0);
        assert_eq!(forced[0].next_retry_ts, Some(ts + 10));

        // 7. Discard removes row cleanly
        assert!(discard_offline_mutation(&mut conn, &del.id).unwrap());
        assert_eq!(list_offline_mutations(&mut conn).unwrap().total_count, 0);
    }

    #[test]
    fn offline_mutation_atomic_claim_stale_recovery_and_replay_coalesce_safety() {
        let mut conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        let acct = sample_account();
        upsert_account(&mut conn, &acct).unwrap();

        let t0 = 1_767_100_000i64;
        let msg_id = MessageId::new("work:INBOX:101");

        let m = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_id.clone(),
                FolderPath::new("INBOX"),
                MessageUid(101),
                "Quarterly sync".to_owned(),
                OfflineMutationPayload::SetFlags {
                    read: Some(true),
                    starred: None,
                },
                Some("offline".to_owned()),
            ),
            t0,
        )
        .unwrap()
        .unwrap();

        // 1. Atomic claim succeeds once and rejects concurrent second claim.
        let claimed = mark_offline_mutation_retrying(&mut conn, &m.id, t0 + 20)
            .unwrap()
            .unwrap();
        assert_eq!(claimed.status, OfflineMutationStatus::Retrying);
        assert!(
            mark_offline_mutation_retrying(&mut conn, &m.id, t0 + 20)
                .unwrap()
                .is_none(),
            "second concurrent claim on retrying row must return None"
        );

        // 2. force_retry must NOT interrupt an in-flight retrying row.
        assert!(
            force_retry_offline_mutations(&mut conn, Some(&m.id), t0 + 25)
                .unwrap()
                .is_empty()
        );
        assert!(
            force_retry_offline_mutations(&mut conn, None, t0 + 25)
                .unwrap()
                .is_empty()
        );
        assert_eq!(
            get_offline_mutation(&mut conn, &m.id)
                .unwrap()
                .unwrap()
                .status,
            OfflineMutationStatus::Retrying
        );

        // 3. Enqueueing a new change while the row is retrying must leave the in-flight 'retrying'
        // row untouched and insert a separate 'pending' row that waits sequentially behind it.
        let followup = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_id.clone(),
                FolderPath::new("INBOX"),
                MessageUid(101),
                "Quarterly sync".to_owned(),
                OfflineMutationPayload::SetFlags {
                    read: Some(true),
                    starred: Some(true),
                },
                Some("offline".to_owned()),
            ),
            t0 + 20,
        )
        .unwrap()
        .unwrap();
        assert_ne!(followup.id, m.id);
        assert_eq!(followup.status, OfflineMutationStatus::Pending);

        // In-flight row still completes cleanly with its expected updated_at_ts, leaving the
        // follow-up pending row intact for sequential replay.
        assert!(complete_offline_mutation(&mut conn, &m.id, Some(claimed.updated_at_ts)).unwrap());
        let still_there = get_offline_mutation(&mut conn, &followup.id)
            .unwrap()
            .unwrap();
        assert_eq!(still_there.status, OfflineMutationStatus::Pending);
        assert_eq!(
            still_there.payload,
            OfflineMutationPayload::SetFlags {
                read: Some(true),
                starred: Some(true),
            }
        );

        // 4. Stale retrying recovery: lease-based and startup (None) recovery.
        let claimed2 = mark_offline_mutation_retrying(&mut conn, &followup.id, t0 + 100)
            .unwrap()
            .unwrap();
        assert_eq!(claimed2.status, OfflineMutationStatus::Retrying);

        // Not stale yet when cutoff < updated_at_ts
        assert_eq!(
            requeue_stale_retrying_mutations(&mut conn, Some(claimed2.updated_at_ts - 1), t0 + 150)
                .unwrap(),
            0
        );
        // Lease expired when cutoff >= updated_at_ts
        assert_eq!(
            requeue_stale_retrying_mutations(&mut conn, Some(claimed2.updated_at_ts), t0 + 500)
                .unwrap(),
            1
        );
        let recovered = get_offline_mutation(&mut conn, &followup.id)
            .unwrap()
            .unwrap();
        assert_eq!(recovered.status, OfflineMutationStatus::Pending);

        // Startup recovery (stale_before_ts = None) recovers any leftover retrying rows.
        let claimed3 = mark_offline_mutation_retrying(&mut conn, &followup.id, t0 + 600)
            .unwrap()
            .unwrap();
        assert_eq!(claimed3.status, OfflineMutationStatus::Retrying);
        assert_eq!(
            requeue_stale_retrying_mutations(&mut conn, None, t0 + 605).unwrap(),
            1
        );
        assert_eq!(
            get_offline_mutation(&mut conn, &followup.id)
                .unwrap()
                .unwrap()
                .status,
            OfflineMutationStatus::Pending
        );
    }

    #[test]
    fn offline_mutation_move_delete_and_cancel_out_state_machine() {
        let mut conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        let acct = sample_account();
        upsert_account(&mut conn, &acct).unwrap();

        let t0 = 1_767_200_000i64;
        let msg_move_del = MessageId::new("work:INBOX:201");

        // 1. Move INBOX -> Trash, then Delete (local folder is now Trash):
        // Delete must inherit original remote folder_path ("INBOX").
        enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_move_del.clone(),
                FolderPath::new("INBOX"),
                MessageUid(201),
                "Receipt".to_owned(),
                OfflineMutationPayload::MoveMessage {
                    to_folder: FolderPath::new("Trash"),
                },
                Some("offline".to_owned()),
            ),
            t0,
        )
        .unwrap()
        .unwrap();

        let del = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_move_del.clone(),
                FolderPath::new("Trash"),
                MessageUid(201),
                "Receipt".to_owned(),
                OfflineMutationPayload::DeleteMessage,
                Some("offline".to_owned()),
            ),
            t0 + 5,
        )
        .unwrap()
        .unwrap();
        assert_eq!(del.kind, OfflineMutationKind::DeleteMessage);
        assert_eq!(del.folder_path.as_str(), "INBOX");
        assert_eq!(list_offline_mutations(&mut conn).unwrap().total_count, 1);

        // 2. Move INBOX -> Archive, then Move Archive -> INBOX: cancels out & deletes row.
        let msg_roundtrip = MessageId::new("work:INBOX:202");
        enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_roundtrip.clone(),
                FolderPath::new("INBOX"),
                MessageUid(202),
                "Newsletter".to_owned(),
                OfflineMutationPayload::MoveMessage {
                    to_folder: FolderPath::new("Archive"),
                },
                Some("offline".to_owned()),
            ),
            t0 + 10,
        )
        .unwrap()
        .unwrap();

        let cancelled_move = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_roundtrip.clone(),
                FolderPath::new("Archive"),
                MessageUid(202),
                "Newsletter".to_owned(),
                OfflineMutationPayload::MoveMessage {
                    to_folder: FolderPath::new("INBOX"),
                },
                Some("offline".to_owned()),
            ),
            t0 + 15,
        )
        .unwrap();
        assert!(
            cancelled_move.is_none(),
            "move back to original folder must delete row"
        );
        assert_eq!(list_offline_mutations(&mut conn).unwrap().total_count, 1);

        // 3. SetLabels (+VIP) then (-VIP): cancels out & deletes row.
        let msg_labels = MessageId::new("work:INBOX:203");
        enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_labels.clone(),
                FolderPath::new("INBOX"),
                MessageUid(203),
                "Design review".to_owned(),
                OfflineMutationPayload::SetLabels {
                    message_id_header: Some("<203@example.com>".to_owned()),
                    added: vec!["VIP".to_owned()],
                    removed: vec![],
                },
                Some("offline".to_owned()),
            ),
            t0 + 20,
        )
        .unwrap()
        .unwrap();

        let cancelled_labels = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_labels.clone(),
                FolderPath::new("INBOX"),
                MessageUid(203),
                "Design review".to_owned(),
                OfflineMutationPayload::SetLabels {
                    message_id_header: Some("<203@example.com>".to_owned()),
                    added: vec![],
                    removed: vec!["VIP".to_owned()],
                },
                Some("offline".to_owned()),
            ),
            t0 + 25,
        )
        .unwrap();
        assert!(
            cancelled_labels.is_none(),
            "mutually cancelling SetLabels diff must delete row"
        );
        assert_eq!(list_offline_mutations(&mut conn).unwrap().total_count, 1);

        // 4. Corrupted payload_json must fail deserialization rather than forging Archive move.
        conn.execute(
            "INSERT INTO pending_mutations (
                id, account_id, message_id, folder_path, uid, subject,
                kind, payload_json, status, attempts, max_attempts,
                next_retry_ts, last_error, created_at_ts, updated_at_ts
             ) VALUES ('corrupt-1', 'work', 'work:INBOX:204', 'INBOX', 204, 'Bad',
                       'move_message', '{not valid json', 'pending', 0, 5,
                       NULL, NULL, ?1, ?1)",
            params![t0 + 30],
        )
        .unwrap();
        assert!(
            get_offline_mutation(&mut conn, "corrupt-1").is_err(),
            "corrupted payload_json must return an error instead of forging Archive move"
        );
    }

    #[test]
    fn offline_mutation_retrying_is_not_overwritten_and_replays_sequentially() {
        let mut conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        let acct = sample_account();
        upsert_account(&mut conn, &acct).unwrap();

        let t0 = 1_767_300_000i64;

        // 0. No-op payloads without an existing row must return Ok(None) and insert nothing.
        assert!(
            enqueue_offline_mutation(
                &mut conn,
                &EnqueueOfflineMutationInput::new(
                    acct.id.clone(),
                    MessageId::new("work:INBOX:300"),
                    FolderPath::new("INBOX"),
                    MessageUid(300),
                    "No-op labels".to_owned(),
                    OfflineMutationPayload::SetLabels {
                        message_id_header: None,
                        added: vec![],
                        removed: vec![],
                    },
                    None,
                ),
                t0,
            )
            .unwrap()
            .is_none()
        );
        assert!(
            enqueue_offline_mutation(
                &mut conn,
                &EnqueueOfflineMutationInput::new(
                    acct.id.clone(),
                    MessageId::new("work:INBOX:300"),
                    FolderPath::new("INBOX"),
                    MessageUid(300),
                    "No-op flags".to_owned(),
                    OfflineMutationPayload::SetFlags {
                        read: None,
                        starred: None,
                    },
                    None,
                ),
                t0,
            )
            .unwrap()
            .is_none()
        );
        assert_eq!(list_offline_mutations(&mut conn).unwrap().total_count, 0);

        // 1. SetLabels (+VIP) is in-flight ('retrying'), user removes VIP (-VIP) concurrently.
        // Must NOT overwrite or delete the 'retrying' row; must insert a new 'pending' row and
        // keep it excluded from list_due_offline_mutations until the 'retrying' row finishes.
        let msg_labels = MessageId::new("work:INBOX:301");
        let lbl_initial = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_labels.clone(),
                FolderPath::new("INBOX"),
                MessageUid(301),
                "Label race".to_owned(),
                OfflineMutationPayload::SetLabels {
                    message_id_header: Some("<301@example.com>".to_owned()),
                    added: vec!["VIP".to_owned()],
                    removed: vec![],
                },
                None,
            ),
            t0,
        )
        .unwrap()
        .unwrap();

        let lbl_claimed = mark_offline_mutation_retrying(&mut conn, &lbl_initial.id, t0 + 10)
            .unwrap()
            .unwrap();
        assert_eq!(lbl_claimed.status, OfflineMutationStatus::Retrying);

        let lbl_followup = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_labels.clone(),
                FolderPath::new("INBOX"),
                MessageUid(301),
                "Label race".to_owned(),
                OfflineMutationPayload::SetLabels {
                    message_id_header: None,
                    added: vec![],
                    removed: vec!["VIP".to_owned()],
                },
                None,
            ),
            t0 + 12,
        )
        .unwrap()
        .expect("must insert a new pending SetLabels row behind in-flight 'retrying' row");

        assert_ne!(lbl_followup.id, lbl_initial.id);
        assert_eq!(lbl_followup.status, OfflineMutationStatus::Pending);
        let lbl_still_retrying = get_offline_mutation(&mut conn, &lbl_initial.id)
            .unwrap()
            .unwrap();
        assert_eq!(lbl_still_retrying.status, OfflineMutationStatus::Retrying);
        assert_eq!(
            lbl_still_retrying.payload,
            OfflineMutationPayload::SetLabels {
                message_id_header: Some("<301@example.com>".to_owned()),
                added: vec!["VIP".to_owned()],
                removed: vec![],
            }
        );

        // Follow-up row must NOT be due while initial row is retrying.
        let due_during = list_due_offline_mutations(&mut conn, t0 + 1000, 10).unwrap();
        assert!(
            due_during.iter().all(|i| i.message_id != msg_labels),
            "per-message pending row must wait while a retrying row exists"
        );
        // mark_offline_mutation_retrying must also refuse to claim it concurrently.
        assert!(
            mark_offline_mutation_retrying(&mut conn, &lbl_followup.id, t0 + 15)
                .unwrap()
                .is_none()
        );

        // Completing the in-flight row deletes it and unlocks the follow-up row for sequential replay.
        assert!(
            complete_offline_mutation(&mut conn, &lbl_initial.id, Some(lbl_claimed.updated_at_ts))
                .unwrap()
        );
        let due_after = list_due_offline_mutations(&mut conn, t0 + 1000, 10).unwrap();
        assert_eq!(due_after.len(), 1);
        assert_eq!(due_after[0].id, lbl_followup.id);

        // 2. MoveMessage (INBOX -> Archive) is in-flight ('retrying'), user moves back
        // (Archive -> INBOX). Must keep in-flight row intact and insert new pending row.
        let msg_move_back = MessageId::new("work:INBOX:302");
        let mv_initial = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_move_back.clone(),
                FolderPath::new("INBOX"),
                MessageUid(302),
                "Move back race".to_owned(),
                OfflineMutationPayload::MoveMessage {
                    to_folder: FolderPath::new("Archive"),
                },
                None,
            ),
            t0 + 20,
        )
        .unwrap()
        .unwrap();

        let mv_claimed = mark_offline_mutation_retrying(&mut conn, &mv_initial.id, t0 + 30)
            .unwrap()
            .unwrap();
        assert_eq!(mv_claimed.status, OfflineMutationStatus::Retrying);

        let mv_followup = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_move_back.clone(),
                FolderPath::new("Archive"),
                MessageUid(302),
                "Move back race".to_owned(),
                OfflineMutationPayload::MoveMessage {
                    to_folder: FolderPath::new("INBOX"),
                },
                None,
            ),
            t0 + 32,
        )
        .unwrap()
        .expect("must insert a new pending MoveMessage row behind in-flight 'retrying' row");

        assert_ne!(mv_followup.id, mv_initial.id);
        assert_eq!(mv_followup.status, OfflineMutationStatus::Pending);
        assert_eq!(mv_followup.folder_path.as_str(), "Archive");

        // If the in-flight move fails, rescheduling preserves its original INBOX -> Archive payload.
        let mv_rescheduled = reschedule_offline_mutation(
            &mut conn,
            &mv_initial.id,
            "network timeout",
            t0 + 35,
            Some(mv_claimed.updated_at_ts),
        )
        .unwrap()
        .unwrap();
        assert_eq!(mv_rescheduled.folder_path.as_str(), "INBOX");
        assert_eq!(
            mv_rescheduled.payload,
            OfflineMutationPayload::MoveMessage {
                to_folder: FolderPath::new("Archive"),
            }
        );

        // 3. DeleteMessage arriving while MoveMessage is 'retrying' must NOT delete the retrying row.
        let msg_del = MessageId::new("work:INBOX:303");
        let mv_del_initial = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_del.clone(),
                FolderPath::new("INBOX"),
                MessageUid(303),
                "Delete while moving".to_owned(),
                OfflineMutationPayload::MoveMessage {
                    to_folder: FolderPath::new("Archive"),
                },
                None,
            ),
            t0 + 40,
        )
        .unwrap()
        .unwrap();
        let _mv_del_claimed =
            mark_offline_mutation_retrying(&mut conn, &mv_del_initial.id, t0 + 50)
                .unwrap()
                .unwrap();

        let del_followup = enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                msg_del.clone(),
                FolderPath::new("Archive"),
                MessageUid(303),
                "Delete while moving".to_owned(),
                OfflineMutationPayload::DeleteMessage,
                None,
            ),
            t0 + 52,
        )
        .unwrap()
        .unwrap();
        assert_ne!(del_followup.id, mv_del_initial.id);
        assert!(
            get_offline_mutation(&mut conn, &mv_del_initial.id)
                .unwrap()
                .is_some(),
            "in-flight retrying MoveMessage must not be deleted by incoming DeleteMessage"
        );
    }

    #[test]
    fn domain_policy_matches_utf8_idn_against_punycode_and_tracker_stats_no_inflation() {
        let mut conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();

        // Punycode policy matches UTF-8 IDN sender and RFC 5322 display name with ':' and '/'
        let pol = upsert_domain_policy(
            &mut conn,
            "xn--bcher-kva.de",
            DomainTrustLevel::Blocked,
            Some("Blocked IDN domain"),
            1000,
        )
        .unwrap();
        assert_eq!(pol.domain, "xn--bcher-kva.de");

        let matched_utf8 = resolve_domain_policy_for_sender(&conn, "alerts@bücher.de")
            .unwrap()
            .expect("UTF-8 IDN sender must match Punycode Blocked policy");
        assert_eq!(matched_utf8.level, DomainTrustLevel::Blocked);

        let matched_display =
            resolve_domain_policy_for_sender(&conn, "\"Billing: EU / DE\" <alerts@bücher.de>")
                .unwrap()
                .expect("RFC 5322 display name with ':' and '/' must match policy");
        assert_eq!(matched_display.level, DomainTrustLevel::Blocked);

        // Tracker stats must not inflate per-host counts when blocked < hosts.len()
        record_message_tracker_stats(
            &mut conn,
            "msg-small-blocked",
            "gmail",
            2,
            &[
                "a.tracker.example".to_owned(),
                "b.tracker.example".to_owned(),
                "c.tracker.example".to_owned(),
                "d.tracker.example".to_owned(),
            ],
            2000,
        )
        .unwrap();

        let stats = get_privacy_shield_stats(&conn, 10).unwrap();
        assert_eq!(stats.total_trackers_blocked, 2);
        let sum_host_blocked: u64 = stats
            .top_tracker_hosts
            .iter()
            .map(|h| h.blocked_count)
            .sum();
        assert_eq!(
            sum_host_blocked, 2,
            "sum of per-host blocked_count must not exceed total_trackers_blocked"
        );
        assert_eq!(stats.top_tracker_hosts.len(), 2);
    }

    #[test]
    fn schema_v10_domain_policies_crud_precedence_and_tracker_stats() {
        let mut conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        // Idempotent second initialization
        crate::schema::initialize_schema(&conn).unwrap();

        let version: i64 = conn
            .query_row("SELECT MAX(version) FROM schema_version", [], |r| r.get(0))
            .unwrap();
        assert_eq!(version, 10);

        // Upsert parent & subdomain policies
        let parent = upsert_domain_policy(
            &mut conn,
            "Partner.COM",
            DomainTrustLevel::Trusted,
            Some("Verified partner"),
            1000,
        )
        .unwrap();
        assert_eq!(parent.domain, "partner.com");
        assert_eq!(parent.created_at_ts, 1000);

        let sub = upsert_domain_policy(
            &mut conn,
            "promo.partner.com",
            DomainTrustLevel::Blocked,
            Some("Marketing subdomain blocked"),
            1010,
        )
        .unwrap();
        assert_eq!(sub.level, DomainTrustLevel::Blocked);

        // Quick-toggle with note: None preserves existing note and created_at_ts
        let parent_toggled = upsert_domain_policy(
            &mut conn,
            "partner.com",
            DomainTrustLevel::Suspicious,
            None,
            1015,
        )
        .unwrap();
        assert_eq!(parent_toggled.created_at_ts, 1000);
        assert_eq!(parent_toggled.updated_at_ts, 1015);
        assert_eq!(parent_toggled.level, DomainTrustLevel::Suspicious);
        assert_eq!(parent_toggled.note, "Verified partner");

        // Update with explicit note preserves created_at_ts and replaces note
        let parent_updated = upsert_domain_policy(
            &mut conn,
            "partner.com",
            DomainTrustLevel::Trusted,
            Some("Updated note"),
            1020,
        )
        .unwrap();
        assert_eq!(parent_updated.created_at_ts, 1000);
        assert_eq!(parent_updated.updated_at_ts, 1020);
        assert_eq!(parent_updated.note, "Updated note");

        // Exact match wins over parent match
        let resolved_sub = resolve_domain_policy_for_sender(&conn, "deals@promo.partner.com")
            .unwrap()
            .unwrap();
        assert_eq!(resolved_sub.domain, "promo.partner.com");
        assert_eq!(resolved_sub.level, DomainTrustLevel::Blocked);

        let resolved_parent = resolve_domain_policy_for_sender(&conn, "billing@eu.partner.com")
            .unwrap()
            .unwrap();
        assert_eq!(resolved_parent.domain, "partner.com");
        assert_eq!(resolved_parent.level, DomainTrustLevel::Trusted);

        // Invalid domain and bare public suffixes rejected
        assert!(
            upsert_domain_policy(
                &mut conn,
                "*.evil.com",
                DomainTrustLevel::Blocked,
                Some(""),
                1030
            )
            .is_err()
        );
        assert!(
            upsert_domain_policy(&mut conn, "co.uk", DomainTrustLevel::Blocked, None, 1031)
                .is_err()
        );

        // Filter listing
        let all = list_domain_policies(&conn, None).unwrap();
        assert_eq!(all.len(), 2);
        let blocked_only = list_domain_policies(&conn, Some(DomainTrustLevel::Blocked)).unwrap();
        assert_eq!(blocked_only.len(), 1);
        assert_eq!(blocked_only[0].domain, "promo.partner.com");

        // Record tracker telemetry and verify deterministic top_tracker_hosts ordering
        record_message_tracker_stats(
            &mut conn,
            "acc:INBOX:1",
            "acc",
            3,
            &["pixel.mailtrack.io".to_owned()],
            2000,
        )
        .unwrap();
        record_message_tracker_stats(
            &mut conn,
            "acc:INBOX:2",
            "acc",
            2,
            &["open.hubspot.net".to_owned(), "a.tracker.net".to_owned()],
            2010,
        )
        .unwrap();
        record_message_tracker_stats(&mut conn, "acc:INBOX:3", "acc", 0, &[], 2020).unwrap();

        let stats = get_privacy_shield_stats(&conn, 5).unwrap();
        assert_eq!(stats.total_trackers_blocked, 5);
        assert_eq!(stats.messages_scanned, 3);
        assert_eq!(stats.messages_with_trackers, 2);
        assert_eq!(stats.trusted_policy_count, 1);
        assert_eq!(stats.blocked_policy_count, 1);
        assert_eq!(stats.suspicious_policy_count, 0);
        assert_eq!(stats.top_tracker_hosts.len(), 3);
        assert_eq!(stats.top_tracker_hosts[0].host, "pixel.mailtrack.io");
        assert_eq!(stats.top_tracker_hosts[0].blocked_count, 3);
        // Tie-breaker: host ascending ("a.tracker.net" before "open.hubspot.net")
        assert_eq!(stats.top_tracker_hosts[1].host, "a.tracker.net");
        assert_eq!(stats.top_tracker_hosts[2].host, "open.hubspot.net");

        // Delete policy
        assert!(delete_domain_policy(&mut conn, "promo.partner.com").unwrap());
        assert!(!delete_domain_policy(&mut conn, "promo.partner.com").unwrap());
    }

    #[test]
    fn upsert_message_propagates_domain_policy_sqlite_error() {
        let mut conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        upsert_account(&mut conn, &sample_account()).unwrap();

        let make_input = |uid: u32, from_addr: &str| UpsertMessageInput {
            id: MessageId::new(format!("work:INBOX:{uid}")),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(uid),
            message_id_header: Some(format!("<policy-err-{uid}@example.com>")),
            thread_id: format!("thread-policy-{uid}"),
            in_reply_to: None,
            references: vec![],
            subject: "Policy test".to_owned(),
            from_name: Some("Sender".to_owned()),
            from_addr: from_addr.to_owned(),
            to: vec![EmailAddress::new(None, "me@example.com")],
            cc: vec![],
            date_ts: 1_735_276_800,
            snippet: "Hello".to_owned(),
            text_body: "Hello world".to_owned(),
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
            authentication_results: None,
            reply_to: None,
            raw_size: 128,
        };

        // Invalid sender domain still returns Ok(None) from resolve_domain_policy_for_sender
        upsert_message(&mut conn, &make_input(1, "not-a-valid-domain")).unwrap();

        // Simulate a SQLite error inside resolve_domain_policy_for_sender by dropping domain_policies
        conn.execute("DROP TABLE domain_policies", []).unwrap();
        let err = upsert_message(&mut conn, &make_input(2, "alice@partner.com")).unwrap_err();
        assert!(
            matches!(err, crate::StoreError::Sqlite(_)),
            "expected SQLite error propagation, got: {err:?}"
        );
    }

    #[test]
    fn update_message_otp_and_backfill_verification_codes_work_idempotently() {
        let mut conn = Connection::open_in_memory().unwrap();
        crate::schema::initialize_schema(&conn).unwrap();
        upsert_account(&mut conn, &sample_account()).unwrap();

        let make_msg =
            |id: &str, uid: u32, subject: &str, text_body: &str, html_body: Option<&str>| {
                UpsertMessageInput {
                    id: MessageId::new(id),
                    account_id: AccountId::new("work"),
                    folder_path: FolderPath::new("INBOX"),
                    uid: MessageUid(uid),
                    message_id_header: Some(format!("<{id}@example.com>")),
                    thread_id: format!("thread-{id}"),
                    in_reply_to: None,
                    references: vec![],
                    subject: subject.to_owned(),
                    from_name: Some("Microsoft 帐户团队".to_owned()),
                    from_addr: "account-security-noreply@accountprotection.microsoft.com"
                        .to_owned(),
                    to: vec![EmailAddress::new(None, "me@qq.com")],
                    cc: vec![],
                    date_ts: 1_735_276_800 + i64::from(uid),
                    snippet: text_body.chars().take(120).collect(),
                    text_body: text_body.to_owned(),
                    html_body: html_body.map(ToOwned::to_owned),
                    attachments: vec![],
                    is_read: false,
                    is_starred: false,
                    is_draft: false,
                    needs_reply: true,
                    snooze_until_ts: None,
                    follow_up_at_ts: None,
                    otp_code: None,
                    otp_service: None,
                    is_automated: true,
                    list_unsubscribe_url: None,
                    list_unsubscribe_mailto: None,
                    list_unsubscribe_post: false,
                    authentication_results: None,
                    reply_to: None,
                    raw_size: 256,
                }
            };

        // Seed a historical Microsoft Chinese security code email that previously had otp_code = NULL & category = updates
        let hist_id = MessageId::new("qq:INBOX:101");
        upsert_message(
            &mut conn,
            &make_msg(
                "qq:INBOX:101",
                101,
                "个人 Microsoft 帐户安全代码",
                "请对个人 Microsoft 帐户使用以下安全代码。\n\n安全代码: 527695",
                None,
            ),
        )
        .unwrap();
        conn.execute(
            "UPDATE messages SET mail_category = 'updates', category_source = 'rule', needs_reply = 1 WHERE id = ?1",
            params![&hist_id.0],
        )
        .unwrap();

        // First backfill detects 527695, promotes category to primary, clears needs_reply
        let updated_first = backfill_verification_codes_if_needed(&mut conn).unwrap();
        assert_eq!(updated_first, 1);
        let summary = get_message_summary(&mut conn, &hist_id).unwrap();
        assert_eq!(summary.otp_code.as_deref(), Some("527695"));
        assert_eq!(summary.otp_service.as_deref(), Some("Microsoft 帐户团队"));
        assert_eq!(summary.category, MailCategory::Primary);
        assert!(!summary.needs_reply);

        // Second backfill_if_needed skips via kv_settings marker
        let updated_second = backfill_verification_codes_if_needed(&mut conn).unwrap();
        assert_eq!(updated_second, 0);

        // Direct update_message_otp promotes rule category but preserves manual category
        let manual_id = MessageId::new("qq:INBOX:102");
        upsert_message(
            &mut conn,
            &make_msg("qq:INBOX:102", 102, "Manual test", "Hello", None),
        )
        .unwrap();
        conn.execute(
            "UPDATE messages SET mail_category = 'updates', category_source = 'manual', needs_reply = 1 WHERE id = ?1",
            params![&manual_id.0],
        )
        .unwrap();

        let changed = update_message_otp(&mut conn, &manual_id, "849201", Some("Example")).unwrap();
        assert!(changed);
        let manual_summary = get_message_summary(&mut conn, &manual_id).unwrap();
        assert_eq!(manual_summary.otp_code.as_deref(), Some("849201"));
        assert_eq!(manual_summary.otp_service.as_deref(), Some("Example"));
        assert_eq!(manual_summary.category, MailCategory::Updates);
        assert!(!manual_summary.needs_reply);

        // Re-running update_message_otp when otp_code is already set is a no-op
        assert!(!update_message_otp(&mut conn, &manual_id, "999999", None).unwrap());
    }
}
