use super::get_message_summary;
use super::{body_cache_key, normalize_sender_addr, now_unix, resolve_domain_policy_for_sender};
use crate::{StoreError, StoreResult, UpsertMessageInput};
use plume_core::{
    AccountConfig, AccountId, AuthCheckStatus, EmailAddress, FolderPath, MailCategory, MessageId,
    MessageSummary, OtpRecord, SecurityAnalysisInput, TriageInput, analyze_message_security,
    apply_domain_trust_policy, classify_attachment, classify_message, parse_authentication_results,
};
use rusqlite::{Connection, OptionalExtension, params};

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
