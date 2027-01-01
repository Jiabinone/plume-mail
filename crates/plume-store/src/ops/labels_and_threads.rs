use crate::{StoreError, StoreResult};
use plume_core::{MailLabel, MessageId, MessageSummary, normalize_label};
use rusqlite::{Connection, OptionalExtension, params};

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

pub fn merge_labels(
    conn: &mut Connection,
    source_label_ids: &[String],
    target_label_id: &str,
    delete_sources: bool,
    now_ts: i64,
) -> StoreResult<(usize, usize, MailLabel, Vec<MailLabel>)> {
    let target_id = target_label_id.trim();
    if target_id.is_empty() {
        return Err(StoreError::InvalidState(
            "target_label_id cannot be empty".to_owned(),
        ));
    }

    let mut clean_source_ids = Vec::new();
    let mut seen_sources = std::collections::HashSet::new();
    for raw in source_label_ids {
        let trimmed = raw.trim();
        if trimmed.is_empty() {
            continue;
        }
        if trimmed == target_id {
            return Err(StoreError::InvalidState(
                "cannot merge a label into itself".to_owned(),
            ));
        }
        if seen_sources.insert(trimmed.to_owned()) {
            clean_source_ids.push(trimmed.to_owned());
        }
    }
    if clean_source_ids.is_empty() {
        return Err(StoreError::InvalidState(
            "source_label_ids cannot be empty".to_owned(),
        ));
    }

    let tx = conn.transaction()?;

    let target_exists: Option<i32> = tx
        .query_row(
            "SELECT 1 FROM labels WHERE id = ?1",
            params![target_id],
            |r| r.get(0),
        )
        .optional()?;
    if target_exists.is_none() {
        return Err(StoreError::NotFound(format!("label '{target_id}'")));
    }

    for src_id in &clean_source_ids {
        let src_exists: Option<i32> = tx
            .query_row("SELECT 1 FROM labels WHERE id = ?1", params![src_id], |r| {
                r.get(0)
            })
            .optional()?;
        if src_exists.is_none() {
            return Err(StoreError::NotFound(format!("label '{src_id}'")));
        }
    }

    let mut migrated_links = 0usize;
    for src_id in &clean_source_ids {
        let migrated = tx.execute(
            "INSERT OR IGNORE INTO message_labels (message_id, label_id, created_at_ts)
             SELECT message_id, ?1, ?2 FROM message_labels WHERE label_id = ?3",
            params![target_id, now_ts, src_id],
        )?;
        migrated_links += migrated;
        if delete_sources {
            tx.execute("DELETE FROM labels WHERE id = ?1", params![src_id])?;
        }
    }

    tx.execute(
        "UPDATE labels SET updated_at_ts = ?1 WHERE id = ?2",
        params![now_ts, target_id],
    )?;

    tx.commit()?;

    let labels = list_labels(conn)?;
    let target_label = labels
        .iter()
        .find(|l| l.id == target_id)
        .cloned()
        .ok_or_else(|| StoreError::NotFound(format!("label '{target_id}'")))?;

    Ok((clean_source_ids.len(), migrated_links, target_label, labels))
}

pub fn reorder_labels(
    conn: &mut Connection,
    label_ids: &[String],
    now_ts: i64,
) -> StoreResult<Vec<MailLabel>> {
    let tx = conn.transaction()?;

    let existing_ids: Vec<(String, i64)> = {
        let mut stmt = tx.prepare(
            "SELECT id, position FROM labels
             ORDER BY position ASC, unicode_lower(name) ASC, id ASC",
        )?;
        let rows = stmt.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, i64>(1)?)))?;
        let mut items = Vec::new();
        for row in rows {
            items.push(row?);
        }
        items
    };

    let existing_map: std::collections::HashMap<&str, i64> = existing_ids
        .iter()
        .map(|(id, pos)| (id.as_str(), *pos))
        .collect();

    let mut ordered_ids = Vec::with_capacity(existing_ids.len());
    let mut seen = std::collections::HashSet::with_capacity(existing_ids.len());

    for raw in label_ids {
        let trimmed = raw.trim();
        if !trimmed.is_empty() && existing_map.contains_key(trimmed) && seen.insert(trimmed) {
            ordered_ids.push(trimmed.to_owned());
        }
    }
    for (id, _) in &existing_ids {
        if seen.insert(id.as_str()) {
            ordered_ids.push(id.clone());
        }
    }

    for (idx, id) in ordered_ids.iter().enumerate() {
        let target_pos = idx as i64;
        if existing_map.get(id.as_str()).copied() != Some(target_pos) {
            tx.execute(
                "UPDATE labels SET position = ?1, updated_at_ts = ?2 WHERE id = ?3",
                params![target_pos, now_ts, id],
            )?;
        }
    }

    tx.commit()?;
    list_labels(conn)
}
