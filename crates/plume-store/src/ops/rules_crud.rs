use super::map_message_summary;
use crate::{StoreError, StoreResult};
use plume_core::{
    AccountId, MailRule, MessageSummary, RuleAction, RuleCondition, RuleEvalInput, RuleMatchMode,
    RulePreviewResult, evaluate_rule, validate_rule,
};
use rusqlite::{Connection, OptionalExtension, Row, params};

fn rule_match_mode_str(mode: RuleMatchMode) -> &'static str {
    match mode {
        RuleMatchMode::All => "all",
        RuleMatchMode::Any => "any",
    }
}

fn parse_rule_match_mode(raw: &str) -> RuleMatchMode {
    match raw.trim().to_ascii_lowercase().as_str() {
        "any" => RuleMatchMode::Any,
        _ => RuleMatchMode::All,
    }
}

pub(super) fn map_mail_rule(r: &Row<'_>) -> rusqlite::Result<MailRule> {
    let account_id: Option<String> = r.get(3)?;
    let match_mode_str: String = r.get(4)?;
    let conditions_json: String = r.get(5)?;
    let actions_json: String = r.get(6)?;
    let conditions: Vec<RuleCondition> = serde_json::from_str(&conditions_json).unwrap_or_default();
    let actions: Vec<RuleAction> = serde_json::from_str(&actions_json).unwrap_or_default();
    Ok(MailRule {
        id: r.get(0)?,
        name: r.get(1)?,
        enabled: r.get::<_, i32>(2)? != 0,
        account_id: account_id
            .filter(|s| !s.trim().is_empty())
            .map(AccountId::new),
        match_mode: parse_rule_match_mode(&match_mode_str),
        conditions,
        actions,
        stop_processing: r.get::<_, i32>(7)? != 0,
        priority: r.get(8)?,
        hit_count: r.get::<_, i64>(9)?.max(0) as u64,
        last_hit_ts: r.get(10)?,
        created_at_ts: r.get(11)?,
        updated_at_ts: r.get(12)?,
    })
}

pub fn list_mail_rules(conn: &mut Connection) -> StoreResult<Vec<MailRule>> {
    let mut stmt = conn.prepare(
        "SELECT id, name, enabled, account_id, match_mode, conditions_json, actions_json,
                stop_processing, priority, hit_count, last_hit_ts, created_at_ts, updated_at_ts
         FROM mail_rules
         ORDER BY priority ASC, created_at_ts ASC, id ASC",
    )?;
    let rows = stmt.query_map([], map_mail_rule)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn get_mail_rule(conn: &mut Connection, rule_id: &str) -> StoreResult<MailRule> {
    conn.query_row(
        "SELECT id, name, enabled, account_id, match_mode, conditions_json, actions_json,
                stop_processing, priority, hit_count, last_hit_ts, created_at_ts, updated_at_ts
         FROM mail_rules
         WHERE id = ?1",
        params![rule_id],
        map_mail_rule,
    )
    .optional()?
    .ok_or_else(|| StoreError::NotFound(format!("mail rule '{rule_id}'")))
}

pub fn upsert_mail_rule(
    conn: &mut Connection,
    rule: &MailRule,
    now_ts: i64,
) -> StoreResult<MailRule> {
    let mut normalized = rule.clone();
    plume_core::normalize_rule(&mut normalized);
    validate_rule(&normalized).map_err(StoreError::InvalidState)?;

    let id = {
        let trimmed = normalized.id.trim();
        if trimmed.is_empty() {
            uuid::Uuid::new_v4().to_string()
        } else {
            trimmed.to_owned()
        }
    };

    let existing: Option<(u64, Option<i64>, i64)> = conn
        .query_row(
            "SELECT hit_count, last_hit_ts, created_at_ts FROM mail_rules WHERE id = ?1",
            params![&id],
            |r| Ok((r.get::<_, i64>(0)?.max(0) as u64, r.get(1)?, r.get(2)?)),
        )
        .optional()?;

    let (hit_count, last_hit_ts, created_at_ts) = match existing {
        Some((prev_hits, prev_last_hit, prev_created)) => (prev_hits, prev_last_hit, prev_created),
        None => (
            normalized.hit_count,
            normalized.last_hit_ts,
            if normalized.created_at_ts > 0 {
                normalized.created_at_ts
            } else {
                now_ts
            },
        ),
    };

    let name = normalized.name.trim().to_owned();
    let account_id = normalized
        .account_id
        .as_ref()
        .map(|a| a.as_str().trim())
        .filter(|s| !s.is_empty())
        .map(AccountId::new);
    let conditions_json = serde_json::to_string(&normalized.conditions)?;
    let actions_json = serde_json::to_string(&normalized.actions)?;

    conn.execute(
        "INSERT INTO mail_rules (
            id, name, enabled, account_id, match_mode, conditions_json, actions_json,
            stop_processing, priority, hit_count, last_hit_ts, created_at_ts, updated_at_ts
         ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13)
         ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            enabled = excluded.enabled,
            account_id = excluded.account_id,
            match_mode = excluded.match_mode,
            conditions_json = excluded.conditions_json,
            actions_json = excluded.actions_json,
            stop_processing = excluded.stop_processing,
            priority = excluded.priority,
            hit_count = excluded.hit_count,
            last_hit_ts = excluded.last_hit_ts,
            created_at_ts = excluded.created_at_ts,
            updated_at_ts = excluded.updated_at_ts",
        params![
            &id,
            &name,
            i32::from(normalized.enabled),
            account_id.as_ref().map(AccountId::as_str),
            rule_match_mode_str(normalized.match_mode),
            &conditions_json,
            &actions_json,
            i32::from(normalized.stop_processing),
            normalized.priority,
            hit_count as i64,
            last_hit_ts,
            created_at_ts,
            now_ts,
        ],
    )?;

    get_mail_rule(conn, &id)
}

