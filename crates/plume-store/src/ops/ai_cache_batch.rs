#![forbid(unsafe_code)]

use std::collections::{HashMap, HashSet};

use rusqlite::{Connection, params, params_from_iter};

use super::now_unix;
use crate::StoreResult;

const AI_CACHE_BATCH_CHUNK_SIZE: usize = 100;

/// Fetches multiple `ai_cache` entries by key in chunked `IN (...)` queries.
/// Deduplicates non-empty keys and returns a map of `cache_key -> content_json`.
pub fn get_ai_cache_batch(
    conn: &Connection,
    keys: &[String],
) -> StoreResult<HashMap<String, String>> {
    let mut unique_keys: Vec<&str> = Vec::with_capacity(keys.len());
    let mut seen: HashSet<&str> = HashSet::with_capacity(keys.len());
    for raw in keys {
        let trimmed = raw.trim();
        if trimmed.is_empty() {
            continue;
        }
        if seen.insert(trimmed) {
            unique_keys.push(trimmed);
        }
    }

    if unique_keys.is_empty() {
        return Ok(HashMap::new());
    }

    let mut out: HashMap<String, String> = HashMap::with_capacity(unique_keys.len());
    for chunk in unique_keys.chunks(AI_CACHE_BATCH_CHUNK_SIZE) {
        let placeholders = vec!["?"; chunk.len()].join(", ");
        let sql = format!(
            "SELECT cache_key, content_json FROM ai_cache WHERE cache_key IN ({placeholders})"
        );
        let mut stmt = conn.prepare(&sql)?;
        let rows = stmt.query_map(params_from_iter(chunk.iter().copied()), |r| {
            Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?))
        })?;
        for row in rows {
            let (k, v) = row?;
            out.insert(k, v);
        }
    }

    Ok(out)
}

/// Upserts multiple `(cache_key, kind, content_json)` entries into `ai_cache`
/// inside a single SQLite transaction.
pub fn set_ai_cache_batch(
    conn: &mut Connection,
    entries: &[(String, String, String)],
) -> StoreResult<()> {
    if entries.is_empty() {
        return Ok(());
    }

    let now_ts = now_unix();
    let tx = conn.transaction()?;
    {
        let mut stmt = tx.prepare(
            "INSERT INTO ai_cache (cache_key, kind, content_json, created_at_ts)
             VALUES (?1, ?2, ?3, ?4)
             ON CONFLICT(cache_key) DO UPDATE SET
                 kind = excluded.kind,
                 content_json = excluded.content_json,
                 created_at_ts = excluded.created_at_ts",
        )?;
        for (key, kind, content_json) in entries {
            let trimmed_key = key.trim();
            if trimmed_key.is_empty() {
                continue;
            }
            stmt.execute(params![
                trimmed_key,
                kind.as_str(),
                content_json.as_str(),
                now_ts
            ])?;
        }
    }
    tx.commit()?;
    Ok(())
}
