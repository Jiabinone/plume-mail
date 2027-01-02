use super::{escape_like, hydrate_message_labels, hydrate_muted_threads, map_message_summary};
use crate::StoreResult;
use plume_core::{AccountConfig, AccountId, MessageSummary, parse_search_query};
use rusqlite::Connection;

const MAX_OR_GROUP_TERMS: usize = 8;

fn split_or_group_terms(term: &str) -> Vec<&str> {
    let mut alts = Vec::new();
    let mut seen_lower = Vec::new();
    for raw in term.split('|') {
        let trimmed = raw.trim();
        if trimmed.is_empty() {
            continue;
        }
        let lower = trimmed.to_lowercase();
        if seen_lower.iter().any(|existing| existing == &lower) {
            continue;
        }
        seen_lower.push(lower);
        alts.push(trimmed);
        if alts.len() >= MAX_OR_GROUP_TERMS {
            break;
        }
    }
    alts
}

fn append_like_term_clause(term: &str, bind_vals: &mut Vec<rusqlite::types::Value>) -> String {
    let pat = format!("%{}%", escape_like(&term.to_lowercase()));
    bind_vals.push(rusqlite::types::Value::Text(pat));
    let idx = bind_vals.len();
    format!(
        "(unicode_lower(m.subject) LIKE ?{idx} ESCAPE '\\' OR unicode_lower(COALESCE(m.from_name, '')) LIKE ?{idx} ESCAPE '\\' OR unicode_lower(m.from_addr) LIKE ?{idx} ESCAPE '\\' OR unicode_lower(m.snippet) LIKE ?{idx} ESCAPE '\\' OR EXISTS (SELECT 1 FROM messages_fts f_s WHERE f_s.message_id = m.id AND unicode_lower(f_s.text_body) LIKE ?{idx} ESCAPE '\\'))"
    )
}

fn resolve_account_filter(conn: &mut Connection, filter: &str) -> StoreResult<Vec<String>> {
    let needle = filter.trim();
    if needle.is_empty() {
        return Ok(Vec::new());
    }
    let needle_lower = needle.to_lowercase();
    let mut stmt = conn.prepare("SELECT id, config_json FROM accounts")?;
    let rows = stmt.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?)))?;
    let mut matched = Vec::new();
    for row in rows {
        let (id, cfg_json) = row?;
        if id.eq_ignore_ascii_case(needle) {
            matched.push(id);
            continue;
        }
        if let Ok(cfg) = serde_json::from_str::<AccountConfig>(&cfg_json)
            && (cfg.display_name.to_lowercase() == needle_lower
                || cfg.email.address.eq_ignore_ascii_case(needle))
        {
            matched.push(id);
        }
    }
    Ok(matched)
}

