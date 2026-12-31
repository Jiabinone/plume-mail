mod drafts;
mod time_spec;

pub use drafts::DraftsAction;
pub(crate) use drafts::run_drafts;
#[cfg(test)]
pub(crate) use drafts::run_drafts_with_io;
pub use time_spec::{parse_time_spec, resolve_target_timestamp};

use clap::{Args, Subcommand};
use plume_core::{
    AccountId, FolderInfo, FolderPath, MessageFlagsUpdate, MessageId, MessageSummary, SmartFolder,
    SpecialUse,
};
use plume_protocol::{
    MessageFlagsParams, MessageIdParams, MessageMoveParams, MessageSearchParams,
    MessagesBatchSetLabelsParams, MessagesListParams,
};
use serde::Serialize;
use serde_json::{Value, json};
use std::collections::{HashMap, HashSet};
use std::io::Write;

use crate::commands::{CliArgs, ExitCode};
use crate::rpc_client::call_rpc_ok;

pub const DEFAULT_BATCH_LIMIT: usize = 50;
pub const MAX_BATCH_LIMIT: usize = 200;

/// Actions supported by `plume batch`.
#[derive(Debug, Subcommand)]
pub enum BatchAction {
    /// Archive matched messages into each account's Archive folder
    Archive,
    /// Mark matched messages as read
    MarkRead,
    /// Mark matched messages as unread
    MarkUnread,
    /// Star matched messages
    Star,
    /// Unstar matched messages
    Unstar,
    /// Delete matched messages (requires --yes unless --dry-run is set)
    Delete,
    /// Move matched messages to a target folder
    Move {
        #[arg(long)]
        to: String,
    },
    /// Apply a custom label to matched messages
    Label {
        #[arg(long)]
        label_id: String,
    },
}

/// Arguments and target selectors for `plume batch`.
#[derive(Debug, Args)]
pub struct BatchCommandArgs {
    #[arg(long, global = true)]
    pub query: Option<String>,
    #[arg(long, global = true)]
    pub smart: Option<String>,
    #[arg(long, global = true, value_delimiter = ',')]
    pub ids: Vec<String>,
    #[arg(long, global = true)]
    pub account: Option<String>,
    #[arg(long, global = true, default_value_t = DEFAULT_BATCH_LIMIT)]
    pub limit: usize,
    #[arg(long, global = true)]
    pub dry_run: bool,
    #[arg(long, global = true)]
    pub yes: bool,
    #[command(subcommand)]
    pub action: BatchAction,
}

pub type BatchArgs = BatchCommandArgs;

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct BatchTargetResult {
    pub message_id: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub account_id: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub subject: Option<String>,
    pub status: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub detail: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct BatchReport {
    pub action: String,
    pub dry_run: bool,
    pub matched: usize,
    pub succeeded: usize,
    pub failed: usize,
    pub targets: Vec<BatchTargetResult>,
}

pub(crate) async fn run_batch(args: &CliArgs, batch: &BatchCommandArgs) -> i32 {
    run_batch_with_io(args, batch, &mut std::io::stdout(), &mut std::io::stderr()).await
}

pub(crate) async fn run_batch_with_io<W: Write, E: Write>(
    args: &CliArgs,
    batch: &BatchCommandArgs,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let plan = match validate_batch_request(batch) {
        Ok(p) => p,
        Err(msg) => return emit_io_err(out, err, args.json, ExitCode::Usage as i32, &msg),
    };
    let targets = match resolve_batch_targets(args, &plan).await {
        Ok(t) => t,
        Err((code, msg)) => return emit_io_err(out, err, args.json, code, &msg),
    };
    let action_name = batch_action_name(plan.action).to_owned();
    let report = if plan.dry_run {
        let planned = planned_action_label(plan.action);
        let items: Vec<_> = targets
            .into_iter()
            .map(|t| BatchTargetResult {
                message_id: t.id,
                account_id: t.account_id,
                subject: t.subject,
                status: "dry_run".to_owned(),
                detail: Some(planned.clone()),
                error: None,
            })
            .collect();
        BatchReport {
            action: action_name,
            dry_run: true,
            matched: items.len(),
            succeeded: 0,
            failed: 0,
            targets: items,
        }
    } else {
        execute_batch_plan(args, plan.action, action_name, targets).await
    };

    let code = if report.failed > 0 {
        ExitCode::RemoteError as i32
    } else {
        ExitCode::Ok as i32
    };
    let write_code = if args.json {
        match serde_json::to_value(&report) {
            Ok(val) => emit_io_json(out, err, &val),
            Err(e) => {
                return emit_io_err(
                    out,
                    err,
                    true,
                    ExitCode::RemoteError as i32,
                    &format!("serialize batch report: {e}"),
                );
            }
        }
    } else {
        emit_io_line(out, err, &format_batch_report_human(&report))
    };
    if write_code != ExitCode::Ok as i32 {
        write_code
    } else {
        code
    }
}

enum BatchSelector {
    Query(String),
    Smart(SmartFolder),
    Ids(Vec<String>),
}
struct ValidatedBatchPlan<'a> {
    selector: BatchSelector,
    account_id: Option<AccountId>,
    limit: usize,
    dry_run: bool,
    action: &'a BatchAction,
}
struct BatchTarget {
    id: String,
    account_id: Option<String>,
    subject: Option<String>,
}

