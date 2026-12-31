use std::io::Write;

use clap::{Subcommand, ValueEnum};
use plume_core::{
    AiAskInboxResult, OfflineQueueSnapshot, ScreenerDecision, SubscriptionSenderSummary,
    SyncHealthReport, SyncHealthState,
};
use plume_protocol::{
    ScreenerDecideParams, ScreenerDecideResult, ScreenerListParams, ScreenerListPendingResult,
    SubscriptionArchiveSenderParams, SubscriptionArchiveSenderResult,
};
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};

use crate::commands::{CliArgs, ExitCode};
use crate::rpc_client::call_rpc_ok;

const MAX_LIST_LIMIT: usize = 50;
const MIN_ASK_WINDOW_HOURS: u32 = 1;
const MAX_ASK_WINDOW_HOURS: u32 = 8760;

/// Decision choices accepted by `plume screener decide --decision`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum)]
pub enum ScreenerCliDecision {
    Inbox,
    Feed,
    Block,
}

impl ScreenerCliDecision {
    pub fn to_screener_decision(self) -> ScreenerDecision {
        match self {
            Self::Inbox => ScreenerDecision::ApprovedPrimary,
            Self::Feed => ScreenerDecision::ApprovedFeed,
            Self::Block => ScreenerDecision::ScreenedOut,
        }
    }
}

/// Subcommands for `plume screener`.
#[derive(Debug, Clone, Subcommand)]
pub enum ScreenerAction {
    /// List pending first-time senders awaiting screening
    Pending {
        #[arg(long, default_value_t = 50)]
        limit: usize,
    },
    /// Record a screening decision for a first-time sender
    Decide {
        sender_addr: String,
        #[arg(long, value_enum)]
        decision: ScreenerCliDecision,
        #[arg(long)]
        display_name: Option<String>,
    },
}

/// Subcommands for `plume subscriptions`.
#[derive(Debug, Clone, Subcommand)]
pub enum SubscriptionsAction {
    /// List aggregated newsletter and promotional senders
    List {
        #[arg(long, default_value_t = 50)]
        limit: usize,
    },
    /// Archive all existing inbox messages from a subscription sender
    Archive { sender_addr: String },
}

/// Combined sync health and offline queue payload for `plume health`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CombinedHealthOutput {
    pub sync_health: SyncHealthReport,
    pub offline_queue: OfflineQueueSnapshot,
}

struct Io<'a, W, E> {
    out: &'a mut W,
    err: &'a mut E,
}

/// Optional scope filters for `plume ask`.
#[derive(Debug, Clone, Copy, Default)]
pub(crate) struct AskOptions<'a> {
    pub account: Option<&'a str>,
    pub window_hours: Option<u32>,
    pub lang: Option<&'a str>,
    pub from: Option<&'a str>,
    pub vip_only: bool,
    pub has_attachment: bool,
}

pub(crate) async fn run_ask(args: &CliArgs, question: &str, opts: AskOptions<'_>) -> i32 {
    run_ask_with_io(
        args,
        question,
        opts,
        &mut std::io::stdout(),
        &mut std::io::stderr(),
    )
    .await
}

pub(crate) async fn run_ask_with_io<W: Write, E: Write>(
    args: &CliArgs,
    question: &str,
    opts: AskOptions<'_>,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let mut io = Io { out, err };
    let Ok(question_trimmed) =
        require_non_empty(args, question, "question must not be empty", &mut io)
    else {
        return ExitCode::Usage as i32;
    };
    let account_id = match opts.account {
        Some(raw) => match require_non_empty(args, raw, "--account must not be empty", &mut io) {
            Ok(trimmed) => Some(trimmed.to_owned()),
            Err(code) => return code,
        },
        None => None,
    };
    let locale = match opts.lang {
        Some(raw) => match require_non_empty(args, raw, "--lang must not be empty", &mut io) {
            Ok(trimmed) => Some(trimmed.to_owned()),
            Err(code) => return code,
        },
        None => None,
    };
    let sender = match opts.from {
        Some(raw) => match require_non_empty(args, raw, "--from must not be empty", &mut io) {
            Ok(trimmed) => Some(trimmed.to_owned()),
            Err(code) => return code,
        },
        None => None,
    };

    let mut payload = Map::new();
    payload.insert(
        "question".to_owned(),
        Value::String(question_trimmed.to_owned()),
    );
    if let Some(acct) = account_id {
        payload.insert("account_id".to_owned(), Value::String(acct));
    }
    if let Some(loc) = locale {
        payload.insert("locale".to_owned(), Value::String(loc));
    }
    if let Some(hours) = opts.window_hours {
        payload.insert(
            "window_hours".to_owned(),
            json!(hours.clamp(MIN_ASK_WINDOW_HOURS, MAX_ASK_WINDOW_HOURS)),
        );
    }
    if let Some(from) = sender {
        payload.insert("sender".to_owned(), Value::String(from));
    }
    if opts.vip_only {
        payload.insert("vip_only".to_owned(), Value::Bool(true));
    }
    if opts.has_attachment {
        payload.insert("has_attachment".to_owned(), Value::Bool(true));
    }

    rpc_and_render::<AiAskInboxResult, _, _, _, _>(
        args,
        "ai.ask_inbox",
        Value::Object(payload),
        &mut io,
        "invalid ask_inbox response from daemon",
        format_ask_inbox_human,
    )
    .await
}

