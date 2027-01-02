use super::escape_like;
use crate::StoreResult;
use plume_core::{AccountId, MailCategory, MessageId, RagEmailCandidate, extract_rag_keywords};
use rusqlite::{Connection, Row, params};

const VISIBLE_RAG_MESSAGE_WHERE: &str = "\
    m.is_draft = 0 \
    AND lower(m.folder_path) NOT LIKE '%trash%' \
    AND lower(m.folder_path) NOT LIKE '%deleted%' \
    AND lower(m.folder_path) != 'bin' \
    AND lower(m.folder_path) NOT LIKE '%/bin' \
    AND lower(m.folder_path) NOT LIKE '%.bin' \
    AND lower(m.folder_path) NOT LIKE '%draft%' \
    AND lower(m.folder_path) NOT LIKE '%junk%' \
    AND lower(m.folder_path) NOT LIKE '%spam%' \
    AND m.folder_path NOT LIKE '%已删除%' \
    AND m.folder_path NOT LIKE '%废纸篓%' \
    AND m.folder_path NOT LIKE '%草稿%' \
    AND m.folder_path NOT LIKE '%垃圾%' \
    AND NOT EXISTS ( \
        SELECT 1 FROM folders f \
        WHERE f.account_id = m.account_id \
          AND f.path = m.folder_path \
          AND f.special_use IN ('trash', 'drafts', 'junk') \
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

/// Scoped filter predicates pushed into SQLite queries for local RAG retrieval.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct RagRetrievalFilter {
    pub account_id: Option<AccountId>,
    pub since_ts: Option<i64>,
    pub sender: Option<String>,
    pub vip_only: bool,
    pub has_attachment: bool,
}

fn append_rag_filter_clauses(
    filter: &RagRetrievalFilter,
    bind_vals: &mut Vec<rusqlite::types::Value>,
) -> String {
    let mut clauses = Vec::new();
    if let Some(aid) = &filter.account_id {
        bind_vals.push(rusqlite::types::Value::Text(aid.0.clone()));
        clauses.push(format!("AND m.account_id = ?{}", bind_vals.len()));
    }
    if let Some(since_ts) = filter.since_ts {
        bind_vals.push(rusqlite::types::Value::Integer(since_ts));
        clauses.push(format!("AND m.date_ts >= ?{}", bind_vals.len()));
    }
    if let Some(sender) = filter
        .sender
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        let pat = format!("%{}%", escape_like(&sender.to_ascii_lowercase()));
        bind_vals.push(rusqlite::types::Value::Text(pat));
        let idx = bind_vals.len();
        clauses.push(format!(
            "AND (lower(m.from_addr) LIKE ?{idx} ESCAPE '\\' \
             OR lower(COALESCE(m.from_name, '')) LIKE ?{idx} ESCAPE '\\')"
        ));
    }
    if filter.vip_only {
        clauses.push(
            "AND EXISTS ( \
                SELECT 1 FROM sender_preferences sp \
                WHERE lower(trim(sp.sender_addr)) = lower(trim(m.from_addr)) \
                  AND sp.is_vip = 1 \
             )"
            .to_owned(),
        );
    }
    if filter.has_attachment {
        clauses.push("AND m.has_attachments = 1".to_owned());
    }
    clauses.join(" ")
}

fn deduped_visible_rag_messages_cte(filter_clause: &str) -> String {
    format!(
        "WITH deduped AS ( \
            SELECT \
                m.id, m.account_id, m.subject, m.from_name, m.from_addr, m.snippet, m.date_ts, \
                m.is_read, m.is_starred, m.needs_reply, m.has_attachments, \
                m.snooze_until_ts, m.follow_up_at_ts, m.mail_category, \
                COALESCE(b.text_body, '') AS text_body, \
                ROW_NUMBER() OVER ( \
                    PARTITION BY m.account_id, COALESCE(NULLIF(trim(m.message_id_header), ''), m.id) \
                    ORDER BY \
                        CASE WHEN m.id = (m.account_id || ':' || m.folder_path || ':' || m.uid) THEN 0 ELSE 1 END, \
                        CASE WHEN lower(m.folder_path) = 'inbox' THEN 0 ELSE 1 END, \
                        m.date_ts DESC, \
                        m.id ASC \
                ) AS rn \
            FROM messages m \
            LEFT JOIN message_bodies b \
              ON b.account_id = m.account_id \
             AND b.message_id_key = COALESCE(NULLIF(trim(m.message_id_header), ''), m.id) \
            WHERE {VISIBLE_RAG_MESSAGE_WHERE} {filter_clause} \
        )"
    )
}

