use super::{now_unix, parse_sync_state};
use crate::{StoreError, StoreResult};
use plume_core::{
    AccountConfig, AccountId, AccountInfo, AccountSyncState, FolderInfo, FolderPath, SpecialUse,
};
use rusqlite::{Connection, OptionalExtension, Row, params};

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
