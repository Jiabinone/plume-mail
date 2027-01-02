use super::now_unix;
use crate::{StoreError, StoreResult};
use plume_core::{AliasId, AppSettings, TempAlias, TempMessage};
use rusqlite::{Connection, OptionalExtension, params};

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

/// Deletes expired entries from `ai_cache`, applying `short_ttl_secs` to short-lived
/// digest/briefing/batch entries and `default_ttl_secs` to general cached AI outputs.
pub fn purge_expired_ai_cache(
    conn: &mut Connection,
    now_ts: i64,
    short_ttl_secs: i64,
    default_ttl_secs: i64,
) -> StoreResult<usize> {
    let short_cutoff = now_ts.saturating_sub(short_ttl_secs.max(0));
    let default_cutoff = now_ts.saturating_sub(default_ttl_secs.max(0));
    let n = conn.execute(
        "DELETE FROM ai_cache
         WHERE (
             (cache_key LIKE 'tr:nl_digest:%' OR kind IN ('ai.daily_briefing', 'ai.batch_analyze'))
             AND created_at_ts <= ?1
         )
         OR created_at_ts <= ?2",
        params![short_cutoff, default_cutoff],
    )?;
    Ok(n)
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