fn bound_rag_excerpt(text_body: &str, snippet: &str) -> String {
    let source = if !text_body.trim().is_empty() {
        text_body
    } else {
        snippet
    };
    let collapsed = source.split_whitespace().collect::<Vec<_>>().join(" ");
    collapsed.chars().take(500).collect()
}

fn map_rag_candidate(r: &Row<'_>) -> rusqlite::Result<RagEmailCandidate> {
    let from_name: Option<String> = r.get(3)?;
    let from_addr: String = r.get(4)?;
    let sender_name = from_name
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or(from_addr.as_str())
        .to_owned();
    let snippet: String = r.get(5)?;
    let text_body: String = r.get(14)?;
    let cat_str: String = r.get(13)?;

    Ok(RagEmailCandidate {
        message_id: MessageId::new(r.get::<_, String>(0)?),
        account_id: AccountId::new(r.get::<_, String>(1)?),
        sender_name,
        sender_addr: from_addr,
        subject: r.get(2)?,
        excerpt: bound_rag_excerpt(&text_body, &snippet),
        snippet,
        date_ts: r.get(6)?,
        is_read: r.get::<_, i32>(7)? != 0,
        is_starred: r.get::<_, i32>(8)? != 0,
        needs_reply: r.get::<_, i32>(9)? != 0,
        has_attachments: r.get::<_, i32>(10)? != 0,
        attachment_names: Vec::new(),
        snooze_until_ts: r.get(11)?,
        follow_up_at_ts: r.get(12)?,
        category: MailCategory::parse_loose(&cat_str).unwrap_or(MailCategory::Primary),
    })
}

fn attach_rag_attachment_names(
    conn: &Connection,
    candidates: &mut [RagEmailCandidate],
) -> StoreResult<()> {
    if candidates.is_empty() {
        return Ok(());
    }
    let mut placeholders = Vec::with_capacity(candidates.len());
    let mut bind_vals: Vec<rusqlite::types::Value> = Vec::with_capacity(candidates.len());
    for c in candidates.iter() {
        bind_vals.push(rusqlite::types::Value::Text(c.message_id.0.clone()));
        placeholders.push(format!("?{}", bind_vals.len()));
    }
    let sql = format!(
        "SELECT message_id, filename \
         FROM message_attachments \
         WHERE is_inline = 0 AND message_id IN ({}) \
         ORDER BY filename ASC, part_id ASC",
        placeholders.join(", ")
    );
    let mut stmt = conn.prepare(&sql)?;
    let rows = stmt.query_map(rusqlite::params_from_iter(bind_vals), |r| {
        Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?))
    })?;
    let mut map: std::collections::HashMap<String, Vec<String>> = std::collections::HashMap::new();
    for row in rows {
        let (mid, fname) = row?;
        map.entry(mid).or_default().push(fname);
    }
    for c in candidates.iter_mut() {
        if let Some(names) = map.remove(c.message_id.as_str()) {
            c.attachment_names = names;
        }
    }
    Ok(())
}