fn validate_batch_request(batch: &BatchCommandArgs) -> Result<ValidatedBatchPlan<'_>, String> {
    if batch.limit == 0 || batch.limit > MAX_BATCH_LIMIT {
        return Err(format!(
            "--limit {} out of allowed range 1..={MAX_BATCH_LIMIT}",
            batch.limit
        ));
    }
    let count = usize::from(batch.query.is_some())
        + usize::from(batch.smart.is_some())
        + usize::from(!batch.ids.is_empty());
    if count == 0 {
        return Err("specify exactly one target selector: --query, --smart, or --ids".to_owned());
    }
    if count > 1 {
        return Err("--query, --smart, and --ids are mutually exclusive".to_owned());
    }
    let selector = if let Some(q) = batch.query.as_deref() {
        let trimmed = q.trim();
        if trimmed.is_empty() {
            return Err("--query must not be empty".to_owned());
        }
        BatchSelector::Query(trimmed.to_owned())
    } else if let Some(s) = batch.smart.as_deref() {
        let trimmed = s.trim();
        let sf = serde_json::from_value::<SmartFolder>(Value::String(trimmed.to_owned()))
            .map_err(|_| format!("invalid smart folder '{trimmed}'"))?;
        BatchSelector::Smart(sf)
    } else {
        let (mut seen, mut ids) = (
            HashSet::with_capacity(batch.ids.len()),
            Vec::with_capacity(batch.ids.len()),
        );
        for raw in &batch.ids {
            let trimmed = raw.trim();
            if trimmed.is_empty() {
                return Err("--ids must not contain empty message IDs".to_owned());
            }
            if seen.insert(trimmed.to_owned()) {
                ids.push(trimmed.to_owned());
            }
        }
        if ids.len() > batch.limit {
            return Err(format!(
                "target count ({}) exceeds --limit ({})",
                ids.len(),
                batch.limit
            ));
        }
        BatchSelector::Ids(ids)
    };
    let account_id = opt_non_empty(batch.account.as_deref(), "--account")?.map(AccountId::new);
    match &batch.action {
        BatchAction::Move { to } if to.trim().is_empty() => {
            return Err("--to folder must not be empty".to_owned());
        }
        BatchAction::Label { label_id } if label_id.trim().is_empty() => {
            return Err("--label-id must not be empty".to_owned());
        }
        BatchAction::Delete if !batch.dry_run && !batch.yes => {
            return Err(
                "batch delete requires --yes to confirm deletion (or pass --dry-run to preview)"
                    .to_owned(),
            );
        }
        _ => {}
    }
    Ok(ValidatedBatchPlan {
        selector,
        account_id,
        limit: batch.limit,
        dry_run: batch.dry_run,
        action: &batch.action,
    })
}

