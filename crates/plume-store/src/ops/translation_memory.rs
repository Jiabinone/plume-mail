#![forbid(unsafe_code)]

use super::escape_like;
use crate::StoreResult;
use rusqlite::{Connection, OptionalExtension, params};
use serde_json::Value;
use std::collections::{BTreeMap, HashSet};

const TRANSLATION_CACHE_WHERE_SQL: &str =
    "(kind IN ('email_translation', 'ai.translate_stream') OR cache_key LIKE 'list_row|%')";

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StoredTranslationKindBreakdown {
    pub kind: String,
    pub count: u64,
    pub total_bytes: u64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StoredTranslationLangBreakdown {
    pub target_language: String,
    pub count: u64,
    pub total_bytes: u64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StoredSenderTranslationOverride {
    pub sender_addr: String,
    pub auto_translate: Option<bool>,
    pub display_mode: Option<String>,
    pub engine: Option<String>,
    pub updated_at_ts: i64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StoredTranslationMemorySummary {
    pub total_entries: u64,
    pub total_bytes: u64,
    pub oldest_created_at_ts: Option<i64>,
    pub newest_created_at_ts: Option<i64>,
    pub by_kind: Vec<StoredTranslationKindBreakdown>,
    pub by_target_language: Vec<StoredTranslationLangBreakdown>,
    pub sender_overrides: Vec<StoredSenderTranslationOverride>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StoredTranslationMemoryEntry {
    pub cache_key: String,
    pub kind: String,
    pub target_language: String,
    pub source_language: Option<String>,
    pub subject_preview: String,
    pub body_preview: String,
    pub byte_size: u64,
    pub created_at_ts: i64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StoredTranslationMemoryList {
    pub total_matched: u64,
    pub entries: Vec<StoredTranslationMemoryEntry>,
}

fn sql_i64_to_u64(v: i64) -> u64 {
    u64::try_from(v).unwrap_or(0)
}

pub fn classify_translation_kind(cache_key: &str, raw_kind: &str) -> &'static str {
    if cache_key.starts_with("list_row|") || cache_key.starts_with("tr:list_row|") {
        "list_row"
    } else if raw_kind == "ai.translate_stream" || cache_key.starts_with("ai.translate_stream:") {
        "stream"
    } else {
        "reader"
    }
}

pub fn normalize_translation_kind_filter(raw: Option<&str>) -> Option<&'static str> {
    let norm = raw?.trim().to_ascii_lowercase();
    match norm.as_str() {
        "" | "all" => None,
        "reader" | "email_translation" => Some("reader"),
        "stream" | "ai.translate_stream" => Some("stream"),
        "list_row" | "list" => Some("list_row"),
        _ => None,
    }
}

pub fn normalize_language_code(raw: &str) -> String {
    let norm = raw.trim().replace('_', "-").to_ascii_lowercase();
    if norm.is_empty() {
        return "unknown".to_owned();
    }
    if norm == "zh"
        || norm.starts_with("zh-hans")
        || norm.starts_with("zh-cn")
        || norm.starts_with("zh-sg")
    {
        "zh-Hans".to_owned()
    } else if norm.starts_with("zh-hant")
        || norm.starts_with("zh-tw")
        || norm.starts_with("zh-hk")
    {
        "zh-Hant".to_owned()
    } else if norm == "en" || norm.starts_with("en-") {
        "en".to_owned()
    } else if norm == "ja" || norm == "jp" || norm.starts_with("ja-") {
        "ja".to_owned()
    } else if norm == "ko" || norm == "kr" || norm.starts_with("ko-") {
        "ko".to_owned()
    } else if norm == "fr" || norm.starts_with("fr-") {
        "fr".to_owned()
    } else if norm == "de" || norm.starts_with("de-") {
        "de".to_owned()
    } else if norm == "es" || norm.starts_with("es-") {
        "es".to_owned()
    } else {
        norm
    }
}

fn is_known_lang_token(token: &str) -> bool {
    let norm = token.trim().replace('_', "-").to_ascii_lowercase();
    matches!(
        norm.as_str(),
        "zh" | "zh-hans"
            | "zh-cn"
            | "zh-sg"
            | "zh-hant"
            | "zh-tw"
            | "zh-hk"
            | "en"
            | "en-us"
            | "en-gb"
            | "ja"
            | "ja-jp"
            | "ko"
            | "ko-kr"
            | "fr"
            | "fr-fr"
            | "de"
            | "de-de"
            | "es"
            | "es-es"
    )
}

fn extract_lang_from_cache_key(cache_key: &str) -> Option<String> {
    if let Some(rest) = cache_key
        .strip_prefix("tr:list_row|")
        .or_else(|| cache_key.strip_prefix("list_row|"))
    {
        let mut parts = rest.split('|');
        let _msg_id = parts.next();
        if let Some(lang) = parts.next().filter(|s| !s.trim().is_empty()) {
            return Some(normalize_language_code(lang));
        }
    }
    for segment in cache_key.split([':', '|', '/']) {
        if is_known_lang_token(segment) {
            return Some(normalize_language_code(segment));
        }
    }
    None
}

fn json_string_field<'a>(obj: &'a serde_json::Map<String, Value>, keys: &[&str]) -> Option<&'a str> {
    for key in keys {
        if let Some(val) = obj.get(*key).and_then(Value::as_str) {
            let trimmed = val.trim();
            if !trimmed.is_empty() {
                return Some(trimmed);
            }
        }
    }
    None
}

fn truncate_utf8(raw: &str, max_chars: usize) -> String {
    let compact: String = raw
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ");
    let mut chars = compact.chars();
    let prefix: String = chars.by_ref().take(max_chars).collect();
    if chars.next().is_some() {
        format!("{prefix}…")
    } else {
        prefix
    }
}

fn parse_entry(
    cache_key: String,
    raw_kind: &str,
    content_json: &str,
    byte_size: u64,
    created_at_ts: i64,
) -> StoredTranslationMemoryEntry {
    let logical_kind = classify_translation_kind(&cache_key, raw_kind).to_owned();
    let parsed_val: Option<Value> = serde_json::from_str(content_json).ok();
    let obj = parsed_val.as_ref().and_then(Value::as_object);

    let target_language = obj
        .and_then(|m| {
            json_string_field(
                m,
                &[
                    "target_language",
                    "targetLanguage",
                    "target_lang",
                    "targetLang",
                ],
            )
        })
        .map(normalize_language_code)
        .or_else(|| extract_lang_from_cache_key(&cache_key))
        .unwrap_or_else(|| "unknown".to_owned());

    let source_language = obj
        .and_then(|m| {
            json_string_field(
                m,
                &[
                    "source_language",
                    "sourceLanguage",
                    "source_lang",
                    "sourceLanguageCode",
                ],
            )
        })
        .map(normalize_language_code)
        .filter(|s| s != "unknown");

    let subject_preview = obj
        .and_then(|m| {
            json_string_field(
                m,
                &[
                    "translated_subject",
                    "translatedSubject",
                    "subject",
                    "translatedTitle",
                    "original_subject",
                ],
            )
        })
        .map(|s| truncate_utf8(s, 140))
        .unwrap_or_default();

    let body_preview = obj
        .and_then(|m| {
            if let Some(direct) = json_string_field(
                m,
                &[
                    "translated_body",
                    "translatedBody",
                    "translated_text",
                    "translatedText",
                    "translated_snippet",
                    "translatedSnippet",
                    "snippet",
                ],
            ) {
                return Some(truncate_utf8(direct, 320));
            }
            if let Some(arr) = m.get("paragraphs").and_then(Value::as_array) {
                let joined: Vec<&str> = arr
                    .iter()
                    .filter_map(|p| {
                        p.as_object()
                            .and_then(|pm| pm.get("translated").and_then(Value::as_str))
                            .map(str::trim)
                            .filter(|s| !s.is_empty())
                    })
                    .take(4)
                    .collect();
                if !joined.is_empty() {
                    return Some(truncate_utf8(&joined.join(" "), 320));
                }
            }
            None
        })
        .unwrap_or_else(|| truncate_utf8(content_json, 220));

    StoredTranslationMemoryEntry {
        cache_key,
        kind: logical_kind,
        target_language,
        source_language,
        subject_preview,
        body_preview,
        byte_size,
        created_at_ts,
    }
}

pub fn translation_memory_summary(conn: &Connection) -> StoreResult<StoredTranslationMemorySummary> {
    let sql = format!(
        "SELECT cache_key, kind, content_json,
                COALESCE(LENGTH(CAST(content_json AS BLOB)), 0),
                created_at_ts
         FROM ai_cache
         WHERE {TRANSLATION_CACHE_WHERE_SQL}
         ORDER BY created_at_ts DESC, cache_key ASC"
    );
    let mut stmt = conn.prepare(&sql)?;
    let rows = stmt.query_map([], |r| {
        Ok((
            r.get::<_, String>(0)?,
            r.get::<_, String>(1)?,
            r.get::<_, String>(2)?,
            sql_i64_to_u64(r.get::<_, i64>(3)?),
            r.get::<_, i64>(4)?,
        ))
    })?;

    let mut total_entries: u64 = 0;
    let mut total_bytes: u64 = 0;
    let mut oldest_ts: Option<i64> = None;
    let mut newest_ts: Option<i64> = None;
    let mut kind_map: BTreeMap<String, (u64, u64)> = BTreeMap::new();
    let mut lang_map: BTreeMap<String, (u64, u64)> = BTreeMap::new();

    for row in rows {
        let (cache_key, raw_kind, content_json, byte_size, created_at_ts) = row?;
        let entry = parse_entry(cache_key, &raw_kind, &content_json, byte_size, created_at_ts);
        total_entries = total_entries.saturating_add(1);
        total_bytes = total_bytes.saturating_add(byte_size);
        oldest_ts = Some(oldest_ts.map_or(created_at_ts, |v| v.min(created_at_ts)));
        newest_ts = Some(newest_ts.map_or(created_at_ts, |v| v.max(created_at_ts)));

        let k = kind_map.entry(entry.kind).or_insert((0, 0));
        k.0 = k.0.saturating_add(1);
        k.1 = k.1.saturating_add(byte_size);

        let l = lang_map.entry(entry.target_language).or_insert((0, 0));
        l.0 = l.0.saturating_add(1);
        l.1 = l.1.saturating_add(byte_size);
    }

    let kind_order = ["reader", "stream", "list_row"];
    let mut by_kind = Vec::new();
    for k in kind_order {
        if let Some((count, bytes)) = kind_map.remove(k) {
            by_kind.push(StoredTranslationKindBreakdown {
                kind: k.to_owned(),
                count,
                total_bytes: bytes,
            });
        }
    }
    for (k, (count, bytes)) in kind_map {
        by_kind.push(StoredTranslationKindBreakdown {
            kind: k,
            count,
            total_bytes: bytes,
        });
    }

    let mut by_target_language: Vec<StoredTranslationLangBreakdown> = lang_map
        .into_iter()
        .map(|(target_language, (count, total_bytes))| StoredTranslationLangBreakdown {
            target_language,
            count,
            total_bytes,
        })
        .collect();
    by_target_language.sort_by(|a, b| {
        b.count
            .cmp(&a.count)
            .then_with(|| a.target_language.cmp(&b.target_language))
    });

    let mut pref_stmt = conn.prepare(
        "SELECT sender_addr, auto_translate, display_mode, engine, updated_at_ts
         FROM sender_preferences
         WHERE auto_translate IS NOT NULL
            OR display_mode IS NOT NULL
            OR engine IS NOT NULL
         ORDER BY updated_at_ts DESC, sender_addr ASC",
    )?;
    let pref_rows = pref_stmt.query_map([], |r| {
        let auto_tr: Option<i64> = r.get(1)?;
        Ok(StoredSenderTranslationOverride {
            sender_addr: r.get(0)?,
            auto_translate: auto_tr.map(|v| v != 0),
            display_mode: r.get(2)?,
            engine: r.get(3)?,
            updated_at_ts: r.get(4)?,
        })
    })?;
    let mut sender_overrides = Vec::new();
    for r in pref_rows {
        sender_overrides.push(r?);
    }

    Ok(StoredTranslationMemorySummary {
        total_entries,
        total_bytes,
        oldest_created_at_ts: oldest_ts,
        newest_created_at_ts: newest_ts,
        by_kind,
        by_target_language,
        sender_overrides,
    })
}

pub fn translation_memory_list(
    conn: &Connection,
    query: Option<&str>,
    kind_filter: Option<&str>,
    target_language: Option<&str>,
    limit: usize,
    offset: usize,
) -> StoreResult<StoredTranslationMemoryList> {
    let clamped_limit = limit.clamp(1, 200);
    let kind_norm = normalize_translation_kind_filter(kind_filter);
    let lang_norm = target_language
        .map(str::trim)
        .filter(|s| !s.is_empty() && !s.eq_ignore_ascii_case("all"))
        .map(normalize_language_code);
    let trimmed_query = query.map(str::trim).filter(|s| !s.is_empty());

    let raw_rows: Vec<(String, String, String, u64, i64)> = if let Some(q) = trimmed_query {
        let pattern = format!("%{}%", escape_like(&q.to_lowercase()));
        let sql = format!(
            "SELECT cache_key, kind, content_json,
                    COALESCE(LENGTH(CAST(content_json AS BLOB)), 0),
                    created_at_ts
             FROM ai_cache
             WHERE {TRANSLATION_CACHE_WHERE_SQL}
               AND (unicode_lower(cache_key) LIKE ?1 ESCAPE '\\'
                 OR unicode_lower(content_json) LIKE ?1 ESCAPE '\\')
             ORDER BY created_at_ts DESC, cache_key ASC"
        );
        let mut stmt = conn.prepare(&sql)?;
        let iter = stmt.query_map(params![pattern], |r| {
            Ok((
                r.get::<_, String>(0)?,
                r.get::<_, String>(1)?,
                r.get::<_, String>(2)?,
                sql_i64_to_u64(r.get::<_, i64>(3)?),
                r.get::<_, i64>(4)?,
            ))
        })?;
        let mut out = Vec::new();
        for row in iter {
            out.push(row?);
        }
        out
    } else {
        let sql = format!(
            "SELECT cache_key, kind, content_json,
                    COALESCE(LENGTH(CAST(content_json AS BLOB)), 0),
                    created_at_ts
             FROM ai_cache
             WHERE {TRANSLATION_CACHE_WHERE_SQL}
             ORDER BY created_at_ts DESC, cache_key ASC"
        );
        let mut stmt = conn.prepare(&sql)?;
        let iter = stmt.query_map([], |r| {
            Ok((
                r.get::<_, String>(0)?,
                r.get::<_, String>(1)?,
                r.get::<_, String>(2)?,
                sql_i64_to_u64(r.get::<_, i64>(3)?),
                r.get::<_, i64>(4)?,
            ))
        })?;
        let mut out = Vec::new();
        for row in iter {
            out.push(row?);
        }
        out
    };

    let mut matched = Vec::new();
    for (cache_key, raw_kind, content_json, byte_size, created_at_ts) in raw_rows {
        let entry = parse_entry(cache_key, &raw_kind, &content_json, byte_size, created_at_ts);
        if let Some(expected_kind) = kind_norm
            && entry.kind != expected_kind
        {
            continue;
        }
        if let Some(ref expected_lang) = lang_norm
            && &entry.target_language != expected_lang
        {
            continue;
        }
        matched.push(entry);
    }

    let total_matched = matched.len() as u64;
    let entries = matched
        .into_iter()
        .skip(offset)
        .take(clamped_limit)
        .collect();

    Ok(StoredTranslationMemoryList {
        total_matched,
        entries,
    })
}

pub fn translation_memory_delete(
    conn: &mut Connection,
    cache_keys: &[String],
) -> StoreResult<(u64, u64)> {
    let mut seen = HashSet::new();
    let unique_keys: Vec<&str> = cache_keys
        .iter()
        .map(|k| k.trim())
        .filter(|k| !k.is_empty() && seen.insert(*k))
        .collect();
    if unique_keys.is_empty() {
        return Ok((0, 0));
    }

    let tx = conn.transaction()?;
    let mut deleted_count: u64 = 0;
    let mut reclaimed_bytes: u64 = 0;
    let size_sql = format!(
        "SELECT COALESCE(LENGTH(CAST(content_json AS BLOB)), 0)
         FROM ai_cache
         WHERE cache_key = ?1 AND {TRANSLATION_CACHE_WHERE_SQL}"
    );
    let del_sql = format!(
        "DELETE FROM ai_cache
         WHERE cache_key = ?1 AND {TRANSLATION_CACHE_WHERE_SQL}"
    );

    for key in unique_keys {
        let bytes_opt: Option<i64> = tx
            .query_row(&size_sql, params![key], |r| r.get(0))
            .optional()?;
        if let Some(bytes) = bytes_opt {
            let affected = tx.execute(&del_sql, params![key])?;
            if affected > 0 {
                deleted_count = deleted_count.saturating_add(affected as u64);
                reclaimed_bytes = reclaimed_bytes.saturating_add(sql_i64_to_u64(bytes));
            }
        }
    }
    tx.commit()?;
    Ok((deleted_count, reclaimed_bytes))
}

pub fn translation_memory_purge(
    conn: &mut Connection,
    kind_filter: Option<&str>,
    target_language: Option<&str>,
    older_than_days: Option<u32>,
    now_ts: i64,
) -> StoreResult<(u64, u64)> {
    let kind_norm = normalize_translation_kind_filter(kind_filter);
    let lang_norm = target_language
        .map(str::trim)
        .filter(|s| !s.is_empty() && !s.eq_ignore_ascii_case("all"))
        .map(normalize_language_code);
    let cutoff_ts = older_than_days.map(|days| now_ts.saturating_sub(i64::from(days) * 86_400));

    let candidates: Vec<(String, u64)> = {
        let sql = format!(
            "SELECT cache_key, kind, content_json,
                    COALESCE(LENGTH(CAST(content_json AS BLOB)), 0),
                    created_at_ts
             FROM ai_cache
             WHERE {TRANSLATION_CACHE_WHERE_SQL}"
        );
        let mut stmt = conn.prepare(&sql)?;
        let rows = stmt.query_map([], |r| {
            Ok((
                r.get::<_, String>(0)?,
                r.get::<_, String>(1)?,
                r.get::<_, String>(2)?,
                sql_i64_to_u64(r.get::<_, i64>(3)?),
                r.get::<_, i64>(4)?,
            ))
        })?;
        let mut selected = Vec::new();
        for row in rows {
            let (cache_key, raw_kind, content_json, byte_size, created_at_ts) = row?;
            if let Some(cutoff) = cutoff_ts
                && created_at_ts > cutoff
            {
                continue;
            }
            let entry = parse_entry(cache_key, &raw_kind, &content_json, byte_size, created_at_ts);
            if let Some(expected_kind) = kind_norm
                && entry.kind != expected_kind
            {
                continue;
            }
            if let Some(ref expected_lang) = lang_norm
                && &entry.target_language != expected_lang
            {
                continue;
            }
            selected.push((entry.cache_key, byte_size));
        }
        selected
    };

    if candidates.is_empty() {
        return Ok((0, 0));
    }

    let tx = conn.transaction()?;
    let mut deleted_count: u64 = 0;
    let mut reclaimed_bytes: u64 = 0;
    let del_sql = format!(
        "DELETE FROM ai_cache
         WHERE cache_key = ?1 AND {TRANSLATION_CACHE_WHERE_SQL}"
    );
    for (key, byte_size) in candidates {
        let affected = tx.execute(&del_sql, params![key])?;
        if affected > 0 {
            deleted_count = deleted_count.saturating_add(affected as u64);
            reclaimed_bytes = reclaimed_bytes.saturating_add(byte_size);
        }
    }
    tx.commit()?;
    Ok((deleted_count, reclaimed_bytes))
}