/// Collects deduplicated, Trash/Draft/Junk-free email candidates for Daily Inbox Briefing,
/// ordered by urgency/actionability (`needs_reply`, due follow-ups/snoozes, unread, recency).
pub fn collect_briefing_candidates(
    conn: &mut Connection,
    window_hours: u32,
    now_ts: i64,
    limit: usize,
) -> StoreResult<Vec<RagEmailCandidate>> {
    let clamped_hours = window_hours.clamp(1, 24 * 30) as i64;
    let cutoff_ts = now_ts.saturating_sub(clamped_hours * 3600);
    let effective_limit = limit.clamp(1, 50) as i64;

    let sql = format!(
        "{}
         SELECT id, account_id, subject, from_name, from_addr, snippet, date_ts,
                is_read, is_starred, needs_reply, has_attachments,
                snooze_until_ts, follow_up_at_ts, mail_category, text_body
         FROM deduped
         WHERE rn = 1
           AND (
               needs_reply = 1
               OR follow_up_at_ts IS NOT NULL
               OR snooze_until_ts IS NOT NULL
               OR date_ts >= ?1
           )
         ORDER BY
             needs_reply DESC,
             CASE
                 WHEN (follow_up_at_ts IS NOT NULL AND follow_up_at_ts <= ?2)
                   OR (snooze_until_ts IS NOT NULL AND snooze_until_ts <= ?2)
                 THEN 1 ELSE 0
             END DESC,
             CASE
                 WHEN follow_up_at_ts IS NOT NULL OR snooze_until_ts IS NOT NULL
                 THEN 1 ELSE 0
             END DESC,
             is_read ASC,
             date_ts DESC,
             id ASC
         LIMIT ?3",
        deduped_visible_rag_messages_cte("")
    );

    let mut stmt = conn.prepare(&sql)?;
    let rows = stmt.query_map(
        params![cutoff_ts, now_ts, effective_limit],
        map_rag_candidate,
    )?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    attach_rag_attachment_names(conn, &mut out)?;
    Ok(out)
}

fn has_billing_signal(cand: &RagEmailCandidate) -> bool {
    let subj_lower = cand.subject.to_ascii_lowercase();
    let snip_lower = cand.snippet.to_ascii_lowercase();
    let sender_name_lower = cand.sender_name.to_ascii_lowercase();
    let sender_addr_lower = cand.sender_addr.to_ascii_lowercase();
    let text_has_bill = |raw: &str, lower: &str| {
        raw.contains("发票")
            || raw.contains("账单")
            || raw.contains("收据")
            || raw.contains("报价")
            || raw.contains("付款")
            || raw.contains("报销")
            || lower.contains("invoice")
            || lower.contains("receipt")
            || lower.contains("bill")
            || lower.contains("billing")
            || lower.contains("quote")
            || lower.contains("payment")
            || lower.contains("renewal")
            || lower.contains("statement")
    };
    let sender_has_bill = |raw: &str, lower: &str| {
        raw.contains("账单")
            || raw.contains("财务")
            || lower.contains("billing")
            || lower.contains("invoice")
            || lower.contains("receipt")
            || lower.contains("stripe")
            || lower.contains("finance")
    };
    text_has_bill(&cand.subject, &subj_lower)
        || text_has_bill(&cand.snippet, &snip_lower)
        || sender_has_bill(&cand.sender_name, &sender_name_lower)
        || sender_has_bill(&cand.sender_addr, &sender_addr_lower)
        || cand.attachment_names.iter().any(|n| {
            let nl = n.to_ascii_lowercase();
            nl.contains("invoice")
                || nl.contains("receipt")
                || nl.contains("bill")
                || n.contains("发票")
                || n.contains("账单")
                || n.contains("收据")
        })
}

fn collect_fts_hits_for_keywords(
    conn: &mut Connection,
    keywords: &[String],
    filter: &RagRetrievalFilter,
) -> StoreResult<std::collections::HashMap<String, i32>> {
    let mut hits: std::collections::HashMap<String, i32> = std::collections::HashMap::new();
    let mut bind_vals = vec![rusqlite::types::Value::Text(String::new())];
    let filter_clause = append_rag_filter_clauses(filter, &mut bind_vals);
    let sql = format!(
        "SELECT f.message_id \
         FROM messages_fts f \
         JOIN messages m ON m.id = f.message_id \
         WHERE messages_fts MATCH ?1 \
           AND {VISIBLE_RAG_MESSAGE_WHERE} \
           {filter_clause} \
         LIMIT 80"
    );
    let mut stmt = conn.prepare(&sql)?;
    for kw in keywords {
        if kw.chars().count() < 3 {
            continue;
        }
        bind_vals[0] = rusqlite::types::Value::Text(format!("\"{}\"", kw.replace('"', "\"\"")));
        let rows = stmt.query_map(rusqlite::params_from_iter(bind_vals.iter()), |r| {
            r.get::<_, String>(0)
        })?;
        for r in rows {
            let mid = r?;
            *hits.entry(mid).or_insert(0) += 1;
        }
    }
    Ok(hits)
}

