use super::get_mail_rule;
use super::map_message_summary;
use super::rule_audit::{format_rule_actions_summary, record_rule_execution_in_tx};
use super::rules_crud::{
    RuleCandidateRow, eval_rule_against_candidate, load_inbox_rule_candidates, map_mail_rule,
};
use crate::{StoreError, StoreResult};
use plume_core::{
    AccountId, FolderPath, MailCategory, MailRule, MessageId, MessageSummary, RuleAction,
    RuleActionKind, RuleAffectedMessage, RuleApplyMessageResult, RuleEvalInput, RuleRunResult,
    RuleTriggerSource, evaluate_rule, validate_rule,
};
use rusqlite::{Connection, OptionalExtension, params};

fn parse_rule_bool(raw: &str) -> Option<bool> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "true" => Some(true),
        "false" => Some(false),
        _ => None,
    }
}

fn resolve_archive_folder_for_account(
    tx: &rusqlite::Transaction<'_>,
    account_id: &str,
    cache: &mut std::collections::HashMap<String, String>,
) -> StoreResult<String> {
    if let Some(cached) = cache.get(account_id) {
        return Ok(cached.clone());
    }
    let resolved: Option<String> = tx
        .query_row(
            "SELECT path FROM folders
             WHERE account_id = ?1 AND special_use IN ('archive', 'all')
             ORDER BY CASE WHEN special_use = 'archive' THEN 0 ELSE 1 END
             LIMIT 1",
            params![account_id],
            |r| r.get(0),
        )
        .optional()?;
    let resolved = match resolved {
        Some(p) => Some(p),
        None => tx
            .query_row(
                "SELECT path FROM folders
                 WHERE account_id = ?1
                   AND (lower(path) LIKE '%archive%'
                        OR lower(path) LIKE '%all mail%'
                        OR path LIKE '%归档%')
                 ORDER BY CASE WHEN lower(path) LIKE '%archive%' THEN 0 ELSE 1 END
                 LIMIT 1",
                params![account_id],
                |r| r.get(0),
            )
            .optional()?,
    };
    let path = resolved.unwrap_or_else(|| "Archive".to_owned());
    cache.insert(account_id.to_owned(), path.clone());
    Ok(path)
}

fn resolve_move_target_for_account(
    tx: &rusqlite::Transaction<'_>,
    account_id: &str,
    requested: &str,
    archive_cache: &mut std::collections::HashMap<String, String>,
) -> StoreResult<String> {
    let trimmed = requested.trim();
    if let Some(exact) = tx
        .query_row(
            "SELECT path FROM folders WHERE account_id = ?1 AND path = ?2 LIMIT 1",
            params![account_id, trimmed],
            |r| r.get::<_, String>(0),
        )
        .optional()?
    {
        return Ok(exact);
    }
    if let Some(ci_match) = tx
        .query_row(
            "SELECT path FROM folders WHERE account_id = ?1 AND lower(path) = lower(?2) LIMIT 1",
            params![account_id, trimmed],
            |r| r.get::<_, String>(0),
        )
        .optional()?
    {
        return Ok(ci_match);
    }

    let lower = trimmed.to_ascii_lowercase();
    if lower == "archive" {
        return resolve_archive_folder_for_account(tx, account_id, archive_cache);
    }
    if lower == "trash" {
        let resolved: Option<String> = tx
            .query_row(
                "SELECT path FROM folders
                 WHERE account_id = ?1 AND special_use = 'trash'
                 LIMIT 1",
                params![account_id],
                |r| r.get(0),
            )
            .optional()?;
        let resolved = match resolved {
            Some(p) => Some(p),
            None => tx
                .query_row(
                    "SELECT path FROM folders
                     WHERE account_id = ?1
                       AND (lower(path) LIKE '%trash%'
                            OR lower(path) LIKE '%deleted%'
                            OR lower(path) LIKE '%bin%'
                            OR path LIKE '%已删除%')
                     LIMIT 1",
                    params![account_id],
                    |r| r.get(0),
                )
                .optional()?,
        };
        return Ok(resolved.unwrap_or_else(|| "Trash".to_owned()));
    }
    if lower == "inbox" {
        let resolved: Option<String> = tx
            .query_row(
                "SELECT path FROM folders
                 WHERE account_id = ?1 AND (special_use = 'inbox' OR lower(path) = 'inbox')
                 ORDER BY CASE WHEN special_use = 'inbox' THEN 0 ELSE 1 END
                 LIMIT 1",
                params![account_id],
                |r| r.get(0),
            )
            .optional()?;
        return Ok(resolved.unwrap_or_else(|| "INBOX".to_owned()));
    }

    Ok(trimmed.to_owned())
}