async fn resolve_batch_targets(
    args: &CliArgs,
    plan: &ValidatedBatchPlan<'_>,
) -> Result<Vec<BatchTarget>, (i32, String)> {
    let (method, val) = match &plan.selector {
        BatchSelector::Ids(ids) => {
            return Ok(ids
                .iter()
                .map(|id| BatchTarget {
                    id: id.clone(),
                    account_id: None,
                    subject: None,
                })
                .collect());
        }
        BatchSelector::Query(query) => {
            let p = MessageSearchParams {
                query: query.clone(),
                account_id: plan.account_id.clone(),
                folder: None,
                remote: false,
                limit: plan.limit,
            };
            (
                "messages.search",
                call_serialized_rpc(args, "messages.search", p).await?,
            )
        }
        BatchSelector::Smart(sf) => {
            let p = MessagesListParams {
                smart_folder: Some(*sf),
                account_id: plan.account_id.clone(),
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: None,
                label_id: None,
                limit: plan.limit,
                offset: 0,
            };
            (
                "messages.list",
                call_serialized_rpc(args, "messages.list", p).await?,
            )
        }
    };
    let mut list: Vec<MessageSummary> = serde_json::from_value(val).map_err(|e| {
        (
            ExitCode::RemoteError as i32,
            format!("invalid {method} response: {e}"),
        )
    })?;
    list.truncate(plan.limit);
    Ok(list
        .into_iter()
        .map(|m| BatchTarget {
            id: m.id.as_str().to_owned(),
            account_id: Some(m.account_id.as_str().to_owned()),
            subject: Some(m.subject),
        })
        .collect())
}

async fn execute_batch_plan(
    args: &CliArgs,
    action: &BatchAction,
    action_name: String,
    targets: Vec<BatchTarget>,
) -> BatchReport {
    let (mut archive_cache, mut all_folders_cache) = (HashMap::new(), None);
    let (mut results, mut succeeded, mut failed) =
        (Vec::with_capacity(targets.len()), 0usize, 0usize);
    for target in targets {
        match execute_single_target(
            args,
            action,
            &target.id,
            target.account_id.as_deref(),
            &mut archive_cache,
            &mut all_folders_cache,
        )
        .await
        {
            Ok(detail) => {
                succeeded += 1;
                results.push(BatchTargetResult {
                    message_id: target.id,
                    account_id: target.account_id,
                    subject: target.subject,
                    status: "succeeded".to_owned(),
                    detail: Some(detail),
                    error: None,
                });
            }
            Err(err_msg) => {
                failed += 1;
                results.push(BatchTargetResult {
                    message_id: target.id,
                    account_id: target.account_id,
                    subject: target.subject,
                    status: "failed".to_owned(),
                    detail: None,
                    error: Some(err_msg),
                });
            }
        }
    }
    BatchReport {
        action: action_name,
        dry_run: false,
        matched: results.len(),
        succeeded,
        failed,
        targets: results,
    }
}