fn append_keyword_or_clauses(
    fts_hits: &std::collections::HashMap<String, i32>,
    keywords: &[String],
    bind_vals: &mut Vec<rusqlite::types::Value>,
    or_clauses: &mut Vec<String>,
) {
    if !fts_hits.is_empty() {
        let mut placeholders = Vec::with_capacity(fts_hits.len());
        for mid in fts_hits.keys() {
            bind_vals.push(rusqlite::types::Value::Text(mid.clone()));
            placeholders.push(format!("?{}", bind_vals.len()));
        }
        or_clauses.push(format!("id IN ({})", placeholders.join(", ")));
    }

    for kw in keywords {
        let pat = format!("%{}%", escape_like(&kw.to_ascii_lowercase()));
        bind_vals.push(rusqlite::types::Value::Text(pat));
        let idx = bind_vals.len();
        or_clauses.push(format!(
            "(lower(subject) LIKE ?{idx} ESCAPE '\\' \
              OR lower(COALESCE(from_name, '')) LIKE ?{idx} ESCAPE '\\' \
              OR lower(from_addr) LIKE ?{idx} ESCAPE '\\' \
              OR lower(snippet) LIKE ?{idx} ESCAPE '\\' \
              OR lower(text_body) LIKE ?{idx} ESCAPE '\\' \
              OR EXISTS ( \
                  SELECT 1 FROM message_attachments a \
                  WHERE a.message_id = deduped.id \
                    AND a.is_inline = 0 \
                    AND lower(a.filename) LIKE ?{idx} ESCAPE '\\' \
              ))"
        ));
    }
}

fn query_rag_candidate_pool(
    conn: &mut Connection,
    account_clause: &str,
    or_clauses: &[String],
    bind_vals: Vec<rusqlite::types::Value>,
) -> StoreResult<Vec<RagEmailCandidate>> {
    if or_clauses.is_empty() {
        return Ok(Vec::new());
    }
    let sql = format!(
        "{}
         SELECT id, account_id, subject, from_name, from_addr, snippet, date_ts,
                is_read, is_starred, needs_reply, has_attachments,
                snooze_until_ts, follow_up_at_ts, mail_category, text_body
         FROM deduped
         WHERE rn = 1 AND ({})
         ORDER BY date_ts DESC, id ASC
         LIMIT 120",
        deduped_visible_rag_messages_cte(account_clause),
        or_clauses.join(" OR ")
    );
    let mut stmt = conn.prepare(&sql)?;
    let rows = stmt.query_map(rusqlite::params_from_iter(bind_vals), map_rag_candidate)?;
    let mut pool = Vec::new();
    for r in rows {
        pool.push(r?);
    }
    attach_rag_attachment_names(conn, &mut pool)?;
    Ok(pool)
}

struct LoweredRagFields {
    subject: String,
    sender_name: String,
    sender_addr: String,
    snippet: String,
    excerpt: String,
    attachments: Vec<String>,
}

impl LoweredRagFields {
    fn from_candidate(cand: &RagEmailCandidate) -> Self {
        Self {
            subject: cand.subject.to_ascii_lowercase(),
            sender_name: cand.sender_name.to_ascii_lowercase(),
            sender_addr: cand.sender_addr.to_ascii_lowercase(),
            snippet: cand.snippet.to_ascii_lowercase(),
            excerpt: cand.excerpt.to_ascii_lowercase(),
            attachments: cand
                .attachment_names
                .iter()
                .map(|n| n.to_ascii_lowercase())
                .collect(),
        }
    }
}

fn score_keywords_for_candidate(
    cand: &RagEmailCandidate,
    fields: &LoweredRagFields,
    fts_hits: &std::collections::HashMap<String, i32>,
    keywords: &[String],
) -> i32 {
    let mut score = fts_hits.get(cand.message_id.as_str()).copied().unwrap_or(0) * 12;
    for kw in keywords {
        let kw_lower = kw.to_ascii_lowercase();
        if fields.subject.contains(&kw_lower) {
            score += 16;
        }
        if fields.sender_name.contains(&kw_lower) || fields.sender_addr.contains(&kw_lower) {
            score += 15;
        }
        if fields.attachments.iter().any(|n| n.contains(&kw_lower)) {
            score += 18;
        }
        if fields.snippet.contains(&kw_lower) || fields.excerpt.contains(&kw_lower) {
            score += 8;
        }
    }
    score
}