#[derive(Default)]
struct CollectedRuleActions {
    marked_read: bool,
    starred: bool,
    target_folder: Option<String>,
    category_changed: Option<MailCategory>,
    needs_reply_changed: Option<bool>,
}

fn fold_rule_actions(
    tx: &rusqlite::Transaction<'_>,
    account_id: &str,
    actions: &[RuleAction],
    current_category: &mut MailCategory,
    current_category_source: &mut String,
    archive_cache: &mut std::collections::HashMap<String, String>,
    acc: &mut CollectedRuleActions,
) -> StoreResult<()> {
    for action in actions {
        match action.kind {
            RuleActionKind::MarkRead => {
                acc.marked_read = true;
            }
            RuleActionKind::Star => {
                acc.starred = true;
            }
            RuleActionKind::Archive => {
                let archive_path =
                    resolve_archive_folder_for_account(tx, account_id, archive_cache)?;
                acc.target_folder = Some(archive_path);
            }
            RuleActionKind::MoveToFolder => {
                if let Some(folder) = action
                    .value
                    .as_deref()
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                {
                    let resolved =
                        resolve_move_target_for_account(tx, account_id, folder, archive_cache)?;
                    acc.target_folder = Some(resolved);
                }
            }
            RuleActionKind::SetCategory => {
                if let Some(cat) = action.value.as_deref().and_then(MailCategory::parse_loose)
                    && !current_category_source.eq_ignore_ascii_case("manual")
                {
                    *current_category = cat;
                    *current_category_source = "user_rule".to_owned();
                    acc.category_changed = Some(cat);
                }
            }
            RuleActionKind::MarkNeedsReply => {
                if let Some(flag) = action.value.as_deref().and_then(parse_rule_bool) {
                    acc.needs_reply_changed = Some(flag);
                }
            }
        }
    }
    Ok(())
}

fn apply_collected_actions_in_tx(
    tx: &rusqlite::Transaction<'_>,
    summary: &MessageSummary,
    acc: &CollectedRuleActions,
) -> StoreResult<Option<FolderPath>> {
    let msg_id = summary.id.as_str();
    let account_id = summary.account_id.as_str();
    let sibling_mid = summary
        .message_id_header
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty());

    if acc.marked_read {
        tx.execute(
            "UPDATE messages SET is_read = 1 WHERE id = ?1",
            params![msg_id],
        )?;
        if let Some(hdr) = sibling_mid {
            tx.execute(
                "UPDATE messages SET is_read = 1 WHERE account_id = ?1 AND message_id_header = ?2",
                params![account_id, hdr],
            )?;
        }
    }

    if acc.starred {
        tx.execute(
            "UPDATE messages SET is_starred = 1 WHERE id = ?1",
            params![msg_id],
        )?;
        if let Some(hdr) = sibling_mid {
            tx.execute(
                "UPDATE messages SET is_starred = 1 WHERE account_id = ?1 AND message_id_header = ?2",
                params![account_id, hdr],
            )?;
        }
    }

    if let Some(cat) = acc.category_changed {
        tx.execute(
            "UPDATE messages
             SET mail_category = ?2, category_source = 'user_rule'
             WHERE id = ?1 AND (category_source IS NULL OR category_source != 'manual')",
            params![msg_id, cat.as_str()],
        )?;
        if let Some(hdr) = sibling_mid {
            tx.execute(
                "UPDATE messages
                 SET mail_category = ?3, category_source = 'user_rule'
                 WHERE account_id = ?1 AND message_id_header = ?2
                   AND (category_source IS NULL OR category_source != 'manual')",
                params![account_id, hdr, cat.as_str()],
            )?;
        }
    }

    if let Some(nr) = acc.needs_reply_changed {
        tx.execute(
            "UPDATE messages SET needs_reply = ?2 WHERE id = ?1",
            params![msg_id, i32::from(nr)],
        )?;
        if let Some(hdr) = sibling_mid {
            tx.execute(
                "UPDATE messages SET needs_reply = ?3 WHERE account_id = ?1 AND message_id_header = ?2",
                params![account_id, hdr, i32::from(nr)],
            )?;
        }
    }

    let mut moved_to_folder = None;
    if let Some(dest) = acc.target_folder.as_deref()
        && !dest.eq_ignore_ascii_case(summary.folder_path.as_str())
    {
        let keep_needs_reply = acc.needs_reply_changed.is_some();
        let is_true_duplicate = match sibling_mid {
            Some(hdr) => {
                tx.query_row(
                    "SELECT EXISTS(
                        SELECT 1 FROM messages
                        WHERE account_id = ?1 AND folder_path = ?2 AND message_id_header = ?3 AND id != ?4
                    )",
                    params![account_id, dest, hdr, msg_id],
                    |r| r.get::<_, i32>(0),
                )
                .unwrap_or(0)
                    != 0
            }
            None => false,
        };

        if is_true_duplicate {
            tx.execute(
                "DELETE FROM messages_fts WHERE message_id = ?1",
                params![msg_id],
            )?;
            tx.execute("DELETE FROM messages WHERE id = ?1", params![msg_id])?;
        } else {
            let uid_collision: bool = tx
                .query_row(
                    "SELECT EXISTS(
                        SELECT 1 FROM messages
                        WHERE account_id = ?1 AND folder_path = ?2 AND uid = ?3 AND id != ?4
                    )",
                    params![account_id, dest, summary.uid.0, msg_id],
                    |r| r.get::<_, i32>(0),
                )
                .unwrap_or(0)
                != 0;

            if uid_collision {
                let max_uid: u32 = tx
                    .query_row(
                        "SELECT COALESCE(MAX(uid), 0) FROM messages
                         WHERE account_id = ?1 AND folder_path = ?2",
                        params![account_id, dest],
                        |r| r.get(0),
                    )
                    .unwrap_or(0);
                let new_uid = max_uid.max(0x7000_0000).saturating_add(1);
                if keep_needs_reply {
                    tx.execute(
                        "UPDATE messages
                         SET folder_path = ?2, uid = ?3, snooze_until_ts = NULL
                         WHERE id = ?1",
                        params![msg_id, dest, new_uid],
                    )?;
                } else {
                    tx.execute(
                        "UPDATE messages
                         SET folder_path = ?2, uid = ?3, snooze_until_ts = NULL, needs_reply = 0
                         WHERE id = ?1",
                        params![msg_id, dest, new_uid],
                    )?;
                }
            } else if keep_needs_reply {
                tx.execute(
                    "UPDATE messages
                     SET folder_path = ?2, snooze_until_ts = NULL
                     WHERE id = ?1",
                    params![msg_id, dest],
                )?;
            } else {
                tx.execute(
                    "UPDATE messages
                     SET folder_path = ?2, snooze_until_ts = NULL, needs_reply = 0
                     WHERE id = ?1",
                    params![msg_id, dest],
                )?;
            }
        }
        moved_to_folder = Some(FolderPath::new(dest));
    }

    Ok(moved_to_folder)
}