async fn execute_single_target(
    args: &CliArgs,
    action: &BatchAction,
    message_id: &str,
    account_id: Option<&str>,
    archive_cache: &mut HashMap<String, FolderPath>,
    all_folders_cache: &mut Option<Vec<FolderInfo>>,
) -> Result<String, String> {
    let mid = MessageId::new(message_id);
    match action {
        BatchAction::Archive => {
            let folder = resolve_archive_folder(
                args,
                message_id,
                account_id,
                archive_cache,
                all_folders_cache,
            )
            .await?;
            call_serialized_rpc(
                args,
                "messages.move",
                MessageMoveParams {
                    message_id: mid,
                    to_folder: folder.clone(),
                },
            )
            .await
            .map_err(|(_, m)| m)?;
            Ok(format!("moved to {}", folder.as_str()))
        }
        BatchAction::MarkRead
        | BatchAction::MarkUnread
        | BatchAction::Star
        | BatchAction::Unstar => {
            let (read, starred) = match action {
                BatchAction::MarkRead => (Some(true), None),
                BatchAction::MarkUnread => (Some(false), None),
                BatchAction::Star => (None, Some(true)),
                BatchAction::Unstar => (None, Some(false)),
                _ => unreachable!(),
            };
            let flags = MessageFlagsUpdate {
                read,
                starred,
                needs_reply: None,
                pinned: None,
            };
            call_serialized_rpc(
                args,
                "messages.set_flags",
                MessageFlagsParams {
                    message_id: mid,
                    flags,
                },
            )
            .await
            .map_err(|(_, m)| m)?;
            Ok(planned_action_label(action))
        }
        BatchAction::Delete => {
            call_serialized_rpc(args, "messages.delete", MessageIdParams { message_id: mid })
                .await
                .map_err(|(_, m)| m)?;
            Ok("deleted".to_owned())
        }
        BatchAction::Move { to } => {
            let dest = FolderPath::new(to.trim());
            call_serialized_rpc(
                args,
                "messages.move",
                MessageMoveParams {
                    message_id: mid,
                    to_folder: dest.clone(),
                },
            )
            .await
            .map_err(|(_, m)| m)?;
            Ok(format!("moved to {}", dest.as_str()))
        }
        BatchAction::Label { label_id } => {
            let lid = label_id.trim().to_owned();
            let params = MessagesBatchSetLabelsParams {
                message_ids: vec![mid],
                add_label_ids: vec![lid.clone()],
                remove_label_ids: vec![],
            };
            call_serialized_rpc(args, "messages.batch_set_labels", params)
                .await
                .map_err(|(_, m)| m)?;
            Ok(format!("applied label {lid}"))
        }
    }
}

async fn resolve_archive_folder(
    args: &CliArgs,
    message_id: &str,
    account_id: Option<&str>,
    archive_cache: &mut HashMap<String, FolderPath>,
    all_folders_cache: &mut Option<Vec<FolderInfo>>,
) -> Result<FolderPath, String> {
    if let Some(acct) = account_id {
        if let Some(cached) = archive_cache.get(acct) {
            return Ok(cached.clone());
        }
        let val = call_rpc_ok(args, "folders.list", json!({ "account_id": acct }))
            .await
            .map_err(|(_, m)| m)?;
        let folders: Vec<FolderInfo> = serde_json::from_value(val)
            .map_err(|e| format!("invalid folders.list response: {e}"))?;
        let chosen = pick_archive_folder(&folders);
        archive_cache.insert(acct.to_owned(), chosen.clone());
        return Ok(chosen);
    }
    if all_folders_cache.is_none() {
        let val = call_rpc_ok(args, "folders.list", json!({ "account_id": null }))
            .await
            .map_err(|(_, m)| m)?;
        let folders: Vec<FolderInfo> = serde_json::from_value(val)
            .map_err(|e| format!("invalid folders.list response: {e}"))?;
        *all_folders_cache = Some(folders);
    }
    let folders = all_folders_cache.as_deref().unwrap_or(&[]);
    if let Some(prefix) = message_id.split(':').next() {
        let scoped: Vec<_> = folders
            .iter()
            .filter(|f| f.account_id.as_str() == prefix)
            .cloned()
            .collect();
        if !scoped.is_empty() {
            return Ok(pick_archive_folder(&scoped));
        }
    }
    Ok(pick_archive_folder(folders))
}

fn pick_archive_folder(folders: &[FolderInfo]) -> FolderPath {
    folders
        .iter()
        .find(|f| f.special_use == SpecialUse::Archive)
        .or_else(|| {
            folders
                .iter()
                .find(|f| f.path.as_str().eq_ignore_ascii_case("Archive"))
        })
        .map(|f| f.path.clone())
        .unwrap_or_else(|| FolderPath::new("Archive"))
}

