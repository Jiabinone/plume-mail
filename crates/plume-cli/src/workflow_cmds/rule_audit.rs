use std::io::Write;

use plume_core::{
    MailRule, RuleExecutionLogEntry, RuleHitStat, RulePreviewResult, clamp_rule_audit_limit,
};
use plume_protocol::{
    RuleAuditLogClearParams, RuleAuditLogClearResult, RuleAuditLogListParams, RulePreviewParams,
};
use serde_json::json;

use crate::commands::{CliArgs, ExitCode};
use crate::rpc_client::call_rpc_ok;

use super::{Io, RulesAction, require_non_empty, rpc_and_render, write_cli_error};

const MAX_RULE_PREVIEW_LIMIT: usize = 50;

pub(super) async fn run_rule_audit_action<W: Write, E: Write>(
    args: &CliArgs,
    action: &RulesAction,
    io: &mut Io<'_, W, E>,
) -> Option<i32> {
    match action {
        RulesAction::AuditLog {
            rule_id,
            account,
            limit,
        } => Some(run_audit_log(args, rule_id.as_deref(), account.as_deref(), *limit, io).await),
        RulesAction::Stats => Some(run_stats(args, io).await),
        RulesAction::ClearLog {
            rule_id,
            older_than_days,
            yes,
        } => Some(run_clear_log(args, rule_id.as_deref(), *older_than_days, *yes, io).await),
        RulesAction::Preview { rule_id, limit } => {
            Some(run_preview(args, rule_id, *limit, io).await)
        }
        _ => None,
    }
}

async fn run_audit_log<W: Write, E: Write>(
    args: &CliArgs,
    rule_id: Option<&str>,
    account: Option<&str>,
    limit: usize,
    io: &mut Io<'_, W, E>,
) -> i32 {
    let rid = match rule_id {
        Some(raw) => match require_non_empty(args, raw, "--rule-id must not be empty", io) {
            Ok(v) => Some(v.to_owned()),
            Err(code) => return code,
        },
        None => None,
    };
    let acct = match account {
        Some(raw) => match require_non_empty(args, raw, "--account must not be empty", io) {
            Ok(v) => Some(v.to_owned()),
            Err(code) => return code,
        },
        None => None,
    };
    let clamped_limit = clamp_rule_audit_limit(Some(limit));

    rpc_and_render::<Vec<RuleExecutionLogEntry>, _, _, _, _>(
        args,
        "rules.audit_log",
        RuleAuditLogListParams {
            rule_id: rid,
            account_id: acct,
            limit: Some(clamped_limit),
        },
        io,
        "invalid rule audit log response from daemon",
        |entries| format_rule_audit_log_human(entries),
    )
    .await
}

async fn run_stats<W: Write, E: Write>(args: &CliArgs, io: &mut Io<'_, W, E>) -> i32 {
    rpc_and_render::<Vec<RuleHitStat>, _, _, _, _>(
        args,
        "rules.hit_stats",
        json!({}),
        io,
        "invalid rule hit stats response from daemon",
        |stats| format_rule_hit_stats_human(stats),
    )
    .await
}

async fn run_clear_log<W: Write, E: Write>(
    args: &CliArgs,
    rule_id: Option<&str>,
    older_than_days: Option<u32>,
    yes: bool,
    io: &mut Io<'_, W, E>,
) -> i32 {
    if !yes {
        return write_cli_error(
            io,
            args.json,
            ExitCode::Usage as i32,
            "plume rules clear-log requires --yes to confirm deletion",
        );
    }
    let rid = match rule_id {
        Some(raw) => match require_non_empty(args, raw, "--rule-id must not be empty", io) {
            Ok(v) => Some(v.to_owned()),
            Err(code) => return code,
        },
        None => None,
    };
    let rid_label = rid.clone();

    rpc_and_render::<RuleAuditLogClearResult, _, _, _, _>(
        args,
        "rules.clear_audit_log",
        RuleAuditLogClearParams {
            rule_id: rid,
            older_than_days,
        },
        io,
        "invalid clear_audit_log response from daemon",
        move |res| format_clear_rule_audit_log_human(res, rid_label.as_deref(), older_than_days),
    )
    .await
}