/// Retrieves and ranks local email candidates for Ask My Inbox using FTS5 trigram matching,
/// escaped short-term `LIKE` across message fields and attachment filenames, and intent boosts.
///
/// Thin compatibility wrapper delegating to [`retrieve_inbox_rag_context_filtered`].
pub fn retrieve_inbox_rag_context(
    conn: &mut Connection,
    question: &str,
    account_id: Option<&AccountId>,
    limit: usize,
) -> StoreResult<Vec<RagEmailCandidate>> {
    let filter = RagRetrievalFilter {
        account_id: account_id.cloned(),
        ..Default::default()
    };
    retrieve_inbox_rag_context_filtered(conn, question, &filter, limit)
}

/// Retrieves and ranks local email candidates for Ask My Inbox constrained by [`RagRetrievalFilter`].
///
/// When specific entity/topic keywords are present, intent boosts are applied ONLY to candidates
/// that matched at least one entity keyword (`entity_kw_score > 0`), preventing unrelated
/// attachment/billing/reply emails from polluting entity queries. Falls back to pure intent
/// matching only when zero entity-matched candidates exist.
pub fn retrieve_inbox_rag_context_filtered(
    conn: &mut Connection,
    question: &str,
    filter: &RagRetrievalFilter,
    limit: usize,
) -> StoreResult<Vec<RagEmailCandidate>> {
    let effective_limit = limit.clamp(1, 20);
    let keywords = extract_rag_keywords(question);
    let (generic_keywords, entity_keywords): (Vec<String>, Vec<String>) = keywords
        .into_iter()
        .partition(|kw| plume_core::is_generic_rag_intent_token(kw));
    let q_lower = question.to_ascii_lowercase();

    let reply_intent = question.contains("回复")
        || question.contains("紧急")
        || q_lower.contains("reply")
        || q_lower.contains("respond")
        || q_lower.contains("urgent");
    let attachment_intent = question.contains("附件")
        || question.contains("报价单")
        || question.contains("合同")
        || q_lower.contains("attachment")
        || q_lower.contains("file")
        || q_lower.contains("pdf");
    let billing_intent = question.contains("发票")
        || question.contains("账单")
        || question.contains("收据")
        || question.contains("报价")
        || question.contains("付款")
        || question.contains("报销")
        || q_lower.contains("invoice")
        || q_lower.contains("receipt")
        || q_lower.contains("bill")
        || q_lower.contains("quote")
        || q_lower.contains("payment")
        || q_lower.contains("renewal")
        || q_lower.contains("statement");
    let followup_intent = question.contains("跟进")
        || question.contains("稍后")
        || question.contains("提醒")
        || q_lower.contains("follow")
        || q_lower.contains("snooze")
        || q_lower.contains("remind");

    let intent_boost = |cand: &RagEmailCandidate| -> i32 {
        let mut boost = 0;
        if reply_intent && cand.needs_reply {
            boost += 14;
        }
        if attachment_intent && cand.has_attachments {
            boost += 10;
        }
        if followup_intent && (cand.follow_up_at_ts.is_some() || cand.snooze_until_ts.is_some()) {
            boost += 12;
        }
        if billing_intent && has_billing_signal(cand) {
            boost += 12;
        }
        boost
    };

    // Step 1: Collect FTS5 trigram hits pre-filtered to visible, scoped messages.
    let entity_fts_hits = collect_fts_hits_for_keywords(conn, &entity_keywords, filter)?;
    let generic_fts_hits = collect_fts_hits_for_keywords(conn, &generic_keywords, filter)?;

    let mut scored: Vec<(i32, RagEmailCandidate)> = Vec::new();

    // Step 2A: If specific entity/topic keywords exist, query and score entity matches first.
    if !entity_keywords.is_empty() {
        let mut bind_vals: Vec<rusqlite::types::Value> = Vec::new();
        let filter_clause = append_rag_filter_clauses(filter, &mut bind_vals);
        let mut entity_or_clauses: Vec<String> = Vec::new();
        append_keyword_or_clauses(
            &entity_fts_hits,
            &entity_keywords,
            &mut bind_vals,
            &mut entity_or_clauses,
        );
        let pool = query_rag_candidate_pool(conn, &filter_clause, &entity_or_clauses, bind_vals)?;
        for cand in pool {
            let fields = LoweredRagFields::from_candidate(&cand);
            let entity_kw_score =
                score_keywords_for_candidate(&cand, &fields, &entity_fts_hits, &entity_keywords);
            if entity_kw_score > 0 {
                let generic_kw_score = score_keywords_for_candidate(
                    &cand,
                    &fields,
                    &generic_fts_hits,
                    &generic_keywords,
                );
                let total_score = entity_kw_score + generic_kw_score + intent_boost(&cand);
                scored.push((total_score, cand));
            }
        }
    }

    // Step 2B: When no entity keywords exist (or zero entity-matched candidates were found),
    // query using generic intent keywords and structured SQL intent predicates.
    if scored.is_empty() {
        let mut bind_vals: Vec<rusqlite::types::Value> = Vec::new();
        let filter_clause = append_rag_filter_clauses(filter, &mut bind_vals);
        let mut match_or_clauses: Vec<String> = Vec::new();
        append_keyword_or_clauses(
            &generic_fts_hits,
            &generic_keywords,
            &mut bind_vals,
            &mut match_or_clauses,
        );

        if reply_intent {
            match_or_clauses.push("needs_reply = 1".to_owned());
        }
        if attachment_intent {
            match_or_clauses.push("has_attachments = 1".to_owned());
        }
        if followup_intent {
            match_or_clauses
                .push("(follow_up_at_ts IS NOT NULL OR snooze_until_ts IS NOT NULL)".to_owned());
        }
        if billing_intent {
            match_or_clauses.push(
                "(lower(subject) LIKE '%invoice%' OR lower(subject) LIKE '%receipt%' \
                  OR lower(subject) LIKE '%bill%' OR lower(subject) LIKE '%billing%' \
                  OR lower(subject) LIKE '%quote%' OR lower(subject) LIKE '%payment%' \
                  OR lower(subject) LIKE '%renewal%' OR lower(subject) LIKE '%statement%' \
                  OR subject LIKE '%发票%' OR subject LIKE '%账单%' OR subject LIKE '%收据%' \
                  OR subject LIKE '%报价%' OR subject LIKE '%付款%' OR subject LIKE '%报销%' \
                  OR lower(snippet) LIKE '%invoice%' OR lower(snippet) LIKE '%receipt%' \
                  OR lower(snippet) LIKE '%bill%' OR lower(snippet) LIKE '%billing%' \
                  OR lower(snippet) LIKE '%quote%' OR lower(snippet) LIKE '%payment%' \
                  OR lower(snippet) LIKE '%renewal%' OR lower(snippet) LIKE '%statement%' \
                  OR snippet LIKE '%发票%' OR snippet LIKE '%账单%' OR snippet LIKE '%收据%' \
                  OR snippet LIKE '%报价%' OR snippet LIKE '%付款%' OR snippet LIKE '%报销%' \
                  OR lower(COALESCE(from_name, '')) LIKE '%billing%' \
                  OR lower(COALESCE(from_name, '')) LIKE '%invoice%' \
                  OR lower(COALESCE(from_name, '')) LIKE '%receipt%' \
                  OR lower(COALESCE(from_name, '')) LIKE '%stripe%' \
                  OR lower(COALESCE(from_name, '')) LIKE '%finance%' \
                  OR COALESCE(from_name, '') LIKE '%账单%' \
                  OR COALESCE(from_name, '') LIKE '%财务%' \
                  OR lower(from_addr) LIKE '%billing%' OR lower(from_addr) LIKE '%invoice%' \
                  OR lower(from_addr) LIKE '%receipt%' OR lower(from_addr) LIKE '%stripe%' \
                  OR lower(from_addr) LIKE '%finance%' \
                  OR EXISTS ( \
                      SELECT 1 FROM message_attachments a \
                      WHERE a.message_id = deduped.id \
                        AND a.is_inline = 0 \
                        AND (lower(a.filename) LIKE '%invoice%' \
                             OR lower(a.filename) LIKE '%receipt%' \
                             OR lower(a.filename) LIKE '%bill%' \
                             OR a.filename LIKE '%发票%' \
                             OR a.filename LIKE '%账单%' \
                             OR a.filename LIKE '%收据%') \
                  ))"
                .to_owned(),
            );
        }

        let pool = query_rag_candidate_pool(conn, &filter_clause, &match_or_clauses, bind_vals)?;
        for cand in pool {
            let fields = LoweredRagFields::from_candidate(&cand);
            let score =
                score_keywords_for_candidate(&cand, &fields, &generic_fts_hits, &generic_keywords)
                    + intent_boost(&cand);

            if score > 0 {
                scored.push((score, cand));
            }
        }
    }

    if !scored.is_empty() {
        scored.sort_by(|(sa, a), (sb, b)| {
            sb.cmp(sa)
                .then_with(|| b.date_ts.cmp(&a.date_ts))
                .then_with(|| a.message_id.0.cmp(&b.message_id.0))
        });
        return Ok(scored
            .into_iter()
            .take(effective_limit)
            .map(|(_, c)| c)
            .collect());
    }

    // Fallback: return top min(limit, 8) recent visible scoped messages.
    let fallback_limit = effective_limit.min(8) as i64;
    let mut fb_vals: Vec<rusqlite::types::Value> = Vec::new();
    let fb_filter_clause = append_rag_filter_clauses(filter, &mut fb_vals);
    fb_vals.push(rusqlite::types::Value::Integer(fallback_limit));
    let limit_idx = fb_vals.len();

    let fb_sql = format!(
        "{}
         SELECT id, account_id, subject, from_name, from_addr, snippet, date_ts,
                is_read, is_starred, needs_reply, has_attachments,
                snooze_until_ts, follow_up_at_ts, mail_category, text_body
         FROM deduped
         WHERE rn = 1
         ORDER BY date_ts DESC, id ASC
         LIMIT ?{limit_idx}",
        deduped_visible_rag_messages_cte(&fb_filter_clause)
    );
    let mut stmt = conn.prepare(&fb_sql)?;
    let rows = stmt.query_map(rusqlite::params_from_iter(fb_vals), map_rag_candidate)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    attach_rag_attachment_names(conn, &mut out)?;
    Ok(out)
}

