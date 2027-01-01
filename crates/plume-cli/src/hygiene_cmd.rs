use crate::commands::{CliArgs, ExitCode};
pub use crate::hygiene_format::{
    format_bytes, format_cleanup_duplicates_human, format_evict_cache_human,
    format_muted_threads_human, format_outbox_discard_human, format_outbox_inspect_human,
    format_outbox_list_human, format_outbox_retry_human, format_prune_cache_human,
    format_scan_duplicates_human, format_space_hogs_human, format_vacuum_human,
};
use crate::rpc_client::call_rpc_ok;
use clap::{Args, Subcommand};
use plume_core::{CachePruneRequest, MessageId};
use plume_protocol::{
    STORAGE_EVICT_CACHE_MAX_IDS, StorageCleanupDuplicatesParams, StorageEvictCacheParams,
};
use serde_json::{Value, json};
use std::io::Write;

pub const DEFAULT_HOGS_LIMIT: usize = 10;
pub const MAX_HOGS_LIMIT: usize = 100;
pub const DEFAULT_DUPLICATES_LIMIT: usize = 50;
pub const MAX_DUPLICATES_LIMIT: usize = 200;

/// Arguments for `plume storage`.
#[derive(Debug, Clone, Args, PartialEq, Eq)]
pub struct StorageCommandArgs {
    #[command(subcommand)]
    pub action: StorageAction,
}

/// Subcommands for `plume storage`.
#[derive(Debug, Clone, Subcommand, PartialEq, Eq)]
pub enum StorageAction {
    /// Show top heaviest cached messages and senders
    Hogs {
        #[arg(long)]
        account: Option<String>,
        #[arg(long, default_value_t = DEFAULT_HOGS_LIMIT)]
        limit: usize,
    },
    /// Evict cached message bodies and attachment files while keeping metadata
    Evict {
        #[arg(required = true)]
        message_ids: Vec<String>,
        /// Preview affected message IDs without modifying cache
        #[arg(long)]
        dry_run: bool,
        /// Confirm cache eviction
        #[arg(long)]
        yes: bool,
    },
    /// Scan and clean up redundant duplicate messages
    Duplicates(DuplicatesCommandArgs),
    /// Prune aged attachment cache files and/or AI cache entries
    Prune {
        #[arg(long)]
        older_than_days: Option<u32>,
        /// Skip attachment cache pruning and clear AI cache only
        #[arg(long)]
        no_attachments: bool,
        /// Also clear cached AI responses
        #[arg(long)]
        include_ai_cache: bool,
    },
    /// Compact the local SQLite database with VACUUM
    Vacuum,
}

/// Arguments for `plume storage duplicates`.
#[derive(Debug, Clone, Args, PartialEq, Eq)]
pub struct DuplicatesCommandArgs {
    #[command(subcommand)]
    pub action: DuplicatesAction,
}

/// Subcommands for `plume storage duplicates`.
#[derive(Debug, Clone, Subcommand, PartialEq, Eq)]
pub enum DuplicatesAction {
    /// Scan local mailbox for duplicate message groups
    Scan {
        #[arg(long)]
        account: Option<String>,
        #[arg(long, default_value_t = DEFAULT_DUPLICATES_LIMIT)]
        limit: usize,
    },
    /// Delete redundant duplicate message copies (always keeps at least one copy per group)
    Cleanup {
        #[arg(required = true)]
        message_ids: Vec<String>,
        /// Preview target message IDs without deleting
        #[arg(long)]
        dry_run: bool,
        /// Confirm duplicate deletion
        #[arg(long)]
        yes: bool,
    },
}

/// Arguments for `plume outbox`.
#[derive(Debug, Clone, Args, PartialEq, Eq)]
pub struct OutboxCommandArgs {
    /// Only list pending, scheduled, or undo-window outbox items (when listing)
    #[arg(long)]
    pub pending_only: bool,
    #[command(subcommand)]
    pub action: Option<OutboxAction>,
}

/// Subcommands for `plume outbox`.
#[derive(Debug, Clone, Subcommand, PartialEq, Eq)]
pub enum OutboxAction {
    /// List outbox queue items
    List {
        #[arg(long)]
        pending_only: bool,
    },
    /// Inspect an outbox item and its SendRequest payload
    Inspect { outbox_id: String },
    /// Re-queue a failed outbox item for immediate retry
    Retry { outbox_id: String },
    /// Permanently discard a failed or canceled outbox item (requires --yes)
    Discard {
        outbox_id: String,
        #[arg(long)]
        yes: bool,
    },
}