pub(crate) async fn run_screener(args: &CliArgs, action: &ScreenerAction) -> i32 {
    run_screener_with_io(args, action, &mut std::io::stdout(), &mut std::io::stderr()).await
}

pub(crate) async fn run_screener_with_io<W: Write, E: Write>(
    args: &CliArgs,
    action: &ScreenerAction,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let mut io = Io { out, err };
    match action {
        ScreenerAction::Pending { limit } => {
            let params = ScreenerListParams {
                limit: (*limit).clamp(1, MAX_LIST_LIMIT),
            };
            rpc_and_render::<ScreenerListPendingResult, _, _, _, _>(
                args,
                "screener.list_pending",
                params,
                &mut io,
                "invalid screener.list_pending response from daemon",
                format_screener_pending_human,
            )
            .await
        }
        ScreenerAction::Decide {
            sender_addr,
            decision,
            display_name,
        } => {
            let Ok(addr) =
                require_non_empty(args, sender_addr, "sender_addr must not be empty", &mut io)
            else {
                return ExitCode::Usage as i32;
            };
            let params = ScreenerDecideParams {
                sender_address: addr.to_owned(),
                display_name: display_name
                    .as_deref()
                    .map(str::trim)
                    .unwrap_or("")
                    .to_owned(),
                decision: decision.to_screener_decision(),
            };
            rpc_and_render::<ScreenerDecideResult, _, _, _, _>(
                args,
                "screener.decide",
                params,
                &mut io,
                "invalid screener.decide response from daemon",
                format_screener_decide_human,
            )
            .await
        }
    }
}

pub(crate) async fn run_subscriptions(args: &CliArgs, action: &SubscriptionsAction) -> i32 {
    run_subscriptions_with_io(args, action, &mut std::io::stdout(), &mut std::io::stderr()).await
}

pub(crate) async fn run_subscriptions_with_io<W: Write, E: Write>(
    args: &CliArgs,
    action: &SubscriptionsAction,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let mut io = Io { out, err };
    match action {
        SubscriptionsAction::List { limit } => {
            let val = match call_rpc_ok(args, "subscriptions.list", json!({})).await {
                Ok(v) => v,
                Err((code, msg)) => return write_cli_error(&mut io, args.json, code, &msg),
            };
            let mut items: Vec<SubscriptionSenderSummary> = match serde_json::from_value(val) {
                Ok(v) => v,
                Err(e) => {
                    return write_cli_error(
                        &mut io,
                        args.json,
                        ExitCode::RemoteError as i32,
                        &format!("invalid subscriptions.list response from daemon: {e}"),
                    );
                }
            };
            items.truncate((*limit).clamp(1, MAX_LIST_LIMIT));
            if args.json {
                let Ok(val) = serde_json::to_value(&items) else {
                    return write_cli_error(
                        &mut io,
                        true,
                        ExitCode::RemoteError as i32,
                        "serialize subscriptions output",
                    );
                };
                return write_json_value(&mut io, &val);
            }
            write_human_line(&mut io, &format_subscriptions_list_human(&items))
        }
        SubscriptionsAction::Archive { sender_addr } => {
            let Ok(addr) =
                require_non_empty(args, sender_addr, "sender_addr must not be empty", &mut io)
            else {
                return ExitCode::Usage as i32;
            };
            let params = SubscriptionArchiveSenderParams {
                sender_addr: addr.to_owned(),
            };
            rpc_and_render::<SubscriptionArchiveSenderResult, _, _, _, _>(
                args,
                "subscriptions.archive_sender",
                params,
                &mut io,
                "invalid subscriptions.archive_sender response from daemon",
                format_subscription_archive_human,
            )
            .await
        }
    }
}