/// Searches messages using Search 2.0 structured operators, FTS5 trigram matching
/// (for terms with `>= 3` characters), and escaped `LIKE` fallback (for `1–2`
/// character terms and `from:`/`to:` filters).
pub fn search_messages(
    conn: &mut Connection,
    query: &str,
    account_id: Option<&AccountId>,
    limit: usize,
) -> StoreResult<Vec<MessageSummary>> {
    let parsed = parse_search_query(query);
    if parsed.is_empty() || limit == 0 {
        return Ok(Vec::new());
    }

    let mut clauses: Vec<String> = Vec::new();
    let mut bind_vals: Vec<rusqlite::types::Value> = Vec::new();

    if let Some(acct_filter) = parsed.account.as_deref() {
        let mut matched_ids = resolve_account_filter(conn, acct_filter)?;
        if let Some(explicit_aid) = account_id {
            matched_ids.retain(|id| id == explicit_aid.as_str());
        }
        if matched_ids.is_empty() {
            return Ok(Vec::new());
        }
        if matched_ids.len() == 1 {
            bind_vals.push(rusqlite::types::Value::Text(matched_ids.remove(0)));
            clauses.push(format!("m.account_id = ?{}", bind_vals.len()));
        } else {
            let mut placeholders = Vec::with_capacity(matched_ids.len());
            for id in matched_ids {
                bind_vals.push(rusqlite::types::Value::Text(id));
                placeholders.push(format!("?{}", bind_vals.len()));
            }
            clauses.push(format!("m.account_id IN ({})", placeholders.join(", ")));
        }
    } else if let Some(explicit_aid) = account_id {
        bind_vals.push(rusqlite::types::Value::Text(explicit_aid.0.clone()));
        clauses.push(format!("m.account_id = ?{}", bind_vals.len()));
    }

    for sender in &parsed.from {
        let pat = format!("%{}%", escape_like(&sender.to_lowercase()));
        bind_vals.push(rusqlite::types::Value::Text(pat));
        let idx = bind_vals.len();
        clauses.push(format!(
            "(unicode_lower(COALESCE(m.from_name, '')) LIKE ?{idx} ESCAPE '\\' OR unicode_lower(m.from_addr) LIKE ?{idx} ESCAPE '\\')"
        ));
    }

    for recipient in &parsed.to {
        let pat = format!("%{}%", escape_like(&recipient.to_lowercase()));
        bind_vals.push(rusqlite::types::Value::Text(pat));
        let idx = bind_vals.len();
        clauses.push(format!(
            "(EXISTS (SELECT 1 FROM json_each(m.to_json) AS je WHERE unicode_lower(COALESCE(json_extract(je.value, '$.name'), '')) LIKE ?{idx} ESCAPE '\\' OR unicode_lower(COALESCE(json_extract(je.value, '$.address'), '')) LIKE ?{idx} ESCAPE '\\') OR EXISTS (SELECT 1 FROM json_each(m.cc_json) AS je WHERE unicode_lower(COALESCE(json_extract(je.value, '$.name'), '')) LIKE ?{idx} ESCAPE '\\' OR unicode_lower(COALESCE(json_extract(je.value, '$.address'), '')) LIKE ?{idx} ESCAPE '\\'))"
        ));
    }

    if let Some(has_att) = parsed.has_attachment {
        clauses.push(format!("m.has_attachments = {}", i32::from(has_att)));
    }
    if let Some(is_read) = parsed.is_read {
        clauses.push(format!("m.is_read = {}", i32::from(is_read)));
    }
    if let Some(is_starred) = parsed.is_starred {
        clauses.push(format!("m.is_starred = {}", i32::from(is_starred)));
    }
    if let Some(is_vip) = parsed.is_vip {
        if is_vip {
            clauses.push(
                "EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(m.from_addr)) AND sp.is_vip = 1)"
                    .to_owned(),
            );
        } else {
            clauses.push(
                "NOT EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(m.from_addr)) AND sp.is_vip = 1)"
                    .to_owned(),
            );
        }
    }
    if let Some(is_pinned) = parsed.is_pinned {
        clauses.push(format!("m.is_pinned = {}", i32::from(is_pinned)));
    }
    if let Some(is_muted) = parsed.is_muted {
        if is_muted {
            clauses.push(
                "EXISTS (SELECT 1 FROM muted_threads mt WHERE mt.thread_id = m.thread_id)"
                    .to_owned(),
            );
        } else {
            clauses.push(
                "NOT EXISTS (SELECT 1 FROM muted_threads mt WHERE mt.thread_id = m.thread_id)"
                    .to_owned(),
            );
        }
    }
    if let Some(category) = parsed.category {
        bind_vals.push(rusqlite::types::Value::Text(category.as_str().to_owned()));
        clauses.push(format!("m.mail_category = ?{}", bind_vals.len()));
    }
    for label_filter in &parsed.labels {
        let trimmed = label_filter.trim();
        if !trimmed.is_empty() {
            bind_vals.push(rusqlite::types::Value::Text(trimmed.to_owned()));
            let idx = bind_vals.len();
            clauses.push(format!(
                "EXISTS (SELECT 1 FROM message_labels ml JOIN labels l ON l.id = ml.label_id WHERE ml.message_id = m.id AND (unicode_lower(l.name) = unicode_lower(?{idx}) OR unicode_lower(l.id) = unicode_lower(?{idx})))"
            ));
        }
    }
    if let Some(after_ts) = parsed.after_ts {
        bind_vals.push(rusqlite::types::Value::Integer(after_ts));
        clauses.push(format!("m.date_ts >= ?{}", bind_vals.len()));
    }
    if let Some(before_ts) = parsed.before_ts {
        bind_vals.push(rusqlite::types::Value::Integer(before_ts));
        clauses.push(format!("m.date_ts <= ?{}", bind_vals.len()));
    }

    let mut fts_terms = Vec::new();
    let mut short_terms = Vec::new();
    let mut or_groups: Vec<Vec<&str>> = Vec::new();
    for term in &parsed.text_terms {
        if term.contains('|') {
            let alts = split_or_group_terms(term);
            if alts.len() >= 2 {
                or_groups.push(alts);
                continue;
            }
            if let Some(single) = alts.into_iter().next() {
                if single.chars().count() >= 3 {
                    fts_terms.push(single);
                } else {
                    short_terms.push(single);
                }
            }
            continue;
        }
        let char_count = term.chars().count();
        if char_count >= 3 {
            fts_terms.push(term.as_str());
        } else if char_count > 0 {
            short_terms.push(term.as_str());
        }
    }

    if fts_terms.is_empty()
        && short_terms.is_empty()
        && or_groups.is_empty()
        && !parsed.has_structured_filters()
    {
        return Ok(Vec::new());
    }

    let from_clause = if !fts_terms.is_empty() {
        let fts_query = fts_terms
            .iter()
            .map(|term| format!("\"{}\"", term.replace('"', "\"\"")))
            .collect::<Vec<_>>()
            .join(" AND ");
        bind_vals.push(rusqlite::types::Value::Text(fts_query));
        clauses.push(format!("messages_fts MATCH ?{}", bind_vals.len()));
        "FROM messages_fts f JOIN messages m ON m.id = f.message_id"
    } else {
        "FROM messages m"
    };

    for short in short_terms {
        clauses.push(append_like_term_clause(short, &mut bind_vals));
    }

    for group in or_groups {
        let sub_clauses: Vec<String> = group
            .into_iter()
            .map(|alt| append_like_term_clause(alt, &mut bind_vals))
            .collect();
        clauses.push(format!("({})", sub_clauses.join(" OR ")));
    }

    let where_clause = if clauses.is_empty() {
        "1=1".to_owned()
    } else {
        clauses.join(" AND ")
    };

    bind_vals.push(rusqlite::types::Value::Integer(limit as i64));
    let limit_idx = bind_vals.len();

    let sql = format!(
        "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
                m.from_name, m.from_addr, m.to_json, m.date_ts, m.snippet, m.is_read, m.is_starred, m.is_draft,
                m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service,
                m.mail_category, m.category_source, m.list_unsubscribe_url, m.list_unsubscribe_mailto, m.list_unsubscribe_post,
                EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(m.from_addr)) AND sp.is_vip = 1) AS is_vip,
                m.is_pinned
         {from_clause}
         WHERE {where_clause}
         ORDER BY m.is_pinned DESC, m.date_ts DESC
         LIMIT ?{limit_idx}"
    );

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
