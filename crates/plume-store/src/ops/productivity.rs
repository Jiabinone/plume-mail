use crate::{StoreError, StoreResult};
use plume_core::{ReplyTemplate, SavedSearch, normalize_template_shortcut};
use rusqlite::{Connection, OptionalExtension, Row, params};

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