/// Runs `plume storage` against the daemon using stdio.
pub async fn run_storage(args: &CliArgs, opts: &StorageCommandArgs) -> i32 {
    let (mut stdout, mut stderr) = (std::io::stdout(), std::io::stderr());
    run_storage_with_writers(args, opts, &mut stdout, &mut stderr).await
}

/// Runs `plume outbox` against the daemon using stdio.
pub async fn run_outbox(args: &CliArgs, opts: &OutboxCommandArgs) -> i32 {
    let (mut stdout, mut stderr) = (std::io::stdout(), std::io::stderr());
    run_outbox_with_writers(args, opts, &mut stdout, &mut stderr).await
}

/// Runs `plume muted` against the daemon using stdio.
pub async fn run_muted(args: &CliArgs) -> i32 {
    let (mut stdout, mut stderr) = (std::io::stdout(), std::io::stderr());
    run_muted_with_writers(args, &mut stdout, &mut stderr).await
}

pub(crate) async fn run_storage_with_writers<W: Write, E: Write>(
    args: &CliArgs,
    opts: &StorageCommandArgs,
    out: &mut W,
    err: &mut E,
) -> i32 {
    execute_and_render(args, prepare_storage(&opts.action), out, err).await
}

pub(crate) async fn run_outbox_with_writers<W: Write, E: Write>(
    args: &CliArgs,
    opts: &OutboxCommandArgs,
    out: &mut W,
    err: &mut E,
) -> i32 {
    execute_and_render(args, prepare_outbox(opts), out, err).await
}

pub(crate) async fn run_muted_with_writers<W: Write, E: Write>(
    args: &CliArgs,
    out: &mut W,
    err: &mut E,
) -> i32 {
    execute_and_render(
        args,
        Ok(PreparedAction::Rpc(
            "threads.list_muted",
            json!({}),
            HumanFormat::MutedThreads,
        )),
        out,
        err,
    )
    .await
}

