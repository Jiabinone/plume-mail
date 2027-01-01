use crate::agent_cmds::{ScreenerAction, SubscriptionsAction};
use crate::attachments_cmd::AttachmentsCommandArgs;
use crate::audit::{AuditFormat, SecurityPolicyAction};
use crate::batch_and_drafts::{BatchCommandArgs, DraftsAction, resolve_target_timestamp};
use crate::contacts_cmd::ContactsCommandArgs;
use crate::hygiene_cmd::{OutboxCommandArgs, StorageCommandArgs};
use crate::otp_cmd::OtpCommandArgs;
use crate::scheduling_cmd::{OooCommandArgs, RecurringCommandArgs};
use crate::workflow_cmds::{LabelsAction, RulesAction};
use clap::{Parser, Subcommand, ValueEnum};
use plume_core::{
    AccountId, AliasId, EmailAddress, FolderPath, MessageFlagsUpdate, MessageId, OutboxId,
    SendRequest, SmartFolder,
};
use plume_protocol::{
    AccountIdParams, AiMessageParams, AttachmentDownloadParams, FollowUpSetParams,
    MessageFlagsParams, MessageIdParams, MessageMoveParams, MessageReadParams, MessageSearchParams,
    MessagesListParams, OutboxCancelParams, RpcRequest, SnoozeSetParams, TempAliasCreateParams,
    TempAliasIdParams,
};
use serde::Serialize;
use serde_json::{Value, json};
use std::path::PathBuf;

#[derive(Debug, Parser)]
pub struct CliArgs {
    /// Output machine-readable JSON
    #[arg(long, global = true)]
    pub json: bool,

    /// Unix socket path (local mode)
    #[arg(long, global = true, env = "PLUME_SOCKET")]
    pub socket: Option<PathBuf>,

    /// Remote HTTP base URL (e.g. http://127.0.0.1:7878)
    #[arg(long, global = true, env = "PLUME_URL")]
    pub url: Option<String>,

    /// Bearer token file for remote HTTP mode
    #[arg(long, global = true, env = "PLUME_TOKEN_FILE")]
    pub token_file: Option<PathBuf>,

    #[command(subcommand)]
    pub command: CliCommand,
}

