#![forbid(unsafe_code)]

use super::escape_like;
use crate::StoreResult;
use rusqlite::{Connection, Row, params};
use std::collections::{HashMap, HashSet};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StoredTranslationGlossaryEntry {
    pub id: String,
    pub source_term: String,
    pub source_norm: String,
    pub target_term: String,
    pub preserve_original: bool,
    pub note: String,
    pub domain: String,
    pub is_enabled: bool,
    pub created_at_ts: i64,
    pub updated_at_ts: i64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct UpsertTranslationGlossaryInput {
    pub id: Option<String>,
    pub source_term: String,
    pub target_term: String,
    pub preserve_original: bool,
    pub note: String,
    pub domain: String,
    pub is_enabled: bool,
}

pub fn normalize_glossary_term(raw: &str) -> String {
    raw.trim().to_lowercase()
}

pub fn normalize_glossary_domain(raw: &str) -> String {
    let trimmed = raw.trim().to_ascii_lowercase();
    if trimmed.is_empty() {
        "general".to_owned()
    } else {
        trimmed
    }
}

fn map_glossary_row(r: &Row<'_>) -> rusqlite::Result<StoredTranslationGlossaryEntry> {
    Ok(StoredTranslationGlossaryEntry {
        id: r.get(0)?,
        source_term: r.get(1)?,
        source_norm: r.get(2)?,
        target_term: r.get(3)?,
        preserve_original: r.get::<_, i64>(4)? != 0,
        note: r.get(5)?,
        domain: r.get(6)?,
        is_enabled: r.get::<_, i64>(7)? != 0,
        created_at_ts: r.get(8)?,
        updated_at_ts: r.get(9)?,
    })
}

pub fn list_translation_glossary(
    conn: &Connection,
    query: Option<&str>,
    domain: Option<&str>,
    enabled_only: bool,
) -> StoreResult<Vec<StoredTranslationGlossaryEntry>> {
    let domain_filter = domain
        .map(str::trim)
        .filter(|s| !s.is_empty() && !s.eq_ignore_ascii_case("all"))
        .map(str::to_ascii_lowercase);
    let query_pattern = query
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(|q| format!("%{}%", escape_like(&q.to_lowercase())));

    let mut sql = String::from(
        "SELECT id, source_term, source_norm, target_term, preserve_original,
                note, domain, is_enabled, created_at_ts, updated_at_ts
         FROM translation_glossary
         WHERE 1 = 1",
    );
    let mut param_values: Vec<String> = Vec::new();

    if enabled_only {
        sql.push_str(" AND is_enabled = 1");
    }
    if let Some(d) = domain_filter {
        param_values.push(d);
        let idx = param_values.len();
        sql.push_str(&format!(" AND lower(domain) = ?{idx}"));
    }
    if let Some(pattern) = query_pattern {
        param_values.push(pattern);
        let idx = param_values.len();
        sql.push_str(&format!(
            " AND (unicode_lower(source_term) LIKE ?{idx} ESCAPE '\\'
                OR unicode_lower(target_term) LIKE ?{idx} ESCAPE '\\'
                OR unicode_lower(note) LIKE ?{idx} ESCAPE '\\')"
        ));
    }

    sql.push_str(" ORDER BY is_enabled DESC, updated_at_ts DESC, source_norm ASC");

    let mut stmt = conn.prepare(&sql)?;
    let rows = match param_values.as_slice() {
        [] => stmt.query_map([], map_glossary_row)?,
        [p1] => stmt.query_map(params![p1], map_glossary_row)?,
        [p1, p2] => stmt.query_map(params![p1, p2], map_glossary_row)?,
        _ => unreachable!("at most two bound filter parameters"),
    };

    let mut out = Vec::new();
    for row in rows {
        out.push(row?);
    }
    Ok(out)
}

struct NormalizedGlossaryRow {
    id: String,
    source_term: String,
    source_norm: String,
    target_term: String,
    preserve_original: bool,
    note: String,
    domain: String,
    is_enabled: bool,
}