enum PreparedAction {
    Rpc(&'static str, Value, HumanFormat),
    DryRun(Value, String),
}

enum HumanFormat {
    SpaceHogs,
    EvictCache,
    ScanDuplicates,
    CleanupDuplicates,
    PruneCache,
    Vacuum,
    OutboxList,
    OutboxInspect,
    OutboxRetry,
    OutboxDiscard,
    MutedThreads,
}

impl HumanFormat {
    fn render(&self, val: &Value) -> String {
        match self {
            Self::SpaceHogs => format_space_hogs_human(val),
            Self::EvictCache => format_evict_cache_human(val),
            Self::ScanDuplicates => format_scan_duplicates_human(val),
            Self::CleanupDuplicates => format_cleanup_duplicates_human(val),
            Self::PruneCache => format_prune_cache_human(val),
            Self::Vacuum => format_vacuum_human(val),
            Self::OutboxList => format_outbox_list_human(val),
            Self::OutboxInspect => format_outbox_inspect_human(val),
            Self::OutboxRetry => format_outbox_retry_human(val),
            Self::OutboxDiscard => format_outbox_discard_human(val),
            Self::MutedThreads => format_muted_threads_human(val),
        }
    }
}

fn prepare_storage(action: &StorageAction) -> Result<PreparedAction, String> {
    match action {
        StorageAction::Hogs { account, limit } => {
            let acc = opt_nonempty(account.as_deref(), "--account")?;
            let l = validate_range(*limit, 1, MAX_HOGS_LIMIT, "--limit")?;
            let mut params = json!({ "limit": l });
            if let Some(id) = acc {
                params["account_id"] = json!(id);
            }
            Ok(PreparedAction::Rpc(
                "storage.space_hogs",
                params,
                HumanFormat::SpaceHogs,
            ))
        }
        StorageAction::Evict {
            message_ids,
            dry_run,
            yes,
        } => {
            let ids = parse_message_ids(message_ids)?;
            let payload = StorageEvictCacheParams {
                message_ids: ids.clone(),
            };
            payload.validate()?;
            if *dry_run {
                let raw_ids: Vec<&str> = ids.iter().map(MessageId::as_str).collect();
                let preview = json!({
                    "dry_run": true,
                    "action": "storage.evict_message_cache",
                    "count": raw_ids.len(),
                    "message_ids": raw_ids,
                });
                let human = format!(
                    "Dry run: would evict cached bodies and attachments for {} message(s) (preserving metadata):\n  {}",
                    raw_ids.len(),
                    raw_ids.join(", ")
                );
                return Ok(PreparedAction::DryRun(preview, human));
            }
            require_yes(*yes, "storage evict (or pass --dry-run to preview)")?;
            let params = serde_json::to_value(payload)
                .map_err(|e| format!("serialize evict params: {e}"))?;
            Ok(PreparedAction::Rpc(
                "storage.evict_message_cache",
                params,
                HumanFormat::EvictCache,
            ))
        }
        StorageAction::Duplicates(dup) => prepare_duplicates(&dup.action),
        StorageAction::Prune {
            older_than_days,
            no_attachments,
            include_ai_cache,
        } => {
            let payload = if *no_attachments {
                if older_than_days.is_some() {
                    return Err(
                        "--no-attachments cannot be combined with --older-than-days".to_owned()
                    );
                }
                CachePruneRequest {
                    older_than_days: None,
                    include_ai_cache: (*include_ai_cache).then_some(true),
                    ai_cache_only: Some(true),
                }
            } else {
                CachePruneRequest {
                    older_than_days: *older_than_days,
                    include_ai_cache: (*include_ai_cache).then_some(true),
                    ai_cache_only: None,
                }
            };
            payload.validate()?;
            let params = serde_json::to_value(payload)
                .map_err(|e| format!("serialize prune params: {e}"))?;
            Ok(PreparedAction::Rpc(
                "storage.prune_cache",
                params,
                HumanFormat::PruneCache,
            ))
        }
        StorageAction::Vacuum => Ok(PreparedAction::Rpc(
            "storage.vacuum",
            json!({}),
            HumanFormat::Vacuum,
        )),
    }
}

fn prepare_duplicates(action: &DuplicatesAction) -> Result<PreparedAction, String> {
    match action {
        DuplicatesAction::Scan { account, limit } => {
            let acc = opt_nonempty(account.as_deref(), "--account")?;
            let l = validate_range(*limit, 1, MAX_DUPLICATES_LIMIT, "--limit")?;
            let mut params = json!({ "limit": l });
            if let Some(id) = acc {
                params["account_id"] = json!(id);
            }
            Ok(PreparedAction::Rpc(
                "storage.scan_duplicates",
                params,
                HumanFormat::ScanDuplicates,
            ))
        }
        DuplicatesAction::Cleanup {
            message_ids,
            dry_run,
            yes,
        } => {
            let ids = parse_message_ids(message_ids)?;
            if *dry_run {
                let raw_ids: Vec<&str> = ids.iter().map(MessageId::as_str).collect();
                let preview = json!({
                    "dry_run": true,
                    "action": "storage.cleanup_duplicates",
                    "count": raw_ids.len(),
                    "message_ids": raw_ids,
                });
                let human = format!(
                    "Dry run: would remove {} redundant duplicate message(s) (preserving at least one copy per group):\n  {}",
                    raw_ids.len(),
                    raw_ids.join(", ")
                );
                return Ok(PreparedAction::DryRun(preview, human));
            }
            require_yes(
                *yes,
                "storage duplicates cleanup (or pass --dry-run to preview)",
            )?;
            let params = serde_json::to_value(StorageCleanupDuplicatesParams { message_ids: ids })
                .map_err(|e| format!("serialize cleanup params: {e}"))?;
            Ok(PreparedAction::Rpc(
                "storage.cleanup_duplicates",
                params,
                HumanFormat::CleanupDuplicates,
            ))
        }
    }
}

fn prepare_outbox(opts: &OutboxCommandArgs) -> Result<PreparedAction, String> {
    match &opts.action {
        None => Ok(PreparedAction::Rpc(
            "outbox.list",
            json!({ "pending_only": opts.pending_only }),
            HumanFormat::OutboxList,
        )),
        Some(OutboxAction::List { pending_only }) => Ok(PreparedAction::Rpc(
            "outbox.list",
            json!({ "pending_only": opts.pending_only || *pending_only }),
            HumanFormat::OutboxList,
        )),
        Some(OutboxAction::Inspect { outbox_id }) => {
            if opts.pending_only {
                return Err("--pending-only is only valid when listing outbox items".to_owned());
            }
            let id = req_nonempty(outbox_id, "outbox_id")?;
            Ok(PreparedAction::Rpc(
                "outbox.get_request",
                json!({ "outbox_id": id }),
                HumanFormat::OutboxInspect,
            ))
        }
        Some(OutboxAction::Retry { outbox_id }) => {
            if opts.pending_only {
                return Err("--pending-only is only valid when listing outbox items".to_owned());
            }
            let id = req_nonempty(outbox_id, "outbox_id")?;
            Ok(PreparedAction::Rpc(
                "outbox.retry",
                json!({ "outbox_id": id }),
                HumanFormat::OutboxRetry,
            ))
        }
        Some(OutboxAction::Discard { outbox_id, yes }) => {
            if opts.pending_only {
                return Err("--pending-only is only valid when listing outbox items".to_owned());
            }
            let id = req_nonempty(outbox_id, "outbox_id")?;
            require_yes(*yes, "outbox discard")?;
            Ok(PreparedAction::Rpc(
                "outbox.discard",
                json!({ "outbox_id": id }),
                HumanFormat::OutboxDiscard,
            ))
        }
    }
}

async fn execute_and_render<W: Write, E: Write>(
    args: &CliArgs,
    prepared: Result<PreparedAction, String>,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let action = match prepared {
        Ok(v) => v,
        Err(msg) => return write_error(args.json, ExitCode::Usage as i32, &msg, out, err),
    };

    match action {
        PreparedAction::DryRun(json_val, human_text) => {
            if args.json {
                write_json(out, err, &json_val)
            } else {
                write_human(out, err, &human_text)
            }
        }
        PreparedAction::Rpc(method, params, human_fmt) => {
            let result = match call_rpc_ok(args, method, params).await {
                Ok(v) => v,
                Err((code, msg)) => return write_error(args.json, code, &msg, out, err),
            };
            if args.json {
                write_json(out, err, &result)
            } else {
                write_human(out, err, &human_fmt.render(&result))
            }
        }
    }
}

fn parse_message_ids(raw_ids: &[String]) -> Result<Vec<MessageId>, String> {
    if raw_ids.is_empty() {
        return Err("message_ids must not be empty".to_owned());
    }
    let mut ids = Vec::with_capacity(raw_ids.len());
    for raw in raw_ids {
        let trimmed = raw.trim();
        if trimmed.is_empty() {
            return Err("message_ids must not contain empty values".to_owned());
        }
        ids.push(MessageId::new(trimmed));
    }
    Ok(ids)
}

fn req_nonempty(raw: &str, name: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        Err(format!("{name} must not be empty"))
    } else {
        Ok(trimmed.to_owned())
    }
}