#[derive(Debug, Subcommand)]
pub enum CliCommand {
    /// Ping the running Plume daemon
    Ping,
    /// Show daemon status and smart folder counts
    Status,
    /// Gracefully stop the running daemon
    Shutdown,
    /// List configured accounts
    Accounts,
    /// List folders (optionally for one account)
    Folders {
        #[arg(long)]
        account: Option<String>,
    },
    /// List messages from unified inbox, smart view, or specific folder
    List {
        #[arg(long)]
        account: Option<String>,
        #[arg(long)]
        folder: Option<String>,
        #[arg(long)]
        smart: Option<String>,
        #[arg(long)]
        unread: bool,
        #[arg(long, default_value_t = 30)]
        limit: usize,
    },
    /// Read a message by ID
    Read {
        message_id: String,
        #[arg(long)]
        allow_remote: bool,
    },
    /// Search messages locally (FTS5) or remotely
    Search {
        query: String,
        #[arg(long)]
        account: Option<String>,
        #[arg(long)]
        remote: bool,
        #[arg(long, default_value_t = 25)]
        limit: usize,
    },
    /// Download an attachment part to disk
    Download {
        message_id: String,
        #[arg(long)]
        part: String,
        #[arg(short, long, default_value = ".")]
        out: PathBuf,
    },
    /// Enqueue an email via the idempotent Outbox (supports Undo Send & Scheduled Send)
    Send {
        #[arg(long)]
        account: String,
        #[arg(long)]
        idempotency_key: Option<String>,
        #[arg(long, required = true)]
        to: Vec<String>,
        #[arg(long)]
        subject: String,
        #[arg(long)]
        body: String,
        #[arg(long)]
        undo_secs: Option<u64>,
        #[arg(long)]
        send_at_ts: Option<i64>,
    },
    /// Cancel an outgoing email still in UndoWindow or Scheduled state
    CancelSend { outbox_id: String },
    /// List, inspect, retry, or discard outbox queue items
    Outbox(OutboxCommandArgs),
    /// Update read/starred flags
    Flag {
        message_id: String,
        #[arg(long)]
        read: Option<bool>,
        #[arg(long)]
        starred: Option<bool>,
    },
    /// Move message to another folder
    Move {
        message_id: String,
        #[arg(long)]
        to: String,
    },
    /// Delete a message
    Delete { message_id: String },
    /// Snooze a message until a future time or unix timestamp (or cancel with --cancel)
    Snooze {
        message_id: String,
        #[arg(long)]
        until_ts: Option<i64>,
        /// Relative duration (e.g. 30m, 2h, 1h30m, 3d, 1w)
        #[arg(long = "in")]
        in_spec: Option<String>,
        /// Natural or RFC 3339 target time (e.g. tonight, tomorrow 9am, 2026-05-01T09:00:00Z)
        #[arg(long)]
        until: Option<String>,
        #[arg(long)]
        cancel: bool,
    },
    /// Set or dismiss a follow-up reminder
    Followup {
        message_id: String,
        #[arg(long)]
        at_ts: Option<i64>,
        /// Relative duration (e.g. 30m, 2h, 1h30m, 3d, 1w)
        #[arg(long = "in")]
        in_spec: Option<String>,
        /// Natural or RFC 3339 reminder time (e.g. tomorrow, next week, 2026-05-01T09:00:00Z)
        #[arg(long)]
        at: Option<String>,
        #[arg(long)]
        dismiss: bool,
    },
    /// List, extract, copy, or wait for verification codes (OTPs)
    Otp(OtpCommandArgs),
    /// Manage temporary disposable email aliases
    Tempmail {
        #[command(subcommand)]
        action: TempMailAction,
    },
    /// Run AI assistant on a message
    Ai {
        #[command(subcommand)]
        action: AiAction,
    },
    /// Trigger immediate sync for an account
    Sync {
        #[arg(long)]
        account: String,
    },
    /// Stream real-time daemon events as NDJSON
    Watch {
        /// Filter by event type (repeatable or comma-separated, e.g. new_message,otp_detected)
        #[arg(long)]
        event: Vec<String>,
        /// Filter by account ID
        #[arg(long)]
        account: Option<String>,
        /// Filter by sender address or display name (case-insensitive substring)
        #[arg(long)]
        from: Option<String>,
        /// Filter by subject, snippet, OTP code, or payload text (case-insensitive substring)
        #[arg(long)]
        contains: Option<String>,
        /// Exit with status 0 after matching the first event (equivalent to --limit 1)
        #[arg(long)]
        once: bool,
        /// Exit with status 0 after matching N events
        #[arg(long)]
        limit: Option<usize>,
        /// Maximum seconds to wait before exiting with status 124
        #[arg(long)]
        timeout_secs: Option<u64>,
        /// Local shell command to run for each matched event (event JSON piped to stdin)
        #[arg(long)]
        exec: Option<String>,
        /// Timeout in seconds for each --exec hook invocation
        #[arg(long, default_value_t = 15)]
        exec_timeout_secs: u64,
        /// Suppress printing matched events to stdout
        #[arg(long)]
        quiet: bool,
    },
    /// OAuth2 headless authorization helper
    Auth {
        #[arg(long)]
        provider: String,
        #[arg(long)]
        client_id: String,
        #[arg(long)]
        token_file: PathBuf,
        #[arg(long, default_value = "127.0.0.1:8765")]
        listen: String,
    },
    /// Batch-export messages to RFC 4155 MBOX, RFC 5322 EML, or Markdown notes
    Export {
        #[arg(long, value_enum)]
        format: ExportFormat,
        #[arg(long)]
        output: Option<PathBuf>,
        #[arg(long)]
        output_dir: Option<PathBuf>,
        #[arg(long)]
        account: Option<String>,
        #[arg(long)]
        folder: Option<String>,
        #[arg(long)]
        smart: Option<String>,
        #[arg(long)]
        query: Option<String>,
        #[arg(long)]
        unread: bool,
        #[arg(long)]
        limit: Option<usize>,
        /// Group messages sharing a thread_id into chronological thread notes (--format markdown)
        #[arg(long)]
        group_threads: bool,
        /// Strip trailing quoted reply chains from exported notes (--format markdown)
        #[arg(long)]
        strip_quotes: bool,
    },
    /// Inspect and validate local MBOX/EML archives offline
    Archive {
        #[command(subcommand)]
        action: ArchiveAction,
    },
    /// Export vault-safe productivity configuration (rules, views, labels, templates, sender prefs, trusted senders)
    Backup {
        #[arg(long)]
        output: PathBuf,
    },
    /// Restore productivity configuration from a SHA-256-verified backup bundle
    Restore {
        #[arg(long)]
        input: PathBuf,
        #[arg(long)]
        dry_run: bool,
    },
    /// Run native MCP (Model Context Protocol) JSON-RPC 2.0 stdio server for AI agents
    Mcp {
        /// Enable Tier 1 triage tools (flag, move, snooze, follow-up)
        #[arg(long)]
        allow_triage: bool,
        /// Enable Tier 2 send tool (requires idempotency_key and undo_secs >= 5)
        #[arg(long)]
        allow_send: bool,
        /// Maximum body characters returned by plume_read_message
        #[arg(long, default_value_t = 8000)]
        max_body_chars: usize,
        /// Print ready-to-paste mcpServers JSON configuration and exit
        #[arg(long, value_enum)]
        print_config: Option<McpClientTarget>,
    },
    /// Run full-stack environment, permission, daemon, sync, and storage diagnostics
    Doctor {
        /// Treat warnings as non-zero exit code (exit 2 on warn, 1 on fail)
        #[arg(long)]
        strict: bool,
        /// Override local Plume data directory (defaults to PLUME_HOME or ~/.plume)
        #[arg(long)]
        data_dir: Option<PathBuf>,
    },
    /// Show the full chronological message thread containing a message
    Thread { message_id: String },
    /// Manage custom color labels and message label assignments
    Labels {
        #[command(subcommand)]
        action: LabelsAction,
    },
    /// List and retroactively run smart mail rules
    Rules {
        #[command(subcommand)]
        action: RulesAction,
    },
    /// Show local inbox activity, triage, and top sender insights
    Insights {
        /// Lookback window in days (1..=365; daemon maps to 7, 30, or 90)
        #[arg(long, default_value_t = 30)]
        days: u32,
        /// Optional account ID filter
        #[arg(long)]
        account: Option<String>,
    },
    /// List or safely save email drafts without sending
    Drafts {
        #[command(subcommand)]
        action: DraftsAction,
    },
    /// Safely preview and execute batch triage actions on messages
    Batch(BatchCommandArgs),
    /// Ask a natural-language question over the local mailbox using FTS5 RAG
    Ask {
        question: String,
        #[arg(long)]
        account: Option<String>,
        #[arg(long)]
        window_hours: Option<u32>,
        #[arg(long)]
        lang: Option<String>,
        #[arg(long)]
        from: Option<String>,
        #[arg(long)]
        vip: bool,
        #[arg(long)]
        has_attachment: bool,
    },
    /// Screen first-time senders (list pending or record a decision)
    Screener {
        #[command(subcommand)]
        action: ScreenerAction,
    },
    /// Inspect and manage newsletter/promotional subscriptions
    Subscriptions {
        #[command(subcommand)]
        action: SubscriptionsAction,
    },
    /// Show per-account sync health and offline mutation queue summary
    Health,
    /// Generate a local inbox security, phishing & tracker privacy audit report
    Audit {
        /// Optional account ID filter
        #[arg(long)]
        account: Option<String>,
        /// Maximum recent unified inbox messages to scan (1..=500)
        #[arg(long, default_value_t = 100)]
        limit: usize,
        /// Maximum top tracker hosts to include in the report (1..=50)
        #[arg(long, default_value_t = 8)]
        top_trackers: usize,
        /// Human-readable output format when --json is not set
        #[arg(long, value_enum, default_value_t = AuditFormat::Text)]
        format: AuditFormat,
        /// Exit with non-zero status code when high-risk findings are detected
        #[arg(long)]
        fail_on_high: bool,
    },
    /// Manage local domain trust policies (trusted, suspicious, blocked)
    Security {
        #[command(subcommand)]
        action: SecurityPolicyAction,
    },
    /// Manage contacts, VIP senders, sender preferences, and relationship dossiers
    Contacts(ContactsCommandArgs),
    /// List, safely download, and export receipt/invoice expense ledgers from attachments
    Attachments(AttachmentsCommandArgs),
    /// Manage recurring scheduled emails
    Recurring(RecurringCommandArgs),
    /// Manage per-account out-of-office auto-replies and cooldown logs
    Ooo(OooCommandArgs),
    /// Inspect space hogs, evict cache, clean duplicates, prune cache, and vacuum storage
    Storage(StorageCommandArgs),
    /// List muted conversation threads
    Muted,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum)]