pub(super) fn opt_non_empty<'a>(
    raw: Option<&'a str>,
    flag: &str,
) -> Result<Option<&'a str>, String> {
    match raw {
        Some(s) if s.trim().is_empty() => Err(format!("{flag} must not be empty")),
        Some(s) => Ok(Some(s.trim())),
        None => Ok(None),
    }
}

fn batch_action_name(action: &BatchAction) -> &'static str {
    match action {
        BatchAction::Archive => "archive",
        BatchAction::MarkRead => "mark-read",
        BatchAction::MarkUnread => "mark-unread",
        BatchAction::Star => "star",
        BatchAction::Unstar => "unstar",
        BatchAction::Delete => "delete",
        BatchAction::Move { .. } => "move",
        BatchAction::Label { .. } => "label",
    }
}

fn planned_action_label(action: &BatchAction) -> String {
    match action {
        BatchAction::Archive => "move to Archive".to_owned(),
        BatchAction::MarkRead => "mark read".to_owned(),
        BatchAction::MarkUnread => "mark unread".to_owned(),
        BatchAction::Star => "star".to_owned(),
        BatchAction::Unstar => "unstar".to_owned(),
        BatchAction::Delete => "delete".to_owned(),
        BatchAction::Move { to } => format!("move to {}", to.trim()),
        BatchAction::Label { label_id } => format!("apply label {}", label_id.trim()),
    }
}

fn format_batch_report_human(report: &BatchReport) -> String {
    if report.dry_run {
        let mut lines = vec![format!(
            "Batch {} [DRY-RUN]: matched {} message(s), no changes made.",
            report.action, report.matched
        )];
        for t in &report.targets {
            let plan = t.detail.as_deref().unwrap_or(&report.action);
            match t.subject.as_deref().filter(|s| !s.is_empty()) {
                Some(subj) => lines.push(format!("  - {} ({}) -> {}", t.message_id, subj, plan)),
                None => lines.push(format!("  - {} -> {}", t.message_id, plan)),
            }
        }
        return lines.join("\n");
    }
    let mut lines = vec![format!(
        "Batch {}: matched {}, succeeded {}, failed {}.",
        report.action, report.matched, report.succeeded, report.failed
    )];
    for t in &report.targets {
        if t.status == "failed" {
            lines.push(format!(
                "  ! {} failed: {}",
                t.message_id,
                t.error.as_deref().unwrap_or("unknown error")
            ));
        }
    }
    lines.join("\n")
}

pub(super) async fn call_serialized_rpc<T: Serialize>(
    args: &CliArgs,
    method: &str,
    params: T,
) -> Result<Value, (i32, String)> {
    let val = serde_json::to_value(params).map_err(|e| {
        (
            ExitCode::RemoteError as i32,
            format!("serialize {method} params: {e}"),
        )
    })?;
    call_rpc_ok(args, method, val).await
}

pub(super) fn emit_io_err<W: Write, E: Write>(
    out: &mut W,
    err: &mut E,
    json_mode: bool,
    code: i32,
    msg: &str,
) -> i32 {
    if json_mode {
        let _ = writeln!(out, "{}", json!({ "error": msg, "exit_code": code }));
    } else {
        let _ = writeln!(err, "error: {msg}");
    }
    code
}

pub(super) fn emit_io_json<W: Write, E: Write>(out: &mut W, err: &mut E, val: &Value) -> i32 {
    match crate::format_pretty_json(val) {
        Ok(s) => emit_io_line(out, err, &s),
        Err(e) => emit_io_err(out, err, true, ExitCode::RemoteError as i32, &e),
    }
}

pub(super) fn emit_io_line<W: Write, E: Write>(out: &mut W, err: &mut E, text: &str) -> i32 {
    if let Err(e) = writeln!(out, "{text}") {
        let _ = writeln!(err, "error: write output: {e}");
        return ExitCode::RemoteError as i32;
    }
    ExitCode::Ok as i32
}