fn normalize_input_batch(entries: &[UpsertTranslationGlossaryInput]) -> Vec<NormalizedGlossaryRow> {
    let mut order: Vec<String> = Vec::new();
    let mut map: HashMap<String, NormalizedGlossaryRow> = HashMap::new();

    for entry in entries {
        let source_term = entry.source_term.trim();
        if source_term.is_empty() {
            continue;
        }
        let source_norm = normalize_glossary_term(source_term);
        if source_norm.is_empty() {
            continue;
        }
        let trimmed_target = entry.target_term.trim();
        let preserve_original = entry.preserve_original || trimmed_target.is_empty();
        let target_term = if preserve_original {
            String::new()
        } else {
            trimmed_target.to_owned()
        };
        let note = entry.note.trim().to_owned();
        let domain = normalize_glossary_domain(&entry.domain);
        let id = entry
            .id
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(ToOwned::to_owned)
            .unwrap_or_else(|| uuid::Uuid::new_v4().to_string());

        if !map.contains_key(&source_norm) {
            order.push(source_norm.clone());
        }
        map.insert(
            source_norm.clone(),
            NormalizedGlossaryRow {
                id,
                source_term: source_term.to_owned(),
                source_norm,
                target_term,
                preserve_original,
                note,
                domain,
                is_enabled: entry.is_enabled,
            },
        );
    }

    order
        .into_iter()
        .filter_map(|key| map.remove(&key))
        .collect()
}

pub fn upsert_translation_glossary_batch(
    conn: &mut Connection,
    entries: &[UpsertTranslationGlossaryInput],
    now_ts: i64,
) -> StoreResult<(u64, Vec<StoredTranslationGlossaryEntry>)> {
    let normalized = normalize_input_batch(entries);
    if normalized.is_empty() {
        let current = list_translation_glossary(conn, None, None, false)?;
        return Ok((0, current));
    }

    let tx = conn.transaction()?;
    let mut upserted_count: u64 = 0;
    {
        let mut stmt = tx.prepare(
            "INSERT INTO translation_glossary (
                 id, source_term, source_norm, target_term, preserve_original,
                 note, domain, is_enabled, created_at_ts, updated_at_ts
             ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?9)
             ON CONFLICT(source_norm) DO UPDATE SET
                 source_term = excluded.source_term,
                 target_term = excluded.target_term,
                 preserve_original = excluded.preserve_original,
                 note = excluded.note,
                 domain = excluded.domain,
                 is_enabled = excluded.is_enabled,
                 updated_at_ts = excluded.updated_at_ts",
        )?;
        for item in &normalized {
            stmt.execute(params![
                item.id,
                item.source_term,
                item.source_norm,
                item.target_term,
                i64::from(item.preserve_original),
                item.note,
                item.domain,
                i64::from(item.is_enabled),
                now_ts,
            ])?;
            upserted_count = upserted_count.saturating_add(1);
        }
    }
    tx.commit()?;

    let current = list_translation_glossary(conn, None, None, false)?;
    Ok((upserted_count, current))
}

pub fn replace_translation_glossary(
    conn: &mut Connection,
    entries: &[UpsertTranslationGlossaryInput],
    now_ts: i64,
) -> StoreResult<Vec<StoredTranslationGlossaryEntry>> {
    let normalized = normalize_input_batch(entries);
    let tx = conn.transaction()?;

    let mut existing_meta: HashMap<String, (String, i64)> = HashMap::new();
    {
        let mut meta_stmt =
            tx.prepare("SELECT source_norm, id, created_at_ts FROM translation_glossary")?;
        let rows = meta_stmt.query_map([], |r| {
            Ok((
                r.get::<_, String>(0)?,
                r.get::<_, String>(1)?,
                r.get::<_, i64>(2)?,
            ))
        })?;
        for row in rows {
            let (source_norm, id, created_at_ts) = row?;
            existing_meta.insert(source_norm, (id, created_at_ts));
        }
    }

    tx.execute("DELETE FROM translation_glossary", [])?;

    {
        let mut insert_stmt = tx.prepare(
            "INSERT INTO translation_glossary (
                 id, source_term, source_norm, target_term, preserve_original,
                 note, domain, is_enabled, created_at_ts, updated_at_ts
             ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)",
        )?;
        for item in &normalized {
            let (stable_id, created_at_ts) = existing_meta
                .get(&item.source_norm)
                .map(|(existing_id, created)| (existing_id.as_str(), *created))
                .unwrap_or((item.id.as_str(), now_ts));
            insert_stmt.execute(params![
                stable_id,
                item.source_term,
                item.source_norm,
                item.target_term,
                i64::from(item.preserve_original),
                item.note,
                item.domain,
                i64::from(item.is_enabled),
                created_at_ts,
                now_ts,
            ])?;
        }
    }
    tx.commit()?;

    list_translation_glossary(conn, None, None, false)
}