pub(crate) async fn run_health(args: &CliArgs) -> i32 {
    run_health_with_io(args, &mut std::io::stdout(), &mut std::io::stderr()).await
}

pub(crate) async fn run_health_with_io<W: Write, E: Write>(
    args: &CliArgs,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let mut io = Io { out, err };
    let sync_val = match call_rpc_ok(args, "sync.health", json!({})).await {
        Ok(v) => v,
        Err((code, msg)) => return write_cli_error(&mut io, args.json, code, &msg),
    };
    let sync_health: SyncHealthReport = match serde_json::from_value(sync_val) {
        Ok(v) => v,
        Err(e) => {
            return write_cli_error(
                &mut io,
                args.json,
                ExitCode::RemoteError as i32,
                &format!("invalid sync.health response from daemon: {e}"),
            );
        }
    };

    let queue_val = match call_rpc_ok(args, "offline_queue.list", json!({})).await {
        Ok(v) => v,
        Err((code, msg)) => return write_cli_error(&mut io, args.json, code, &msg),
    };
    let offline_queue: OfflineQueueSnapshot = match serde_json::from_value(queue_val) {
        Ok(v) => v,
        Err(e) => {
            return write_cli_error(
                &mut io,
                args.json,
                ExitCode::RemoteError as i32,
                &format!("invalid offline_queue.list response from daemon: {e}"),
            );
        }
    };

    let combined = CombinedHealthOutput {
        sync_health,
        offline_queue,
    };
    if args.json {
        let Ok(val) = serde_json::to_value(&combined) else {
            return write_cli_error(
                &mut io,
                true,
                ExitCode::RemoteError as i32,
                "serialize health output",
            );
        };
        return write_json_value(&mut io, &val);
    }
    write_human_line(&mut io, &format_health_human(&combined))
}

/// Formats an `ai.ask_inbox` answer and citations for human-readable output.
pub fn format_ask_inbox_human(res: &AiAskInboxResult) -> String {
    let mut lines = vec![res.answer.clone()];
    if !res.citations.is_empty() {
        lines.push(String::new());
        lines.push("Citations:".to_owned());
        for c in &res.citations {
            lines.push(format!(
                "  - [{}] {} — {}",
                c.message_id.as_str(),
                c.sender_name,
                c.subject
            ));
        }
    }
    lines.push(format!(
        "(retrieved {} local email(s))",
        res.retrieved_count
    ));
    lines.join("\n")
}

/// Formats `screener.list_pending` candidates and summary counts for human-readable output.
pub fn format_screener_pending_human(res: &ScreenerListPendingResult) -> String {
    let mut lines = vec![format!(
        "Pending first-time senders: {} (inbox: {}, feed: {}, blocked: {})",
        res.summary.pending_count,
        res.summary.approved_primary_count,
        res.summary.approved_feed_count,
        res.summary.screened_out_count
    )];
    if res.candidates.is_empty() {
        lines.push("  No pending first-time senders.".to_owned());
        return lines.join("\n");
    }
    for c in &res.candidates {
        let label = if c.display_name.trim().is_empty() {
            c.sender_address.clone()
        } else {
            format!("{} <{}>", c.display_name.trim(), c.sender_address)
        };
        lines.push(format!(
            "  - {} [{}] — {} msg(s) | \"{}\"",
            label, c.domain, c.message_count, c.latest_subject
        ));
    }
    lines.join("\n")
}

/// Formats a `screener.decide` result for human-readable output.
pub fn format_screener_decide_human(res: &ScreenerDecideResult) -> String {
    let label = match res.record.decision {
        ScreenerDecision::ApprovedPrimary => "inbox",
        ScreenerDecision::ApprovedFeed => "feed",
        ScreenerDecision::ScreenedOut => "block",
    };
    format!(
        "Screener decision recorded: {} -> {} ({} message(s) affected)",
        res.record.sender_address, label, res.affected_messages
    )
}