pub fn delete_mail_rule(conn: &mut Connection, rule_id: &str) -> StoreResult<bool> {
    let changed = conn.execute("DELETE FROM mail_rules WHERE id = ?1", params![rule_id])?;
    Ok(changed > 0)
}

pub(super) struct RuleCandidateRow {
    pub(super) summary: MessageSummary,
    pub(super) text_body: String,
}

pub(super) fn load_inbox_rule_candidates(
    conn: &Connection,
    account_id: Option<&AccountId>,
) -> StoreResult<Vec<RuleCandidateRow>> {
    let base_select = "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
                m.from_name, m.from_addr, m.to_json, m.date_ts, m.snippet, m.is_read, m.is_starred, m.is_draft,
                m.has_attachments, m.needs_reply, m.snooze_until_ts, m.follow_up_at_ts, m.otp_code, m.otp_service,
                m.mail_category, m.category_source, m.list_unsubscribe_url, m.list_unsubscribe_mailto, m.list_unsubscribe_post,
                EXISTS (SELECT 1 FROM sender_preferences sp WHERE sp.sender_addr = lower(trim(m.from_addr)) AND sp.is_vip = 1) AS is_vip,
                m.is_pinned,
                COALESCE(b.text_body, '')
         FROM messages m
         LEFT JOIN message_bodies b
           ON b.account_id = m.account_id
          AND b.message_id_key = COALESCE(NULLIF(trim(m.message_id_header), ''), m.id)
         WHERE m.is_draft = 0
           AND m.snooze_until_ts IS NULL
           AND (
               lower(m.folder_path) = 'inbox'
               OR EXISTS (
                   SELECT 1 FROM folders f
                   WHERE f.account_id = m.account_id
                     AND f.path = m.folder_path
                     AND f.special_use = 'inbox'
               )
           )
           AND NOT EXISTS (
               SELECT 1 FROM folders f
               WHERE f.account_id = m.account_id
                 AND f.path = m.folder_path
                 AND f.special_use IN ('trash', 'drafts', 'sent', 'archive', 'all', 'junk')
           )";

    let map_row = |r: &Row<'_>| -> rusqlite::Result<RuleCandidateRow> {
        let summary = map_message_summary(r)?;
        let text_body: String = r.get(28)?;
        Ok(RuleCandidateRow { summary, text_body })
    };

    let mut out = Vec::new();
    if let Some(aid) = account_id {
        let sql = format!("{base_select} AND m.account_id = ?1 ORDER BY m.date_ts DESC, m.id DESC");
        let mut stmt = conn.prepare(&sql)?;
        let rows = stmt.query_map(params![aid.as_str()], map_row)?;
        for r in rows {
            out.push(r?);
        }
    } else {
        let sql = format!("{base_select} ORDER BY m.date_ts DESC, m.id DESC");
        let mut stmt = conn.prepare(&sql)?;
        let rows = stmt.query_map([], map_row)?;
        for r in rows {
            out.push(r?);
        }
    }
    Ok(out)
}

pub(super) fn eval_rule_against_candidate(rule: &MailRule, candidate: &RuleCandidateRow) -> bool {
    let to_addrs: Vec<String> = candidate
        .summary
        .to
        .iter()
        .map(|addr| addr.address.clone())
        .collect();
    let has_unsubscribe = candidate.summary.unsubscribe_url.is_some()
        || candidate.summary.unsubscribe_mailto.is_some();
    let input = RuleEvalInput {
        account_id: candidate.summary.account_id.as_str(),
        from_addr: &candidate.summary.from.address,
        from_name: candidate.summary.from.name.as_deref(),
        to_addrs: &to_addrs,
        subject: &candidate.summary.subject,
        snippet: &candidate.summary.snippet,
        text_body: &candidate.text_body,
        has_attachments: candidate.summary.has_attachments,
        category: candidate.summary.category,
        has_unsubscribe,
    };
    evaluate_rule(rule, &input)
}

pub fn preview_mail_rule(
    conn: &mut Connection,
    rule: &MailRule,
    limit: usize,
) -> StoreResult<RulePreviewResult> {
    let mut normalized = rule.clone();
    plume_core::normalize_rule(&mut normalized);
    validate_rule(&normalized).map_err(StoreError::InvalidState)?;
    let capped_limit = limit.clamp(1, 50);
    let candidates = load_inbox_rule_candidates(conn, normalized.account_id.as_ref())?;

    let mut matched_count = 0usize;
    let mut samples = Vec::new();
    for candidate in candidates {
        if eval_rule_against_candidate(&normalized, &candidate) {
            matched_count += 1;
            if samples.len() < capped_limit {
                samples.push(candidate.summary);
            }
        }
    }

    Ok(RulePreviewResult {
        matched_count,
        samples,
    })
}