/// Fetches deduplicated, Trash/Draft/Junk-free RAG candidates for explicit `message_ids`
/// under `filter`, preserving the caller's requested ID priority order (capped at 8 IDs).
pub fn fetch_rag_candidates_by_ids(
    conn: &mut Connection,
    message_ids: &[MessageId],
    filter: &RagRetrievalFilter,
) -> StoreResult<Vec<RagEmailCandidate>> {
    let mut ordered_ids: Vec<String> = Vec::new();
    let mut seen = std::collections::HashSet::new();
    for mid in message_ids {
        let trimmed = mid.0.trim();
        if trimmed.is_empty() {
            continue;
        }
        if seen.insert(trimmed.to_owned()) {
            ordered_ids.push(trimmed.to_owned());
            if ordered_ids.len() >= 8 {
                break;
            }
        }
    }
    if ordered_ids.is_empty() {
        return Ok(Vec::new());
    }

    let mut bind_vals: Vec<rusqlite::types::Value> = Vec::new();
    let filter_clause = append_rag_filter_clauses(filter, &mut bind_vals);
    let mut placeholders = Vec::with_capacity(ordered_ids.len());
    for id in &ordered_ids {
        bind_vals.push(rusqlite::types::Value::Text(id.clone()));
        placeholders.push(format!("?{}", bind_vals.len()));
    }

    let sql = format!(
        "{}
         SELECT id, account_id, subject, from_name, from_addr, snippet, date_ts,
                is_read, is_starred, needs_reply, has_attachments,
                snooze_until_ts, follow_up_at_ts, mail_category, text_body
         FROM deduped
         WHERE rn = 1 AND id IN ({})",
        deduped_visible_rag_messages_cte(&filter_clause),
        placeholders.join(", ")
    );

    let mut stmt = conn.prepare(&sql)?;
    let rows = stmt.query_map(rusqlite::params_from_iter(bind_vals), map_rag_candidate)?;
    let mut fetched = Vec::new();
    for r in rows {
        fetched.push(r?);
    }
    attach_rag_attachment_names(conn, &mut fetched)?;

    let mut by_id: std::collections::HashMap<String, RagEmailCandidate> = fetched
        .into_iter()
        .map(|c| (c.message_id.0.clone(), c))
        .collect();
    let mut out = Vec::with_capacity(by_id.len());
    for id in ordered_ids {
        if let Some(cand) = by_id.remove(&id) {
            out.push(cand);
        }
    }
    Ok(out)
}