pub fn apply_mail_rule_to_existing(
    conn: &mut Connection,
    rule_id: &str,
    now_ts: i64,
) -> StoreResult<RuleRunResult> {
    let rule = get_mail_rule(conn, rule_id)?;
    validate_rule(&rule).map_err(StoreError::InvalidState)?;
    let candidates = load_inbox_rule_candidates(conn, rule.account_id.as_ref())?;

    let tx = conn.transaction()?;
    let mut archive_cache: std::collections::HashMap<String, String> =
        std::collections::HashMap::new();
    let mut result = RuleRunResult::default();
    let mut seen_accounts: std::collections::HashSet<AccountId> = std::collections::HashSet::new();
    let actions_summary = format_rule_actions_summary(&rule.actions);

    for candidate in candidates {
        if !eval_rule_against_candidate(&rule, &candidate) {
            continue;
        }
        let mut current_category = candidate.summary.category;
        let mut current_source = candidate.summary.category_source.clone();
        let mut acc = CollectedRuleActions::default();
        fold_rule_actions(
            &tx,
            candidate.summary.account_id.as_str(),
            &rule.actions,
            &mut current_category,
            &mut current_source,
            &mut archive_cache,
            &mut acc,
        )?;
        let moved_to_folder = apply_collected_actions_in_tx(&tx, &candidate.summary, &acc)?;
        record_rule_execution_in_tx(
            &tx,
            &rule.id,
            &rule.name,
            candidate.summary.id.as_str(),
            candidate.summary.account_id.as_str(),
            &candidate.summary.subject,
            &candidate.summary.from.address,
            &actions_summary,
            RuleTriggerSource::ManualRun,
            now_ts,
        )?;

        result.matched_count += 1;
        result
            .affected_message_ids
            .push(candidate.summary.id.clone());
        if seen_accounts.insert(candidate.summary.account_id.clone()) {
            result
                .affected_account_ids
                .push(candidate.summary.account_id.clone());
        }
        result.affected_messages.push(RuleAffectedMessage {
            message_id: candidate.summary.id,
            account_id: candidate.summary.account_id,
            original_folder: candidate.summary.folder_path,
            uid: candidate.summary.uid,
            marked_read: acc.marked_read,
            starred: acc.starred,
            moved_to_folder,
            category_changed: acc.category_changed,
        });
    }

    if result.matched_count > 0 {
        tx.execute(
            "UPDATE mail_rules
             SET hit_count = hit_count + ?2, last_hit_ts = ?3
             WHERE id = ?1",
            params![&rule.id, result.matched_count as i64, now_ts],
        )?;
    }

    tx.commit()?;
    Ok(result)
}