pub fn delete_translation_glossary(conn: &mut Connection, ids: &[String]) -> StoreResult<u64> {
    let mut seen = HashSet::new();
    let unique_ids: Vec<&str> = ids
        .iter()
        .map(|s| s.trim())
        .filter(|s| !s.is_empty() && seen.insert(*s))
        .collect();
    if unique_ids.is_empty() {
        return Ok(0);
    }

    let tx = conn.transaction()?;
    let mut deleted: u64 = 0;
    {
        let mut stmt = tx.prepare("DELETE FROM translation_glossary WHERE id = ?1")?;
        for id in unique_ids {
            let affected = stmt.execute(params![id])?;
            deleted = deleted.saturating_add(affected as u64);
        }
    }
    tx.commit()?;
    Ok(deleted)
}

fn is_ascii_word_char(ch: char) -> bool {
    ch.is_ascii_alphanumeric() || ch == '_'
}

/// Checks whether `needle_norm` (already lowercased & trimmed) appears in `haystack_lower`.
/// For terms bounded by ASCII word characters, enforces word boundaries so short acronyms
/// like `SLA` or `ARR` do not falsely match substrings inside unrelated English words.
pub fn glossary_term_matches_lower(haystack_lower: &str, needle_norm: &str) -> bool {
    if haystack_lower.is_empty() || needle_norm.is_empty() {
        return false;
    }
    let starts_ascii_word = needle_norm.chars().next().is_some_and(is_ascii_word_char);
    let ends_ascii_word = needle_norm
        .chars()
        .next_back()
        .is_some_and(is_ascii_word_char);

    if !starts_ascii_word && !ends_ascii_word {
        return haystack_lower.contains(needle_norm);
    }

    let mut search_offset = 0;
    while search_offset <= haystack_lower.len() {
        let Some(rel_idx) = haystack_lower[search_offset..].find(needle_norm) else {
            return false;
        };
        let match_start = search_offset + rel_idx;
        let match_end = match_start + needle_norm.len();

        let left_ok = if starts_ascii_word {
            haystack_lower[..match_start]
                .chars()
                .next_back()
                .is_none_or(|c| !is_ascii_word_char(c))
        } else {
            true
        };
        let right_ok = if ends_ascii_word {
            haystack_lower[match_end..]
                .chars()
                .next()
                .is_none_or(|c| !is_ascii_word_char(c))
        } else {
            true
        };

        if left_ok && right_ok {
            return true;
        }

        // Advance safely by one UTF-8 character past `match_start`.
        let step = haystack_lower[match_start..]
            .chars()
            .next()
            .map_or(1, char::len_utf8);
        search_offset = match_start + step;
    }

    false
}

/// Pure matcher over an in-memory slice of glossary entries, useful for both SQLite-backed
/// queries and demo-mode overlays.
pub fn match_glossary_entries_against_text(
    entries: &[StoredTranslationGlossaryEntry],
    text: &str,
    max_items: usize,
) -> Vec<StoredTranslationGlossaryEntry> {
    let trimmed = text.trim();
    if trimmed.is_empty() || entries.is_empty() {
        return Vec::new();
    }
    let limit = max_items.clamp(1, 100);
    let haystack_lower = trimmed.to_lowercase();

    let mut matched: Vec<StoredTranslationGlossaryEntry> = entries
        .iter()
        .filter(|entry| {
            entry.is_enabled && glossary_term_matches_lower(&haystack_lower, &entry.source_norm)
        })
        .cloned()
        .collect();

    matched.sort_by(|a, b| {
        b.source_norm
            .chars()
            .count()
            .cmp(&a.source_norm.chars().count())
            .then_with(|| b.updated_at_ts.cmp(&a.updated_at_ts))
            .then_with(|| a.source_norm.cmp(&b.source_norm))
    });
    matched.truncate(limit);
    matched
}

pub fn match_translation_glossary_for_text(
    conn: &Connection,
    text: &str,
    max_items: usize,
) -> StoreResult<Vec<StoredTranslationGlossaryEntry>> {
    if text.trim().is_empty() {
        return Ok(Vec::new());
    }
    let enabled = list_translation_glossary(conn, None, None, true)?;
    Ok(match_glossary_entries_against_text(&enabled, text, max_items))
}