async fn run_preview<W: Write, E: Write>(
    args: &CliArgs,
    rule_id: &str,
    limit: usize,
    io: &mut Io<'_, W, E>,
) -> i32 {
    let Ok(rid) = require_non_empty(args, rule_id, "rule_id must not be empty", io) else {
        return ExitCode::Usage as i32;
    };
    let clamped_limit = limit.clamp(1, MAX_RULE_PREVIEW_LIMIT);

    let list_val = match call_rpc_ok(args, "rules.list", json!({})).await {
        Ok(v) => v,
        Err((code, msg)) => return write_cli_error(io, args.json, code, &msg),
    };
    let rules: Vec<MailRule> = match serde_json::from_value(list_val) {
        Ok(list) => list,
        Err(e) => {
            return write_cli_error(
                io,
                args.json,
                ExitCode::RemoteError as i32,
                &format!("invalid rules response from daemon: {e}"),
            );
        }
    };
    let Some(rule) = rules.into_iter().find(|r| r.id == rid) else {
        return write_cli_error(
            io,
            args.json,
            ExitCode::NotFound as i32,
            &format!("rule '{rid}' not found"),
        );
    };

    let rule_for_human = rule.clone();
    rpc_and_render::<RulePreviewResult, _, _, _, _>(
        args,
        "rules.preview",
        RulePreviewParams {
            rule,
            limit: Some(clamped_limit),
        },
        io,
        "invalid rule preview response from daemon",
        move |pv| format_rule_preview_human(&rule_for_human, pv),
    )
    .await
}

/// Formats `rules.audit_log` entries for human-readable output.
pub fn format_rule_audit_log_human(entries: &[RuleExecutionLogEntry]) -> String {
    if entries.is_empty() {
        return "No rule execution audit log entries.".to_owned();
    }
    let mut lines = vec![format!("Rule Audit Log ({}):", entries.len())];
    for entry in entries {
        lines.push(format!(
            "  [{}] {} (rule: {}, source: {}, account: {})",
            format_utc_ts(entry.executed_at_ts),
            entry.rule_name,
            entry.rule_id,
            entry.trigger_source.as_str(),
            entry.account_id
        ));
        lines.push(format!(
            "      msg: {} | from: {} | subject: {}",
            entry.message_id, entry.from_addr, entry.message_subject
        ));
        if !entry.actions_summary.is_empty() {
            lines.push(format!("      actions: {}", entry.actions_summary));
        }
    }
    lines.join("\n")
}

/// Formats `rules.hit_stats` entries for human-readable output.
pub fn format_rule_hit_stats_human(stats: &[RuleHitStat]) -> String {
    if stats.is_empty() {
        return "No rule hit statistics recorded.".to_owned();
    }
    let mut lines = vec![format!("Rule Hit Stats ({}):", stats.len())];
    for stat in stats {
        lines.push(format!(
            "  - {} (id: {}): {} hit(s), last hit: {}",
            stat.rule_name,
            stat.rule_id,
            stat.hit_count_logged,
            format_utc_ts(stat.last_hit_ts)
        ));
    }
    lines.join("\n")
}

/// Formats a `rules.clear_audit_log` result for human-readable output.
pub fn format_clear_rule_audit_log_human(
    res: &RuleAuditLogClearResult,
    rule_id: Option<&str>,
    older_than_days: Option<u32>,
) -> String {
    let mut filters = Vec::new();
    if let Some(rid) = rule_id {
        filters.push(format!("rule: {rid}"));
    }
    if let Some(days) = older_than_days {
        filters.push(format!("older_than_days: {days}"));
    }
    let scope = if filters.is_empty() {
        String::new()
    } else {
        format!(" ({})", filters.join(", "))
    };
    format!(
        "Cleared {} rule audit log entry(ies){scope}.",
        res.deleted_count
    )
}

/// Formats a `rules.preview` result for human-readable output.
pub fn format_rule_preview_human(rule: &MailRule, preview: &RulePreviewResult) -> String {
    let mut lines = vec![format!(
        "Rule Preview: {} (id: {}) — {} matched message(s), showing {} sample(s):",
        rule.name,
        rule.id,
        preview.matched_count,
        preview.samples.len()
    )];
    if preview.samples.is_empty() {
        lines.push("  (no matching inbox messages)".to_owned());
        return lines.join("\n");
    }
    for msg in &preview.samples {
        let sender = match msg
            .from
            .name
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
        {
            Some(n) => format!("{n} <{}>", msg.from.address),
            None => msg.from.address.clone(),
        };
        lines.push(format!(
            "  - [{}] {} | {} | {} (id: {})",
            msg.account_id,
            sender,
            msg.subject,
            format_utc_ts(msg.date_ts),
            msg.id
        ));
    }
    lines.join("\n")
}

fn format_utc_ts(ts: i64) -> String {
    match time::OffsetDateTime::from_unix_timestamp(ts) {
        Ok(dt) => format!(
            "{:04}-{:02}-{:02} {:02}:{:02} UTC",
            dt.year(),
            u8::from(dt.month()),
            dt.day(),
            dt.hour(),
            dt.minute()
        ),
        Err(_) => ts.to_string(),
    }
}