fn opt_nonempty(raw: Option<&str>, flag: &str) -> Result<Option<String>, String> {
    let Some(val) = raw else { return Ok(None) };
    let trimmed = val.trim();
    if trimmed.is_empty() {
        Err(format!("{flag} must not be empty when provided"))
    } else {
        Ok(Some(trimmed.to_owned()))
    }
}

fn validate_range(val: usize, min: usize, max: usize, flag: &str) -> Result<usize, String> {
    if val < min || val > max {
        Err(format!(
            "{flag} must be between {min} and {max} (got {val})"
        ))
    } else {
        Ok(val)
    }
}

fn require_yes(yes: bool, action_name: &str) -> Result<(), String> {
    if yes {
        Ok(())
    } else {
        Err(format!("{action_name} requires --yes to confirm"))
    }
}

fn write_json<W: Write, E: Write>(out: &mut W, err: &mut E, val: &Value) -> i32 {
    match serde_json::to_string_pretty(val) {
        Ok(s) => write_human(out, err, &s),
        Err(e) => write_error(
            true,
            ExitCode::RemoteError as i32,
            &format!("serialize json output: {e}"),
            out,
            err,
        ),
    }
}

fn write_human<W: Write, E: Write>(out: &mut W, err: &mut E, text: &str) -> i32 {
    if let Err(e) = writeln!(out, "{text}").and_then(|_| out.flush()) {
        let _ = writeln!(err, "error: failed writing output: {e}");
        return ExitCode::RemoteError as i32;
    }
    ExitCode::Ok as i32
}

fn write_error<W: Write, E: Write>(
    json_mode: bool,
    code: i32,
    msg: &str,
    out: &mut W,
    err: &mut E,
) -> i32 {
    if json_mode {
        let payload = json!({ "error": msg, "exit_code": code });
        if let Err(e) = writeln!(out, "{payload}").and_then(|_| out.flush()) {
            let _ = writeln!(err, "error: failed writing json error: {e}");
            return ExitCode::RemoteError as i32;
        }
        return code;
    }
    let _ = writeln!(err, "error: {msg}");
    code
}

pub const MAX_EVICT_BATCH: usize = STORAGE_EVICT_CACHE_MAX_IDS;
