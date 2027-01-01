mod format;
mod rule_audit;

#[cfg(test)]
mod rule_audit_tests;

pub use format::{
    format_insights_human, format_label_created_human, format_label_deleted_human,
    format_labels_list_human, format_labels_set_human, format_rule_run_human,
    format_rules_batch_run_human, format_rules_list_human, format_thread_human,
};

use std::collections::HashSet;
use std::io::Write;

use clap::Subcommand;
use plume_core::{
    AccountId, MailLabel, MailRule, MessageId, MessageSummary, RuleRunResult,
    normalize_label_color, validate_label_name,
};
use plume_protocol::{
    InboxInsightsParams, InboxInsightsReport, LabelDeleteParams, LabelUpsertParams,
    MessageIdParams, MessageSetLabelsParams, RuleRunParams,
};
use serde::Serialize;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};

use crate::commands::{CliArgs, ExitCode};
use crate::rpc_client::call_rpc_ok;

/// Subcommands for `plume labels`.
#[derive(Debug, Subcommand)]
pub enum LabelsAction {
    /// List all custom color labels
    List,
    /// Create a new custom color label
    Create {
        /// Label display name (1..=48 characters)
        name: String,
        /// Preset color token (indigo, blue, teal, green, amber, orange, pink, purple, red, slate)
        #[arg(long)]
        color: Option<String>,
    },
    /// Delete a custom color label by ID
    Delete { label_id: String },
    /// Set or clear labels on a message
    Set {
        message_id: String,
        /// Label ID to apply (repeatable)
        #[arg(long = "label", value_name = "ID")]
        labels: Vec<String>,
        /// Clear all labels from the message
        #[arg(long)]
        clear: bool,
    },
}