pub enum McpClientTarget {
    Claude,
    Cursor,
    Generic,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum)]
pub enum ExportFormat {
    Mbox,
    Eml,
    #[value(alias = "md")]
    Markdown,
}

#[derive(Debug, Subcommand)]
pub enum ArchiveAction {
    /// Inspect a local .mbox file, .eml file, or .eml directory offline
    Inspect { path: PathBuf },
}

#[derive(Debug, Subcommand)]
pub enum TempMailAction {
    List,
    Create {
        #[arg(long)]
        domain: Option<String>,
        #[arg(long)]
        prefix: Option<String>,
        #[arg(long)]
        note: Option<String>,
        #[arg(long, default_value_t = 3600)]
        ttl_secs: u64,
    },
    Delete {
        alias_id: String,
    },
    Messages {
        alias_id: String,
    },
}

#[derive(Debug, Subcommand)]
pub enum AiAction {
    Summarize {
        message_id: String,
    },
    Translate {
        message_id: String,
        #[arg(long, default_value = "zh-CN")]
        lang: String,
    },
    Todos {
        message_id: String,
    },
    Reply {
        message_id: String,
        #[arg(long)]
        instruction: Option<String>,
    },
}

pub enum ExitCode {
    Ok = 0,
    Usage = 2,
    Auth = 4,
    NotFound = 5,
    DaemonUnreachable = 6,
    RemoteError = 7,
    Timeout = 124,
}

