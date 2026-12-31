use super::escape_like;
use crate::{ListAttachmentsQuery, StoreResult};
use plume_core::{
    AccountId, AttachmentCategory, AttachmentMeta, IndexedAttachmentItem, MessageId,
    classify_attachment,
};
use rusqlite::{Connection, params};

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

pub(super) fn deduped_visible_attachments_cte() -> String {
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