pub fn apply_enabled_rules_to_message(
    conn: &mut Connection,
    message_id: &MessageId,
    now_ts: i64,
) -> StoreResult<RuleApplyMessageResult> {
    let tx = conn.transaction()?;

    let candidate: RuleCandidateRow = tx
        .query_row(
            "SELECT m.id, m.account_id, m.folder_path, m.uid, m.message_id_header, m.thread_id, m.subject,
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
             WHERE m.id = ?1",
            params![message_id.as_str()],
            |r| {
                let summary = map_message_summary(r)?;
                let text_body: String = r.get(28)?;
                Ok(RuleCandidateRow { summary, text_body })
            },
        )
        .optional()?
        .ok_or_else(|| StoreError::NotFound(format!("message '{message_id}'")))?;

    if candidate.summary.is_draft {
        tx.commit()?;
        return Ok(RuleApplyMessageResult::default());
    }

    let enabled_rules: Vec<MailRule> = {
        let mut stmt = tx.prepare(
            "SELECT id, name, enabled, account_id, match_mode, conditions_json, actions_json,
                    stop_processing, priority, hit_count, last_hit_ts, created_at_ts, updated_at_ts
             FROM mail_rules
             WHERE enabled = 1
             ORDER BY priority ASC, created_at_ts ASC, id ASC",
        )?;
        let rows = stmt.query_map([], map_mail_rule)?;
        let mut out = Vec::new();
        for r in rows {
            out.push(r?);
        }
        out
    };

    if enabled_rules.is_empty() {
        tx.commit()?;
        return Ok(RuleApplyMessageResult::default());
    }

    let to_addrs: Vec<String> = candidate
        .summary
        .to
        .iter()
        .map(|addr| addr.address.clone())
        .collect();
    let has_unsubscribe = candidate.summary.unsubscribe_url.is_some()
        || candidate.summary.unsubscribe_mailto.is_some();

    let mut current_category = candidate.summary.category;
    let mut current_source = candidate.summary.category_source.clone();
    let mut archive_cache: std::collections::HashMap<String, String> =
        std::collections::HashMap::new();
    let mut acc = CollectedRuleActions::default();
    let mut matched_rule_ids = Vec::new();
    let mut matched_rule_snapshots: Vec<(&str, &str, String)> = Vec::new();

    for rule in &enabled_rules {
        let eval_input = RuleEvalInput {
            account_id: candidate.summary.account_id.as_str(),
            from_addr: &candidate.summary.from.address,
            from_name: candidate.summary.from.name.as_deref(),
            to_addrs: &to_addrs,
            subject: &candidate.summary.subject,
            snippet: &candidate.summary.snippet,
            text_body: &candidate.text_body,
            has_attachments: candidate.summary.has_attachments,
            category: current_category,
            has_unsubscribe,
        };
        if !evaluate_rule(rule, &eval_input) {
            continue;
        }
        matched_rule_ids.push(rule.id.clone());
        matched_rule_snapshots.push((
            rule.id.as_str(),
            rule.name.as_str(),
            format_rule_actions_summary(&rule.actions),
        ));
        fold_rule_actions(
            &tx,
            candidate.summary.account_id.as_str(),
            &rule.actions,
            &mut current_category,
            &mut current_source,
            &mut archive_cache,
            &mut acc,
        )?;
        if rule.stop_processing {
            break;
        }
    }

    let target_folder = if !matched_rule_ids.is_empty() {
        let moved = apply_collected_actions_in_tx(&tx, &candidate.summary, &acc)?;
        for (rid, rname, actions_summary) in &matched_rule_snapshots {
            tx.execute(
                "UPDATE mail_rules SET hit_count = hit_count + 1, last_hit_ts = ?2 WHERE id = ?1",
                params![rid, now_ts],
            )?;
            record_rule_execution_in_tx(
                &tx,
                rid,
                rname,
                candidate.summary.id.as_str(),
                candidate.summary.account_id.as_str(),
                &candidate.summary.subject,
                &candidate.summary.from.address,
                actions_summary,
                RuleTriggerSource::AutoSync,
                now_ts,
            )?;
        }
        moved
    } else {
        None
    };

    tx.commit()?;

    Ok(RuleApplyMessageResult {
        matched_rule_ids,
        marked_read: acc.marked_read,
        starred: acc.starred,
        archived_or_moved: target_folder.is_some(),
        target_folder,
        category_changed: acc.category_changed,
        needs_reply_changed: acc.needs_reply_changed,
    })
}
