use super::{map_sender_preference, normalize_sender_addr};
use crate::{StoreError, StoreResult};
use plume_core::{AccountId, MailCategory, MessageId, SenderPreference, SubscriptionSenderSummary};
use rusqlite::{Connection, OptionalExtension, params};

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