pub(crate) fn rpc_req<T: Serialize>(method: &str, params: T) -> Result<RpcRequest, String> {
    let val =
        serde_json::to_value(params).map_err(|e| format!("serialize {method} params: {e}"))?;
    Ok(RpcRequest::new(method, val))
}

pub(crate) fn build_rpc_request(cmd: &CliCommand) -> Result<RpcRequest, String> {
    build_rpc_request_with_now(cmd, time::OffsetDateTime::now_utc().unix_timestamp())
}

pub(crate) fn build_rpc_request_with_now(
    cmd: &CliCommand,
    now_ts: i64,
) -> Result<RpcRequest, String> {
    Ok(match cmd {
        CliCommand::Ping => RpcRequest::new("ping", json!({})),
        CliCommand::Status => RpcRequest::new("status", json!({})),
        CliCommand::Shutdown => RpcRequest::new("shutdown", json!({})),
        CliCommand::Accounts => RpcRequest::new("accounts.list", json!({})),
        CliCommand::Folders { account } => {
            RpcRequest::new("folders.list", json!({ "account_id": account }))
        }
        CliCommand::List {
            account,
            folder,
            smart,
            unread,
            limit,
        } => {
            let smart_folder = match smart.as_deref() {
                Some(s) => Some(
                    serde_json::from_value::<SmartFolder>(Value::String(s.to_owned()))
                        .map_err(|_| format!("invalid smart folder '{s}'"))?,
                ),
                None if account.is_none() && folder.is_none() => Some(SmartFolder::UnifiedInbox),
                None => None,
            };
            let params = MessagesListParams {
                smart_folder,
                account_id: account.as_deref().map(AccountId::new),
                folder: folder.as_deref().map(FolderPath::new),
                unread_only: *unread,
                sender: None,
                category_filter: None,
                label_id: None,
                limit: *limit,
                offset: 0,
            };
            rpc_req("messages.list", params)?
        }
        CliCommand::Read {
            message_id,
            allow_remote,
        } => rpc_req(
            "messages.read",
            MessageReadParams {
                message_id: MessageId::new(message_id),
                allow_remote: *allow_remote,
            },
        )?,
        CliCommand::Search {
            query,
            account,
            remote,
            limit,
        } => rpc_req(
            "messages.search",
            MessageSearchParams {
                query: query.clone(),
                account_id: account.as_deref().map(AccountId::new),
                folder: None,
                remote: *remote,
                limit: *limit,
            },
        )?,
        CliCommand::Download {
            message_id, part, ..
        } => rpc_req(
            "attachments.download",
            AttachmentDownloadParams {
                message_id: MessageId::new(message_id),
                part_id: part.clone(),
            },
        )?,
        CliCommand::Send {
            account,
            idempotency_key,
            to,
            subject,
            body,
            undo_secs,
            send_at_ts,
        } => {
            let req = SendRequest {
                account_id: AccountId::new(account),
                idempotency_key: idempotency_key
                    .clone()
                    .unwrap_or_else(|| uuid::Uuid::new_v4().to_string()),
                to: to.iter().map(|a| EmailAddress::new(None, a)).collect(),
                cc: vec![],
                bcc: vec![],
                subject: subject.clone(),
                text_body: body.clone(),
                html_body: None,
                in_reply_to: None,
                references: vec![],
                attachments: vec![],
                undo_window_secs: *undo_secs,
                send_at_ts: *send_at_ts,
                follow_up_after_secs: None,
                draft_uid: None,
                auto_submitted: None,
            };
            rpc_req("send.enqueue", req)?
        }
        CliCommand::CancelSend { outbox_id } => rpc_req(
            "send.cancel",
            OutboxCancelParams {
                outbox_id: OutboxId::new(outbox_id),
            },
        )?,
        CliCommand::Flag {
            message_id,
            read,
            starred,
        } => rpc_req(
            "messages.set_flags",
            MessageFlagsParams {
                message_id: MessageId::new(message_id),
                flags: MessageFlagsUpdate {
                    read: *read,
                    starred: *starred,
                    needs_reply: None,
                    pinned: None,
                },
            },
        )?,
        CliCommand::Move { message_id, to } => rpc_req(
            "messages.move",
            MessageMoveParams {
                message_id: MessageId::new(message_id),
                to_folder: FolderPath::new(to),
            },
        )?,
        CliCommand::Delete { message_id } => rpc_req(
            "messages.delete",
            MessageIdParams {
                message_id: MessageId::new(message_id),
            },
        )?,
        CliCommand::Snooze {
            message_id,
            until_ts,
            in_spec,
            until,
            cancel,
        } => {
            if *cancel {
                if until_ts.is_some() || in_spec.is_some() || until.is_some() {
                    return Err(
                        "cannot combine --cancel with --until-ts, --in, or --until".to_owned()
                    );
                }
                rpc_req(
                    "snooze.cancel",
                    MessageIdParams {
                        message_id: MessageId::new(message_id),
                    },
                )?
            } else {
                let ts = resolve_target_timestamp(
                    *until_ts,
                    in_spec.as_deref(),
                    until.as_deref(),
                    now_ts,
                )?;
                rpc_req(
                    "snooze.set",
                    SnoozeSetParams {
                        message_id: MessageId::new(message_id),
                        until_ts: ts,
                    },
                )?
            }
        }
        CliCommand::Followup {
            message_id,
            at_ts,
            in_spec,
            at,
            dismiss,
        } => {
            if *dismiss {
                if at_ts.is_some() || in_spec.is_some() || at.is_some() {
                    return Err("cannot combine --dismiss with --at-ts, --in, or --at".to_owned());
                }
                rpc_req(
                    "followup.dismiss",
                    MessageIdParams {
                        message_id: MessageId::new(message_id),
                    },
                )?
            } else {
                let ts =
                    resolve_target_timestamp(*at_ts, in_spec.as_deref(), at.as_deref(), now_ts)?;
                rpc_req(
                    "followup.set",
                    FollowUpSetParams {
                        message_id: MessageId::new(message_id),
                        remind_at_ts: ts,
                    },
                )?
            }
        }
        CliCommand::Tempmail { action } => match action {
            TempMailAction::List => RpcRequest::new("tempmail.list", json!({})),
            TempMailAction::Create {
                domain,
                prefix,
                note,
                ttl_secs,
            } => rpc_req(
                "tempmail.create",
                TempAliasCreateParams {
                    domain: domain.clone(),
                    prefix: prefix.clone(),
                    note: note.clone(),
                    ttl_secs: *ttl_secs,
                },
            )?,
            TempMailAction::Delete { alias_id } => rpc_req(
                "tempmail.delete",
                TempAliasIdParams {
                    alias_id: AliasId::new(alias_id),
                },
            )?,
            TempMailAction::Messages { alias_id } => rpc_req(
                "tempmail.messages",
                TempAliasIdParams {
                    alias_id: AliasId::new(alias_id),
                },
            )?,
        },
        CliCommand::Ai { action } => match action {
            AiAction::Summarize { message_id } => rpc_req(
                "ai.summarize",
                AiMessageParams {
                    message_id: MessageId::new(message_id),
                    target_language: None,
                    output_language: None,
                    instruction: None,
                },
            )?,
            AiAction::Translate { message_id, lang } => rpc_req(
                "ai.translate",
                AiMessageParams {
                    message_id: MessageId::new(message_id),
                    target_language: Some(lang.clone()),
                    output_language: None,
                    instruction: None,
                },
            )?,
            AiAction::Todos { message_id } => rpc_req(
                "ai.extract_todos",
                AiMessageParams {
                    message_id: MessageId::new(message_id),
                    target_language: None,
                    output_language: None,
                    instruction: None,
                },
            )?,
            AiAction::Reply {
                message_id,
                instruction,
            } => rpc_req(
                "ai.draft_reply",
                AiMessageParams {
                    message_id: MessageId::new(message_id),
                    target_language: None,
                    output_language: None,
                    instruction: instruction.clone(),
                },
            )?,
        },
        CliCommand::Sync { account } => rpc_req(
            "accounts.sync_now",
            AccountIdParams {
                account_id: AccountId::new(account),
            },
        )?,
        CliCommand::Watch { .. }
        | CliCommand::Otp(_)
        | CliCommand::Auth { .. }
        | CliCommand::Export { .. }
        | CliCommand::Archive { .. }
        | CliCommand::Backup { .. }
        | CliCommand::Restore { .. }
        | CliCommand::Mcp { .. }
        | CliCommand::Doctor { .. }
        | CliCommand::Thread { .. }
        | CliCommand::Labels { .. }
        | CliCommand::Rules { .. }
        | CliCommand::Insights { .. }
        | CliCommand::Drafts { .. }
        | CliCommand::Batch(_)
        | CliCommand::Ask { .. }
        | CliCommand::Screener { .. }
        | CliCommand::Subscriptions { .. }
        | CliCommand::Health
        | CliCommand::Audit { .. }
        | CliCommand::Security { .. }
        | CliCommand::Contacts(_)
        | CliCommand::Attachments(_)
        | CliCommand::Recurring(_)
        | CliCommand::Ooo(_)
        | CliCommand::Outbox(_)
        | CliCommand::Storage(_)
        | CliCommand::Muted => unreachable!(),
    })
}