/// Formats `subscriptions.list` entries for human-readable output.
pub fn format_subscriptions_list_human(items: &[SubscriptionSenderSummary]) -> String {
    if items.is_empty() {
        return "No subscription senders found.".to_owned();
    }
    let mut lines = vec![format!("Subscriptions ({}):", items.len())];
    for item in items {
        let display = match item.sender_name.as_deref().map(str::trim) {
            Some(name) if !name.is_empty() => format!("{name} <{}>", item.sender_addr),
            _ => item.sender_addr.clone(),
        };
        let mut tags = vec![item.category.as_str().to_owned()];
        if item.is_inactive {
            tags.push("inactive".to_owned());
        }
        if item.unsubscribed_at_ts.is_some() {
            tags.push("unsubscribed".to_owned());
        }
        lines.push(format!(
            "  - {} [{}] — {} msg(s) ({} unread, {}% read)",
            display,
            tags.join(", "),
            item.total_count,
            item.unread_count,
            item.read_rate_pct
        ));
    }
    lines.join("\n")
}

/// Formats a `subscriptions.archive_sender` result for human-readable output.
pub fn format_subscription_archive_human(res: &SubscriptionArchiveSenderResult) -> String {
    format!(
        "Archived {} message(s) from {}.",
        res.archived_count, res.sender_addr
    )
}

fn sync_state_label(state: SyncHealthState) -> &'static str {
    match state {
        SyncHealthState::Healthy => "healthy",
        SyncHealthState::Syncing => "syncing",
        SyncHealthState::Idle => "idle",
        SyncHealthState::Backoff => "backoff",
        SyncHealthState::Error => "error",
        SyncHealthState::Disabled => "disabled",
    }
}

/// Formats combined `sync.health` and `offline_queue.list` output as a concise human table.
pub fn format_health_human(health: &CombinedHealthOutput) -> String {
    let mut lines = vec!["Sync Health:".to_owned()];
    if health.sync_health.accounts.is_empty() {
        lines.push("  No accounts configured.".to_owned());
    } else {
        lines.push("  ACCOUNT | EMAIL | STATE | ERRORS | LAST ERROR".to_owned());
        for acct in &health.sync_health.accounts {
            let err_note = acct.last_error.as_deref().unwrap_or("-");
            lines.push(format!(
                "  {} | {} | {} | {} | {}",
                acct.account_id.as_str(),
                acct.email,
                sync_state_label(acct.state),
                acct.consecutive_errors,
                err_note
            ));
        }
    }

    let q = &health.offline_queue;
    lines.push(format!(
        "Offline Queue: {} total ({} pending, {} failed)",
        q.total_count, q.pending_count, q.failed_count
    ));
    if q.items.is_empty() {
        lines.push("  Offline queue is empty.".to_owned());
    } else {
        for item in &q.items {
            lines.push(format!(
                "  - [{}] {} ({}/{}) status={} attempts={}/{}",
                item.id,
                item.subject,
                item.account_id.as_str(),
                item.kind.as_str(),
                item.status.as_str(),
                item.attempts,
                item.max_attempts
            ));
        }
    }
    lines.join("\n")
}

fn require_non_empty<'a, W: Write, E: Write>(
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

async fn rpc_and_render<T, P, W, E, F>(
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
    let params_val = match serde_json::to_value(params) {
        Ok(v) => v,
        Err(e) => {
            return write_cli_error(
                io,
                args.json,
                ExitCode::RemoteError as i32,
                &format!("serialize {method} params: {e}"),
            );
        }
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

fn write_cli_error<W: Write, E: Write>(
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

fn write_json_value<W: Write, E: Write>(io: &mut Io<'_, W, E>, val: &Value) -> i32 {
    match crate::format_pretty_json(val) {
        Ok(s) => write_human_line(io, &s),
        Err(e) => write_cli_error(io, true, ExitCode::RemoteError as i32, &e),
    }
}

fn write_human_line<W: Write, E: Write>(io: &mut Io<'_, W, E>, text: &str) -> i32 {
    if let Err(e) = writeln!(io.out, "{text}") {
        let _ = writeln!(io.err, "error: write output: {e}");
        return ExitCode::RemoteError as i32;
    }
    ExitCode::Ok as i32
}
