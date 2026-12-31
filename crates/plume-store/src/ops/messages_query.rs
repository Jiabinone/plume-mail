use super::attachments::deduped_visible_attachments_cte;
use super::record_message_tracker_stats;
use super::{
    body_cache_key, hydrate_message_labels, hydrate_muted_threads, map_message_summary, now_unix,
    resolve_domain_policy_for_sender,
};
use crate::{ListMessagesQuery, StoreError, StoreResult};
use plume_core::{
    AttachmentMeta, AuthCheckStatus, EmailAddress, EmailAuthResults, MessageDetail, MessageId,
    MessageSummary, SecurityAnalysisInput, SmartFolder, SmartFolderCounts,
    analyze_message_security, apply_domain_trust_policy, sanitize_email_html,
};
use rusqlite::{Connection, OptionalExtension, params};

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

pub fn message_exists(conn: &mut Connection, message_id: &MessageId) -> StoreResult<bool> {
    let exists: bool = conn.query_row(
        "SELECT EXISTS(SELECT 1 FROM messages WHERE id = ?1)",
        params![message_id.as_str()],
        |r| r.get::<_, i32>(0),
    )? != 0;
    Ok(exists)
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