/// Subcommands for `plume rules`.
#[derive(Debug, Subcommand)]
pub enum RulesAction {
    /// List all smart mail rules
    List,
    /// Retroactively run a specific rule or all enabled rules on existing inbox messages
    Run {
        /// Run only the specified rule ID (runs all enabled rules when omitted)
        #[arg(long)]
        rule_id: Option<String>,
        /// Restrict batch execution to rules matching this account (or global rules)
        #[arg(long)]
        account: Option<String>,
    },
    /// List rule execution audit log entries
    AuditLog {
        /// Optional rule ID filter
        #[arg(long)]
        rule_id: Option<String>,
        /// Optional account ID filter
        #[arg(long)]
        account: Option<String>,
        /// Maximum log entries to return (clamped to 1..=200, default 50)
        #[arg(long, default_value_t = 50)]
        limit: usize,
    },
    /// Show aggregated rule hit statistics from the audit log
    Stats,
    /// Clear rule execution audit log entries (requires --yes)
    ClearLog {
        /// Optional rule ID filter (clears all rules when omitted)
        #[arg(long)]
        rule_id: Option<String>,
        /// Optional age threshold in days (clears entries older than D days)
        #[arg(long)]
        older_than_days: Option<u32>,
        /// Confirm audit log deletion
        #[arg(long)]
        yes: bool,
    },
    /// Dry-run preview an existing rule against inbox messages without modifying state
    Preview {
        /// Target mail rule ID
        rule_id: String,
        /// Maximum sample messages to return (clamped to 1..=50, default 20)
        #[arg(long, default_value_t = 20)]
        limit: usize,
    },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct RuleRunEntry {
    pub rule_id: String,
    pub rule_name: String,
    pub matched_count: usize,
    pub updated_count: usize,
    pub affected_message_ids: Vec<MessageId>,
    pub affected_account_ids: Vec<AccountId>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct RulesBatchRunSummary {
    pub rules_executed: usize,
    pub total_matched: usize,
    pub total_updated: usize,
    pub account_id: Option<String>,
    pub runs: Vec<RuleRunEntry>,
}

pub(super) struct Io<'a, W, E> {
    pub(super) out: &'a mut W,
    pub(super) err: &'a mut E,
}

pub(crate) async fn run_thread(args: &CliArgs, message_id: &str) -> i32 {
    run_thread_with_io(
        args,
        message_id,
        &mut std::io::stdout(),
        &mut std::io::stderr(),
    )
    .await
}

pub(crate) async fn run_labels(args: &CliArgs, action: &LabelsAction) -> i32 {
    run_labels_with_io(args, action, &mut std::io::stdout(), &mut std::io::stderr()).await
}

pub(crate) async fn run_rules(args: &CliArgs, action: &RulesAction) -> i32 {
    run_rules_with_io(args, action, &mut std::io::stdout(), &mut std::io::stderr()).await
}

pub(crate) async fn run_insights(args: &CliArgs, days: u32, account: Option<&str>) -> i32 {
    run_insights_with_io(
        args,
        days,
        account,
        &mut std::io::stdout(),
        &mut std::io::stderr(),
    )
    .await
}

pub(crate) async fn run_thread_with_io<W: Write, E: Write>(
    args: &CliArgs,
    message_id: &str,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let mut io = Io { out, err };
    let Ok(msg_id) = require_non_empty(args, message_id, "message_id must not be empty", &mut io)
    else {
        return ExitCode::Usage as i32;
    };
    let params = MessageIdParams {
        message_id: MessageId::new(msg_id),
    };
    rpc_and_render::<Vec<MessageSummary>, _, _, _, _>(
        args,
        "messages.thread",
        params,
        &mut io,
        "invalid thread response from daemon",
        |msgs| format_thread_human(msgs),
    )
    .await
}

pub(crate) async fn run_labels_with_io<W: Write, E: Write>(
    args: &CliArgs,
    action: &LabelsAction,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let mut io = Io { out, err };
    match action {
        LabelsAction::List => {
            rpc_and_render::<Vec<MailLabel>, _, _, _, _>(
                args,
                "labels.list",
                json!({}),
                &mut io,
                "invalid labels response from daemon",
                |labels| format_labels_list_human(labels),
            )
            .await
        }
        LabelsAction::Create { name, color } => {
            let validated_name = match validate_label_name(name) {
                Ok(n) => n,
                Err(msg) => {
                    return write_cli_error(&mut io, args.json, ExitCode::Usage as i32, &msg);
                }
            };
            let resolved_color = match color {
                Some(raw) => {
                    match require_non_empty(args, raw, "--color must not be empty", &mut io) {
                        Ok(trimmed) => normalize_label_color(trimmed),
                        Err(code) => return code,
                    }
                }
                None => "indigo".to_owned(),
            };
            let params = LabelUpsertParams {
                label: MailLabel {
                    id: String::new(),
                    name: validated_name,
                    color: resolved_color,
                    position: 0,
                    message_count: 0,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
            };
            rpc_and_render::<MailLabel, _, _, _, _>(
                args,
                "labels.upsert",
                params,
                &mut io,
                "invalid label response from daemon",
                format_label_created_human,
            )
            .await
        }
        LabelsAction::Delete { label_id } => {
            let Ok(id) = require_non_empty(args, label_id, "label_id must not be empty", &mut io)
            else {
                return ExitCode::Usage as i32;
            };
            let params = LabelDeleteParams { id: id.to_owned() };
            rpc_and_render::<Value, _, _, _, _>(
                args,
                "labels.delete",
                params,
                &mut io,
                "invalid label delete response from daemon",
                |val| {
                    format_label_deleted_human(
                        id,
                        val.get("deleted").and_then(Value::as_bool).unwrap_or(false),
                    )
                },
            )
            .await
        }
        LabelsAction::Set {
            message_id,
            labels,
            clear,
        } => {
            let Ok(msg_id) =
                require_non_empty(args, message_id, "message_id must not be empty", &mut io)
            else {
                return ExitCode::Usage as i32;
            };
            let label_ids = match resolve_set_label_ids(labels, *clear) {
                Ok(ids) => ids,
                Err(msg) => {
                    return write_cli_error(&mut io, args.json, ExitCode::Usage as i32, &msg);
                }
            };
            let params = MessageSetLabelsParams {
                message_id: MessageId::new(msg_id),
                label_ids,
            };
            rpc_and_render::<Vec<MailLabel>, _, _, _, _>(
                args,
                "messages.set_labels",
                params,
                &mut io,
                "invalid set_labels response from daemon",
                |applied| format_labels_set_human(msg_id, applied, *clear),
            )
            .await
        }
    }
}

pub(crate) async fn run_rules_with_io<W: Write, E: Write>(
    args: &CliArgs,
    action: &RulesAction,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let mut io = Io { out, err };
    match action {
        RulesAction::List => {
            rpc_and_render::<Vec<MailRule>, _, _, _, _>(
                args,
                "rules.list",
                json!({}),
                &mut io,
                "invalid rules response from daemon",
                |rules| format_rules_list_human(rules),
            )
            .await
        }
        RulesAction::Run { rule_id, account } => {
            let acct_filter = match account.as_deref() {
                Some(raw) => {
                    match require_non_empty(args, raw, "--account must not be empty", &mut io) {
                        Ok(v) => Some(v.to_owned()),
                        Err(code) => return code,
                    }
                }
                None => None,
            };
            if let Some(raw_rid) = rule_id.as_deref() {
                let Ok(rid) =
                    require_non_empty(args, raw_rid, "--rule-id must not be empty", &mut io)
                else {
                    return ExitCode::Usage as i32;
                };
                return rpc_and_render::<RuleRunResult, _, _, _, _>(
                    args,
                    "rules.run",
                    RuleRunParams {
                        rule_id: rid.to_owned(),
                    },
                    &mut io,
                    "invalid rule run response from daemon",
                    |res| format_rule_run_human(rid, res),
                )
                .await;
            }
            run_rules_batch(args, acct_filter, &mut io).await
        }
        other => {
            if let Some(code) = rule_audit::run_rule_audit_action(args, other, &mut io).await {
                return code;
            }
            unreachable!("unhandled RulesAction variant")
        }
    }
}

async fn run_rules_batch<W: Write, E: Write>(
    args: &CliArgs,
    acct_filter: Option<String>,
    io: &mut Io<'_, W, E>,
) -> i32 {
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

    let target_rules: Vec<MailRule> = rules
        .into_iter()
        .filter(|r| {
            r.enabled
                && acct_filter
                    .as_deref()
                    .is_none_or(|acct| r.account_id.as_ref().is_none_or(|a| a.as_str() == acct))
        })
        .collect();

    let mut total_matched = 0usize;
    let mut unique_updated: HashSet<MessageId> = HashSet::new();
    let mut runs = Vec::with_capacity(target_rules.len());

    for rule in target_rules {
        let params = match serialize_or_err(
            args,
            "rules.run",
            RuleRunParams {
                rule_id: rule.id.clone(),
            },
            io,
        ) {
            Ok(v) => v,
            Err(code) => return code,
        };
        let val = match call_rpc_ok(args, "rules.run", params).await {
            Ok(v) => v,
            Err((code, msg)) => return write_cli_error(io, args.json, code, &msg),
        };
        let res: RuleRunResult = match serde_json::from_value(val) {
            Ok(r) => r,
            Err(e) => {
                return write_cli_error(
                    io,
                    args.json,
                    ExitCode::RemoteError as i32,
                    &format!("invalid rule run response from daemon: {e}"),
                );
            }
        };
        total_matched += res.matched_count;
        for mid in &res.affected_message_ids {
            unique_updated.insert(mid.clone());
        }
        runs.push(RuleRunEntry {
            rule_id: rule.id,
            rule_name: rule.name,
            matched_count: res.matched_count,
            updated_count: res.affected_message_ids.len(),
            affected_message_ids: res.affected_message_ids,
            affected_account_ids: res.affected_account_ids,
        });
    }

    let summary = RulesBatchRunSummary {
        rules_executed: runs.len(),
        total_matched,
        total_updated: unique_updated.len(),
        account_id: acct_filter,
        runs,
    };

    if args.json {
        let val = match serialize_or_err(args, "rules.run.summary", &summary, io) {
            Ok(v) => v,
            Err(code) => return code,
        };
        return write_json_value(io, &val);
    }
    write_human_line(io, &format_rules_batch_run_human(&summary))
}

pub(crate) async fn run_insights_with_io<W: Write, E: Write>(
    args: &CliArgs,
    days: u32,
    account: Option<&str>,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let mut io = Io { out, err };
    if !(1..=365).contains(&days) {
        return write_cli_error(
            &mut io,
            args.json,
            ExitCode::Usage as i32,
            "--days must be between 1 and 365",
        );
    }
    let account_id = match account {
        Some(raw) => match require_non_empty(args, raw, "--account must not be empty", &mut io) {
            Ok(trimmed) => Some(AccountId::new(trimmed)),
            Err(code) => return code,
        },
        None => None,
    };
    let params = InboxInsightsParams {
        window_days: Some(days),
        account_id,
    };
    rpc_and_render::<InboxInsightsReport, _, _, _, _>(
        args,
        "inbox.insights",
        params,
        &mut io,
        "invalid insights response from daemon",
        format_insights_human,
    )
    .await
}

/// Validates and deduplicates `--label` / `--clear` arguments for `plume labels set`.
pub(crate) fn resolve_set_label_ids(
    raw_labels: &[String],
    clear: bool,
) -> Result<Vec<String>, String> {
    if clear && !raw_labels.is_empty() {
        return Err("cannot combine --clear with --label".to_owned());
    }
    if !clear && raw_labels.is_empty() {
        return Err("provide at least one --label <id> or pass --clear".to_owned());
    }
    if clear {
        return Ok(Vec::new());
    }
    let mut seen = HashSet::with_capacity(raw_labels.len());
    let mut out = Vec::with_capacity(raw_labels.len());
    for raw in raw_labels {
        let trimmed = raw.trim();
        if trimmed.is_empty() {
            return Err("--label must not be empty".to_owned());
        }
        if seen.insert(trimmed.to_owned()) {
            out.push(trimmed.to_owned());
        }
    }
    Ok(out)
}

pub(super) fn require_non_empty<'a, W: Write, E: Write>(
    args: &CliArgs,
    raw: &'a str,
    err_msg: &str,
    io: &mut Io<'_, W, E>,
) -> Result<&'a str, i32> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err(write_cli_error(
            io,
            args.json,
            ExitCode::Usage as i32,
            err_msg,
        ));
    }
    Ok(trimmed)
}

pub(super) fn serialize_or_err<T: Serialize, W: Write, E: Write>(
    args: &CliArgs,
    method: &str,
    params: T,
    io: &mut Io<'_, W, E>,
) -> Result<Value, i32> {
    serde_json::to_value(params).map_err(|e| {
        write_cli_error(
            io,
            args.json,
            ExitCode::RemoteError as i32,
            &format!("serialize {method} params: {e}"),
        )
    })
}

pub(super) async fn rpc_and_render<T, P, W, E, F>(
    args: &CliArgs,
    method: &str,
    params: P,
    io: &mut Io<'_, W, E>,
    invalid_msg: &str,
    format_fn: F,
) -> i32
where
    T: DeserializeOwned,
    P: Serialize,
    W: Write,
    E: Write,
    F: FnOnce(&T) -> String,
{
    let params_val = match serialize_or_err(args, method, params, io) {
        Ok(v) => v,
        Err(code) => return code,
    };
    let val = match call_rpc_ok(args, method, params_val).await {
        Ok(v) => v,
        Err((code, msg)) => return write_cli_error(io, args.json, code, &msg),
    };
    if args.json {
        return write_json_value(io, &val);
    }
    let parsed: T = match serde_json::from_value(val) {
        Ok(v) => v,
        Err(e) => {
            return write_cli_error(
                io,
                args.json,
                ExitCode::RemoteError as i32,
                &format!("{invalid_msg}: {e}"),
            );
        }
    };
    write_human_line(io, &format_fn(&parsed))
}

pub(super) fn write_cli_error<W: Write, E: Write>(
    io: &mut Io<'_, W, E>,
    json_mode: bool,
    code: i32,
    msg: &str,
) -> i32 {
    if json_mode {
        let _ = writeln!(io.out, "{}", json!({ "error": msg, "exit_code": code }));
    } else {
        let _ = writeln!(io.err, "error: {msg}");
    }
    code
}

pub(super) fn write_json_value<W: Write, E: Write>(io: &mut Io<'_, W, E>, val: &Value) -> i32 {
    match crate::format_pretty_json(val) {
        Ok(s) => write_human_line(io, &s),
        Err(e) => write_cli_error(io, true, ExitCode::RemoteError as i32, &e),
    }
}

pub(super) fn write_human_line<W: Write, E: Write>(io: &mut Io<'_, W, E>, text: &str) -> i32 {
    if let Err(e) = writeln!(io.out, "{text}") {
        let _ = writeln!(io.err, "error: write output: {e}");
        return ExitCode::RemoteError as i32;
    }
    ExitCode::Ok as i32
}
