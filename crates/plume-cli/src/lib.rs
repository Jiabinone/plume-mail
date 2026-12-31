#![forbid(unsafe_code)]

pub mod archive;
pub mod backup;

use clap::{Parser, Subcommand, ValueEnum};
use plume_core::{
    AccountId, AliasId, DomainTrustPolicy, EmailAddress, FolderPath, MailLabel, MailRule,
    MessageDetail, MessageFlagsUpdate, MessageId, MessageSummary, OutboxId, ReplyTemplate,
    SavedSearch, SendRequest, SenderPreference, SmartFolder,
};
use plume_protocol::{
    AccountIdParams, AiMessageParams, AttachmentDownloadParams, FollowUpSetParams,
    LabelUpsertParams, MessageFlagsParams, MessageIdParams, MessageMoveParams, MessageReadParams,
    MessageSearchParams, MessagesListParams, OutboxCancelParams, OutboxListParams,
    ReplyTemplateUpsertParams, RpcRequest, RpcResponse, RuleUpsertParams, SavedSearchUpsertParams,
    SecurityUpsertPolicyParams, SenderPrefUpsertParams, SnoozeSetParams, TempAliasCreateParams,
    TempAliasIdParams, TrustSenderParams,
};
use serde::Serialize;
use serde_json::{Value, json};
use std::path::PathBuf;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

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
    /// List outbox queue items
    Outbox {
        #[arg(long)]
        pending_only: bool,
    },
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
    /// Snooze a message until a future unix timestamp (or cancel with --cancel)
    Snooze {
        message_id: String,
        #[arg(long)]
        until_ts: Option<i64>,
        #[arg(long)]
        cancel: bool,
    },
    /// Set or dismiss a follow-up reminder
    Followup {
        message_id: String,
        #[arg(long)]
        at_ts: Option<i64>,
        #[arg(long)]
        dismiss: bool,
    },
    /// List recently extracted verification codes (OTPs)
    Otp,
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
    Watch,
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
    /// Batch-export messages to RFC 4155 MBOX or RFC 5322 EML directory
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
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum)]
pub enum ExportFormat {
    Mbox,
    Eml,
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
}

fn default_socket_path() -> PathBuf {
    if let Ok(custom) = std::env::var("PLUME_HOME")
        && !custom.trim().is_empty()
    {
        return PathBuf::from(custom).join("plume.sock");
    }
    if let Ok(home) = std::env::var("HOME") {
        return PathBuf::from(home).join(".plume").join("plume.sock");
    }
    PathBuf::from(".plume/plume.sock")
}

pub async fn run_cli(args: CliArgs) -> i32 {
    match &args.command {
        CliCommand::Auth {
            provider,
            client_id,
            token_file,
            listen,
        } => return run_oauth_authorize(provider, client_id, token_file, listen).await,
        CliCommand::Watch => return run_watch(&args).await,
        CliCommand::Archive { action } => return run_archive(args.json, action),
        CliCommand::Export {
            format,
            output,
            output_dir,
            account,
            folder,
            smart,
            query,
            unread,
            limit,
        } => {
            return run_export(
                &args,
                *format,
                output.as_ref(),
                output_dir.as_ref(),
                account.as_deref(),
                folder.as_deref(),
                smart.as_deref(),
                query.as_deref(),
                *unread,
                *limit,
            )
            .await;
        }
        CliCommand::Backup { output } => return run_backup(&args, output).await,
        CliCommand::Restore { input, dry_run } => {
            return run_restore(&args, input, *dry_run).await;
        }
        _ => {}
    }

    let req = match build_rpc_request(&args.command) {
        Ok(r) => r,
        Err(msg) => {
            eprintln!("error: {msg}");
            return ExitCode::Usage as i32;
        }
    };

    let resp = match send_rpc(&args, &req).await {
        Ok(r) => r,
        Err((code, msg)) => {
            if args.json {
                println!("{}", json!({ "error": msg, "exit_code": code }));
            } else {
                eprintln!("error: {msg}");
            }
            return code;
        }
    };

    if let Some(err) = resp.error {
        if args.json {
            match format_pretty_json(&err) {
                Ok(s) => println!("{s}"),
                Err(e) => eprintln!("rpc error ({}): {} ({e})", err.code, err.message),
            }
        } else {
            eprintln!("rpc error ({}): {}", err.code, err.message);
        }
        return match err.code {
            plume_protocol::ERR_AUTH => ExitCode::Auth as i32,
            plume_protocol::ERR_NOT_FOUND => ExitCode::NotFound as i32,
            _ => ExitCode::RemoteError as i32,
        };
    }

    let result = resp.result.unwrap_or(Value::Null);

    // Special handling for `download` command: write decoded attachment bytes to disk.
    if let CliCommand::Download { out, .. } = &args.command
        && let Ok(dl) =
            serde_json::from_value::<plume_protocol::AttachmentDownloadResult>(result.clone())
    {
        use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
        if let Ok(bytes) = B64.decode(&dl.data_base64) {
            let target = if out.is_dir() {
                out.join(&dl.filename)
            } else {
                out.clone()
            };
            if let Err(e) = std::fs::write(&target, &bytes) {
                eprintln!("failed writing {}: {e}", target.display());
                return ExitCode::RemoteError as i32;
            }
            if args.json {
                println!(
                    "{}",
                    json!({ "saved_to": target.display().to_string(), "filename": dl.filename, "size_bytes": dl.size_bytes })
                );
            } else {
                println!("Saved {} ({} bytes)", target.display(), dl.size_bytes);
            }
            return ExitCode::Ok as i32;
        }
    }

    if args.json {
        match format_pretty_json(&result) {
            Ok(s) => println!("{s}"),
            Err(e) => return emit_cli_error(true, ExitCode::RemoteError as i32, &e),
        }
    } else {
        print_human(&args.command, &result);
    }
    ExitCode::Ok as i32
}

fn format_pretty_json<T: Serialize>(val: &T) -> Result<String, String> {
    serde_json::to_string_pretty(val).map_err(|e| format!("serialize json output: {e}"))
}

fn rpc_req<T: Serialize>(method: &str, params: T) -> Result<RpcRequest, String> {
    let val =
        serde_json::to_value(params).map_err(|e| format!("serialize {method} params: {e}"))?;
    Ok(RpcRequest::new(method, val))
}

fn build_rpc_request(cmd: &CliCommand) -> Result<RpcRequest, String> {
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
            };
            rpc_req("send.enqueue", req)?
        }
        CliCommand::CancelSend { outbox_id } => rpc_req(
            "send.cancel",
            OutboxCancelParams {
                outbox_id: OutboxId::new(outbox_id),
            },
        )?,
        CliCommand::Outbox { pending_only } => rpc_req(
            "outbox.list",
            OutboxListParams {
                pending_only: *pending_only,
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
            cancel,
        } => {
            if *cancel {
                rpc_req(
                    "snooze.cancel",
                    MessageIdParams {
                        message_id: MessageId::new(message_id),
                    },
                )?
            } else {
                let ts = until_ts.ok_or_else(|| "provide --until-ts or --cancel".to_owned())?;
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
            dismiss,
        } => {
            if *dismiss {
                rpc_req(
                    "followup.dismiss",
                    MessageIdParams {
                        message_id: MessageId::new(message_id),
                    },
                )?
            } else {
                let ts = at_ts.ok_or_else(|| "provide --at-ts or --dismiss".to_owned())?;
                rpc_req(
                    "followup.set",
                    FollowUpSetParams {
                        message_id: MessageId::new(message_id),
                        remind_at_ts: ts,
                    },
                )?
            }
        }
        CliCommand::Otp => RpcRequest::new("otp.list", json!({})),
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
        CliCommand::Watch
        | CliCommand::Auth { .. }
        | CliCommand::Export { .. }
        | CliCommand::Archive { .. }
        | CliCommand::Backup { .. }
        | CliCommand::Restore { .. } => unreachable!(),
    })
}

fn emit_cli_error(json_mode: bool, code: i32, msg: &str) -> i32 {
    if json_mode {
        println!("{}", json!({ "error": msg, "exit_code": code }));
    } else {
        eprintln!("error: {msg}");
    }
    code
}

fn emit_cli_output<T: Serialize>(json_mode: bool, val: &T, human_fn: impl FnOnce(&T)) -> i32 {
    if json_mode {
        match format_pretty_json(val) {
            Ok(s) => println!("{s}"),
            Err(e) => return emit_cli_error(true, ExitCode::RemoteError as i32, &e),
        }
    } else {
        human_fn(val);
    }
    ExitCode::Ok as i32
}

async fn call_rpc_ok(args: &CliArgs, method: &str, params: Value) -> Result<Value, (i32, String)> {
    let req = RpcRequest::new(method, params);
    let resp = send_rpc(args, &req).await?;
    if let Some(err) = resp.error {
        let code = match err.code {
            plume_protocol::ERR_AUTH => ExitCode::Auth as i32,
            plume_protocol::ERR_NOT_FOUND => ExitCode::NotFound as i32,
            _ => ExitCode::RemoteError as i32,
        };
        return Err((code, format!("rpc error ({}): {}", err.code, err.message)));
    }
    Ok(resp.result.unwrap_or(Value::Null))
}

fn run_archive(json_mode: bool, action: &ArchiveAction) -> i32 {
    match action {
        ArchiveAction::Inspect { path } => match archive::inspect_archive(path) {
            Ok(report) => emit_cli_output(json_mode, &report, archive::print_inspect_human),
            Err(msg) => {
                let code = if !path.exists() {
                    ExitCode::NotFound as i32
                } else {
                    ExitCode::RemoteError as i32
                };
                emit_cli_error(json_mode, code, &msg)
            }
        },
    }
}

#[allow(clippy::too_many_arguments)]
async fn run_export(
    args: &CliArgs,
    format: ExportFormat,
    output: Option<&PathBuf>,
    output_dir: Option<&PathBuf>,
    account: Option<&str>,
    folder: Option<&str>,
    smart: Option<&str>,
    query: Option<&str>,
    unread: bool,
    limit: Option<usize>,
) -> i32 {
    if output.is_some() && output_dir.is_some() {
        return emit_cli_error(
            args.json,
            ExitCode::Usage as i32,
            "cannot specify both --output and --output-dir",
        );
    }
    if matches!(format, ExportFormat::Mbox) && output_dir.is_some() {
        return emit_cli_error(
            args.json,
            ExitCode::Usage as i32,
            "--output-dir cannot be used with --format mbox; use --output <file.mbox>",
        );
    }
    if query.is_some() && smart.is_some() {
        return emit_cli_error(
            args.json,
            ExitCode::Usage as i32,
            "cannot specify both --query and --smart",
        );
    }
    if let Some(q) = query
        && q.trim().is_empty()
    {
        return emit_cli_error(
            args.json,
            ExitCode::Usage as i32,
            "--query must not be empty",
        );
    }

    let target = match format {
        ExportFormat::Mbox => match output {
            Some(p) => p.clone(),
            None => {
                return emit_cli_error(
                    args.json,
                    ExitCode::Usage as i32,
                    "--format mbox requires --output <file.mbox>",
                );
            }
        },
        ExportFormat::Eml => match output_dir.or(output) {
            Some(p) => p.clone(),
            None => {
                return emit_cli_error(
                    args.json,
                    ExitCode::Usage as i32,
                    "--format eml requires --output-dir <dir>",
                );
            }
        },
    };

    let summaries =
        match fetch_export_summaries(args, account, folder, smart, query, unread, limit).await {
            Ok(list) => list,
            Err((code, msg)) => return emit_cli_error(args.json, code, &msg),
        };

    let mut details = Vec::with_capacity(summaries.len());
    for summary in summaries {
        let params = match serde_json::to_value(MessageReadParams {
            message_id: summary.id,
            allow_remote: false,
        }) {
            Ok(v) => v,
            Err(e) => {
                return emit_cli_error(args.json, ExitCode::RemoteError as i32, &e.to_string());
            }
        };
        let val = match call_rpc_ok(args, "messages.read", params).await {
            Ok(v) => v,
            Err((code, msg)) => return emit_cli_error(args.json, code, &msg),
        };
        match serde_json::from_value::<MessageDetail>(val) {
            Ok(detail) => details.push(detail),
            Err(e) => {
                return emit_cli_error(
                    args.json,
                    ExitCode::RemoteError as i32,
                    &format!("invalid message detail from daemon: {e}"),
                );
            }
        }
    }

    let report = match format {
        ExportFormat::Mbox => archive::export_mbox_file(&details, &target),
        ExportFormat::Eml => archive::export_eml_dir(&details, &target),
    };
    match report {
        Ok(rep) => emit_cli_output(args.json, &rep, archive::print_export_human),
        Err(msg) => emit_cli_error(args.json, ExitCode::RemoteError as i32, &msg),
    }
}

async fn fetch_export_summaries(
    args: &CliArgs,
    account: Option<&str>,
    folder: Option<&str>,
    smart: Option<&str>,
    query: Option<&str>,
    unread: bool,
    limit: Option<usize>,
) -> Result<Vec<MessageSummary>, (i32, String)> {
    if let Some(q) = query {
        let search_limit = if unread || folder.is_some() {
            limit.unwrap_or(500).max(500)
        } else {
            limit.unwrap_or(500)
        };
        let params = serde_json::to_value(MessageSearchParams {
            query: q.to_owned(),
            account_id: account.map(AccountId::new),
            folder: folder.map(FolderPath::new),
            remote: false,
            limit: search_limit,
        })
        .map_err(|e| (ExitCode::Usage as i32, e.to_string()))?;
        let val = call_rpc_ok(args, "messages.search", params).await?;
        let mut list: Vec<MessageSummary> = serde_json::from_value(val).map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("invalid search result: {e}"),
            )
        })?;
        if let Some(f) = folder {
            list.retain(|m| m.folder_path.as_str().eq_ignore_ascii_case(f));
        }
        if unread {
            list.retain(|m| !m.is_read);
        }
        if let Some(max) = limit {
            list.truncate(max);
        }
        return Ok(list);
    }

    let smart_folder = match smart {
        Some(s) => Some(
            serde_json::from_value::<SmartFolder>(Value::String(s.to_owned())).map_err(|_| {
                (
                    ExitCode::Usage as i32,
                    format!("invalid smart folder '{s}'"),
                )
            })?,
        ),
        None if account.is_none() && folder.is_none() => Some(SmartFolder::UnifiedInbox),
        None => None,
    };

    let page_size = 200usize;
    let mut offset = 0usize;
    let mut all = Vec::new();
    loop {
        let remaining = limit.map(|max| max.saturating_sub(all.len()));
        if remaining == Some(0) {
            break;
        }
        let batch_limit = remaining.map_or(page_size, |r| r.min(page_size));
        let params = serde_json::to_value(MessagesListParams {
            smart_folder,
            account_id: account.map(AccountId::new),
            folder: folder.map(FolderPath::new),
            unread_only: unread,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: batch_limit,
            offset,
        })
        .map_err(|e| (ExitCode::Usage as i32, e.to_string()))?;
        let val = call_rpc_ok(args, "messages.list", params).await?;
        let page: Vec<MessageSummary> = serde_json::from_value(val).map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("invalid list result: {e}"),
            )
        })?;
        let fetched = page.len();
        all.extend(page);
        if fetched < batch_limit {
            break;
        }
        offset += fetched;
    }
    Ok(all)
}

async fn run_backup(args: &CliArgs, output: &PathBuf) -> i32 {
    async fn fetch_vec<T: serde::de::DeserializeOwned>(
        args: &CliArgs,
        method: &str,
    ) -> Result<Vec<T>, (i32, String)> {
        let val = call_rpc_ok(args, method, json!({})).await?;
        serde_json::from_value(val).map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("invalid {method} response: {e}"),
            )
        })
    }

    let rules: Vec<MailRule> = match fetch_vec(args, "rules.list").await {
        Ok(v) => v,
        Err((c, m)) => return emit_cli_error(args.json, c, &m),
    };
    let saved_searches: Vec<SavedSearch> = match fetch_vec(args, "saved_searches.list").await {
        Ok(v) => v,
        Err((c, m)) => return emit_cli_error(args.json, c, &m),
    };
    let labels: Vec<MailLabel> = match fetch_vec(args, "labels.list").await {
        Ok(v) => v,
        Err((c, m)) => return emit_cli_error(args.json, c, &m),
    };
    let templates: Vec<ReplyTemplate> = match fetch_vec(args, "templates.list").await {
        Ok(v) => v,
        Err((c, m)) => return emit_cli_error(args.json, c, &m),
    };
    let sender_preferences: Vec<SenderPreference> = match fetch_vec(args, "sender_prefs.list").await
    {
        Ok(v) => v,
        Err((c, m)) => return emit_cli_error(args.json, c, &m),
    };
    let trusted_senders: Vec<String> = match fetch_vec(args, "privacy.list_trusted").await {
        Ok(v) => v,
        Err((c, m)) => return emit_cli_error(args.json, c, &m),
    };
    let domain_policies: Vec<DomainTrustPolicy> =
        match fetch_vec(args, "security.list_policies").await {
            Ok(v) => v,
            Err((c, m)) => return emit_cli_error(args.json, c, &m),
        };

    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let bundle = match backup::PlumeBackupBundle::new(
        now_ts,
        rules,
        saved_searches,
        labels,
        templates,
        sender_preferences,
        trusted_senders,
        domain_policies,
    ) {
        Ok(b) => b,
        Err(m) => return emit_cli_error(args.json, ExitCode::RemoteError as i32, &m),
    };

    if let Some(parent) = output.parent().filter(|p| !p.as_os_str().is_empty())
        && let Err(e) = std::fs::create_dir_all(parent)
    {
        return emit_cli_error(
            args.json,
            ExitCode::RemoteError as i32,
            &format!("create backup dir {}: {e}", parent.display()),
        );
    }

    let bytes = match serde_json::to_vec_pretty(&bundle) {
        Ok(b) => b,
        Err(e) => return emit_cli_error(args.json, ExitCode::RemoteError as i32, &e.to_string()),
    };
    if let Err(e) = std::fs::write(output, &bytes) {
        return emit_cli_error(
            args.json,
            ExitCode::RemoteError as i32,
            &format!("write backup {}: {e}", output.display()),
        );
    }

    let report = backup::BackupReport {
        output_path: output.display().to_string(),
        schema_version: bundle.schema_version,
        exported_at_ts: bundle.exported_at_ts,
        sha256: bundle.sha256.clone(),
        total_bytes: bytes.len() as u64,
        counts: bundle.counts(),
    };
    emit_cli_output(args.json, &report, backup::print_backup_human)
}

async fn run_restore(args: &CliArgs, input: &PathBuf, dry_run: bool) -> i32 {
    let raw = match std::fs::read(input) {
        Ok(b) => b,
        Err(e) => {
            let code = if e.kind() == std::io::ErrorKind::NotFound {
                ExitCode::NotFound as i32
            } else {
                ExitCode::RemoteError as i32
            };
            return emit_cli_error(
                args.json,
                code,
                &format!("read backup {}: {e}", input.display()),
            );
        }
    };

    let bundle: backup::PlumeBackupBundle = match serde_json::from_slice(&raw) {
        Ok(b) => b,
        Err(e) => {
            return emit_cli_error(
                args.json,
                ExitCode::Usage as i32,
                &format!("invalid backup json: {e}"),
            );
        }
    };

    if let Err(msg) = bundle.verify() {
        return emit_cli_error(args.json, ExitCode::Usage as i32, &msg);
    }

    let counts = bundle.counts();
    if dry_run {
        let report = backup::RestoreReport {
            input_path: input.display().to_string(),
            schema_version: bundle.schema_version,
            sha256: bundle.sha256,
            dry_run: true,
            restored: counts,
        };
        return emit_cli_output(args.json, &report, backup::print_restore_human);
    }

    async fn apply_batch<T: Serialize>(
        args: &CliArgs,
        method: &str,
        items: Vec<T>,
    ) -> Result<(), (i32, String)> {
        for item in items {
            let params = serde_json::to_value(item)
                .map_err(|e| (ExitCode::RemoteError as i32, e.to_string()))?;
            let _ = call_rpc_ok(args, method, params).await?;
        }
        Ok(())
    }

    if let Err((c, m)) = apply_batch(
        args,
        "rules.upsert",
        bundle
            .rules
            .into_iter()
            .map(|rule| RuleUpsertParams { rule })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }
    if let Err((c, m)) = apply_batch(
        args,
        "saved_searches.upsert",
        bundle
            .saved_searches
            .into_iter()
            .map(|saved_search| SavedSearchUpsertParams { saved_search })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }
    if let Err((c, m)) = apply_batch(
        args,
        "labels.upsert",
        bundle
            .labels
            .into_iter()
            .map(|label| LabelUpsertParams { label })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }
    if let Err((c, m)) = apply_batch(
        args,
        "templates.upsert",
        bundle
            .templates
            .into_iter()
            .map(|template| ReplyTemplateUpsertParams { template })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }
    if let Err((c, m)) = apply_batch(
        args,
        "sender_prefs.upsert",
        bundle
            .sender_preferences
            .into_iter()
            .map(|preference| SenderPrefUpsertParams { preference })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }
    if let Err((c, m)) = apply_batch(
        args,
        "privacy.trust_sender",
        bundle
            .trusted_senders
            .into_iter()
            .map(|sender_address| TrustSenderParams { sender_address })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }
    if let Err((c, m)) = apply_batch(
        args,
        "security.upsert_policy",
        bundle
            .domain_policies
            .into_iter()
            .map(|p| SecurityUpsertPolicyParams {
                domain: p.domain,
                level: p.level,
                note: Some(p.note),
            })
            .collect(),
    )
    .await
    {
        return emit_cli_error(args.json, c, &m);
    }

    let report = backup::RestoreReport {
        input_path: input.display().to_string(),
        schema_version: bundle.schema_version,
        sha256: bundle.sha256,
        dry_run: false,
        restored: counts,
    };
    emit_cli_output(args.json, &report, backup::print_restore_human)
}

const HTTP_RPC_CONNECT_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(10);
const HTTP_RPC_REQUEST_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(60);
#[cfg(unix)]
const UNIX_RPC_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(60);
#[cfg(unix)]
const MAX_UNIX_RPC_RESPONSE_BYTES: usize = 16 * 1024 * 1024;

fn build_http_rpc_client() -> Result<reqwest::Client, (i32, String)> {
    reqwest::Client::builder()
        .connect_timeout(HTTP_RPC_CONNECT_TIMEOUT)
        .timeout(HTTP_RPC_REQUEST_TIMEOUT)
        .build()
        .map_err(|e| {
            (
                ExitCode::DaemonUnreachable as i32,
                format!("build http client: {e}"),
            )
        })
}

#[cfg(unix)]
enum BoundedLine {
    Line(String),
    TooLong,
    InvalidUtf8,
    Eof,
}

#[cfg(unix)]
async fn read_bounded_line<R: tokio::io::AsyncBufRead + Unpin>(
    reader: &mut R,
    max_bytes: usize,
) -> std::io::Result<BoundedLine> {
    let mut buf = Vec::new();
    loop {
        let available = reader.fill_buf().await?;
        if available.is_empty() {
            if buf.is_empty() {
                return Ok(BoundedLine::Eof);
            }
            if buf.last() == Some(&b'\r') {
                buf.pop();
            }
            return Ok(match String::from_utf8(buf) {
                Ok(s) => BoundedLine::Line(s),
                Err(_) => BoundedLine::InvalidUtf8,
            });
        }

        if let Some(newline_pos) = available.iter().position(|&b| b == b'\n') {
            if buf.len() + newline_pos > max_bytes {
                reader.consume(newline_pos + 1);
                return Ok(BoundedLine::TooLong);
            }
            buf.extend_from_slice(&available[..newline_pos]);
            reader.consume(newline_pos + 1);
            if buf.last() == Some(&b'\r') {
                buf.pop();
            }
            return Ok(match String::from_utf8(buf) {
                Ok(s) => BoundedLine::Line(s),
                Err(_) => BoundedLine::InvalidUtf8,
            });
        }

        let len = available.len();
        if buf.len() + len > max_bytes {
            reader.consume(len);
            return Ok(BoundedLine::TooLong);
        }
        buf.extend_from_slice(available);
        reader.consume(len);
    }
}

#[cfg(unix)]
async fn send_unix_rpc_with_limits(
    sock_path: &std::path::Path,
    req: &RpcRequest,
    timeout: std::time::Duration,
    max_response_bytes: usize,
) -> Result<RpcResponse, (i32, String)> {
    let mut line = serde_json::to_string(req).map_err(|e| {
        (
            ExitCode::Usage as i32,
            format!("serialize rpc request: {e}"),
        )
    })?;
    line.push('\n');

    let rpc_fut = async {
        let stream = tokio::net::UnixStream::connect(sock_path)
            .await
            .map_err(|e| {
                (
                    ExitCode::DaemonUnreachable as i32,
                    format!(
                        "cannot connect to daemon socket {}: {e}",
                        sock_path.display()
                    ),
                )
            })?;
        let (r, mut w) = stream.into_split();
        w.write_all(line.as_bytes())
            .await
            .map_err(|e| (ExitCode::DaemonUnreachable as i32, e.to_string()))?;
        w.flush()
            .await
            .map_err(|e| (ExitCode::DaemonUnreachable as i32, e.to_string()))?;

        let mut reader = BufReader::new(r);
        let resp_line = match read_bounded_line(&mut reader, max_response_bytes)
            .await
            .map_err(|e| (ExitCode::DaemonUnreachable as i32, e.to_string()))?
        {
            BoundedLine::Line(l) => l,
            BoundedLine::TooLong => {
                return Err((
                    ExitCode::RemoteError as i32,
                    format!(
                        "daemon rpc response exceeds maximum size of {max_response_bytes} bytes"
                    ),
                ));
            }
            BoundedLine::InvalidUtf8 => {
                return Err((
                    ExitCode::RemoteError as i32,
                    "invalid utf-8 in daemon rpc response".to_owned(),
                ));
            }
            BoundedLine::Eof => {
                return Err((
                    ExitCode::RemoteError as i32,
                    "daemon closed unix socket before sending response".to_owned(),
                ));
            }
        };

        serde_json::from_str(&resp_line).map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("invalid daemon json: {e}"),
            )
        })
    };

    tokio::time::timeout(timeout, rpc_fut).await.map_err(|_| {
        (
            ExitCode::DaemonUnreachable as i32,
            format!("daemon unix rpc timed out after {}s", timeout.as_secs_f64()),
        )
    })?
}

async fn send_rpc(args: &CliArgs, req: &RpcRequest) -> Result<RpcResponse, (i32, String)> {
    if let Some(base_url) = &args.url {
        let client = build_http_rpc_client()?;
        let mut http_req = client
            .post(format!("{}/rpc", base_url.trim_end_matches('/')))
            .json(req);
        if let Some(tf) = &args.token_file {
            let tok = std::fs::read_to_string(tf)
                .map_err(|e| (ExitCode::Auth as i32, format!("read token file: {e}")))?;
            http_req = http_req.bearer_auth(tok.trim());
        }
        let resp = http_req.send().await.map_err(|e| {
            (
                ExitCode::DaemonUnreachable as i32,
                format!("http request failed: {e}"),
            )
        })?;
        if resp.status() == reqwest::StatusCode::UNAUTHORIZED {
            return Err((
                ExitCode::Auth as i32,
                "unauthorized (invalid bearer token)".to_owned(),
            ));
        }
        return resp.json::<RpcResponse>().await.map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("invalid rpc response: {e}"),
            )
        });
    }

    #[cfg(unix)]
    {
        let sock_path = args.socket.clone().unwrap_or_else(default_socket_path);
        send_unix_rpc_with_limits(
            &sock_path,
            req,
            UNIX_RPC_TIMEOUT,
            MAX_UNIX_RPC_RESPONSE_BYTES,
        )
        .await
    }
    #[cfg(not(unix))]
    {
        Err((
            ExitCode::Usage as i32,
            "use --url on non-unix platforms".to_owned(),
        ))
    }
}

#[cfg(unix)]
async fn run_unix_watch_with_limit<W, E>(
    sock_path: &std::path::Path,
    max_bytes: usize,
    out: &mut W,
    err: &mut E,
) -> i32
where
    W: std::io::Write,
    E: std::io::Write,
{
    let Ok(stream) = tokio::net::UnixStream::connect(sock_path).await else {
        let _ = writeln!(err, "error: cannot connect to {}", sock_path.display());
        return ExitCode::DaemonUnreachable as i32;
    };
    let (r, mut w) = stream.into_split();
    let sub = RpcRequest::new("events.subscribe", json!({}));
    let Ok(payload) = serde_json::to_string(&sub) else {
        let _ = writeln!(err, "error: failed to serialize subscribe request");
        return ExitCode::RemoteError as i32;
    };
    if let Err(e) = w.write_all(format!("{payload}\n").as_bytes()).await {
        let _ = writeln!(err, "error: failed writing subscribe request: {e}");
        return ExitCode::DaemonUnreachable as i32;
    }
    let mut reader = BufReader::new(r);
    loop {
        match read_bounded_line(&mut reader, max_bytes).await {
            Ok(BoundedLine::Line(line)) => {
                if let Err(e) = writeln!(out, "{line}") {
                    let _ = writeln!(err, "error: failed writing watch output: {e}");
                    return ExitCode::RemoteError as i32;
                }
            }
            Ok(BoundedLine::Eof) => return ExitCode::Ok as i32,
            Ok(BoundedLine::TooLong) => {
                let _ = writeln!(
                    err,
                    "error: watch event frame exceeds maximum size of {max_bytes} bytes"
                );
                return ExitCode::RemoteError as i32;
            }
            Ok(BoundedLine::InvalidUtf8) => {
                let _ = writeln!(err, "error: watch event frame contains invalid UTF-8");
                return ExitCode::RemoteError as i32;
            }
            Err(e) => {
                let _ = writeln!(err, "error: watch stream read failed: {e}");
                return ExitCode::DaemonUnreachable as i32;
            }
        }
    }
}

async fn run_watch(args: &CliArgs) -> i32 {
    #[cfg(unix)]
    if args.url.is_none() {
        let sock_path = args.socket.clone().unwrap_or_else(default_socket_path);
        let mut stdout = std::io::stdout();
        let mut stderr = std::io::stderr();
        return run_unix_watch_with_limit(
            &sock_path,
            MAX_UNIX_RPC_RESPONSE_BYTES,
            &mut stdout,
            &mut stderr,
        )
        .await;
    }
    eprintln!("remote SSE watch: use curl -N -H 'Authorization: Bearer <token>' <url>/events");
    ExitCode::Ok as i32
}

async fn run_oauth_authorize(
    provider_name: &str,
    client_id: &str,
    token_file: &std::path::Path,
    listen: &str,
) -> i32 {
    let provider = match plume_oauth::OAuthProviderConfig::by_name(provider_name) {
        Ok(p) => p,
        Err(e) => {
            eprintln!("error: {e}");
            return ExitCode::Usage as i32;
        }
    };
    let pkce = plume_oauth::generate_pkce();
    let redirect_uri = format!("http://{listen}/callback");
    let auth_url =
        match plume_oauth::build_authorize_url(&provider, client_id, &redirect_uri, &pkce) {
            Ok(u) => u,
            Err(e) => {
                eprintln!("error: {e}");
                return ExitCode::Usage as i32;
            }
        };
    println!("Open this URL in your browser to authorize Plume:\n\n  {auth_url}\n");
    println!("Waiting for callback on {redirect_uri} ...");
    let code = match plume_oauth::capture_loopback_code(listen, &pkce.state).await {
        Ok(c) => c,
        Err(e) => {
            eprintln!("error capturing callback: {e}");
            return ExitCode::Auth as i32;
        }
    };
    match plume_oauth::exchange_code(
        &provider,
        client_id,
        None,
        &redirect_uri,
        &code,
        &pkce.verifier,
        None,
    )
    .await
    {
        Ok(tokens) => {
            if let Err(e) = tokens.save(token_file) {
                eprintln!("error saving token file: {e}");
                return ExitCode::RemoteError as i32;
            }
            println!("Saved OAuth2 token to {}", token_file.display());
            ExitCode::Ok as i32
        }
        Err(e) => {
            eprintln!("token exchange failed: {e}");
            ExitCode::Auth as i32
        }
    }
}

fn print_human(_cmd: &CliCommand, val: &Value) {
    println!("{}", serde_json::to_string_pretty(val).unwrap_or_default());
}

#[cfg(test)]
mod tests {
    use super::*;

    struct FailingSerialize;
    impl Serialize for FailingSerialize {
        fn serialize<S>(&self, _serializer: S) -> Result<S::Ok, S::Error>
        where
            S: serde::Serializer,
        {
            Err(serde::ser::Error::custom(
                "intentional cli serialization failure",
            ))
        }
    }

    #[test]
    fn rpc_req_and_format_pretty_json_propagate_serialization_errors() {
        let err = rpc_req("messages.list", FailingSerialize)
            .expect_err("failing Serialize must return Err instead of panicking");
        assert!(err.contains("intentional cli serialization failure"));

        let json_err = format_pretty_json(&FailingSerialize)
            .expect_err("failing Serialize must return Err instead of panicking");
        assert!(json_err.contains("intentional cli serialization failure"));

        let ok = rpc_req("ping", json!({ "n": 1 })).unwrap();
        assert_eq!(ok.method, "ping");
        assert_eq!(ok.params["n"], 1);
    }

    #[test]
    fn build_rpc_request_builds_valid_requests_without_panicking() {
        let list = build_rpc_request(&CliCommand::List {
            account: None,
            folder: None,
            smart: Some("unified_inbox".to_owned()),
            unread: true,
            limit: 10,
        })
        .unwrap();
        assert_eq!(list.method, "messages.list");

        let bad_smart = build_rpc_request(&CliCommand::List {
            account: None,
            folder: None,
            smart: Some("does-not-exist".to_owned()),
            unread: false,
            limit: 10,
        });
        assert!(bad_smart.is_err());

        let snooze_err = build_rpc_request(&CliCommand::Snooze {
            message_id: "m1".to_owned(),
            until_ts: None,
            cancel: false,
        });
        assert!(snooze_err.is_err());
    }

    #[test]
    fn http_rpc_client_builds_with_explicit_timeouts() {
        assert_eq!(HTTP_RPC_CONNECT_TIMEOUT, std::time::Duration::from_secs(10));
        assert_eq!(HTTP_RPC_REQUEST_TIMEOUT, std::time::Duration::from_secs(60));
        assert!(build_http_rpc_client().is_ok());
    }

    #[cfg(unix)]
    fn short_test_socket_dir() -> (PathBuf, PathBuf) {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = std::env::temp_dir().join(format!("pc-{short}"));
        std::fs::create_dir_all(&dir).unwrap();
        let sock = dir.join("s.sock");
        (dir, sock)
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn unix_rpc_times_out_against_stalled_mock_socket() {
        assert_eq!(UNIX_RPC_TIMEOUT, std::time::Duration::from_secs(60));
        let (tmp_dir, sock_path) = short_test_socket_dir();
        let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

        let _server = tokio::spawn(async move {
            let (stream, _) = listener.accept().await.unwrap();
            tokio::time::sleep(std::time::Duration::from_secs(5)).await;
            drop(stream);
        });

        let req = RpcRequest::new("ping", json!({}));
        let (code, msg) = send_unix_rpc_with_limits(
            &sock_path,
            &req,
            std::time::Duration::from_millis(20),
            MAX_UNIX_RPC_RESPONSE_BYTES,
        )
        .await
        .expect_err("stalled unix socket must time out");

        assert_eq!(code, ExitCode::DaemonUnreachable as i32);
        assert!(
            msg.contains("timed out"),
            "unexpected timeout message: {msg}"
        );
        let _ = std::fs::remove_dir_all(&tmp_dir);
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn unix_rpc_rejects_oversized_response_frame_above_16_mib() {
        assert_eq!(MAX_UNIX_RPC_RESPONSE_BYTES, 16 * 1024 * 1024);
        const TEST_LIMIT: usize = 64 * 1024;
        let (tmp_dir, sock_path) = short_test_socket_dir();
        let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

        let server = tokio::spawn(async move {
            let (stream, _) = listener.accept().await.unwrap();
            let (r, mut w) = stream.into_split();
            let mut reader = BufReader::new(r);
            let mut req_line = String::new();
            let _ = reader.read_line(&mut req_line).await;

            let mut oversized = vec![b'a'; TEST_LIMIT + 256];
            oversized.push(b'\n');
            let _ = w.write_all(&oversized).await;
            let _ = w.flush().await;
        });

        let req = RpcRequest::new("ping", json!({}));
        let (code, msg) = send_unix_rpc_with_limits(
            &sock_path,
            &req,
            std::time::Duration::from_secs(5),
            TEST_LIMIT,
        )
        .await
        .expect_err("oversized >16 MiB frame must be rejected");

        assert_eq!(code, ExitCode::RemoteError as i32);
        assert!(
            msg.contains("exceeds maximum size"),
            "unexpected oversized frame message: {msg}"
        );
        let _ = server.await;
        let _ = std::fs::remove_dir_all(&tmp_dir);
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn unix_rpc_succeeds_for_valid_response_within_limits() {
        let (tmp_dir, sock_path) = short_test_socket_dir();
        let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

        let server = tokio::spawn(async move {
            let (stream, _) = listener.accept().await.unwrap();
            let (r, mut w) = stream.into_split();
            let mut reader = BufReader::new(r);
            let mut req_line = String::new();
            reader.read_line(&mut req_line).await.unwrap();
            let parsed: RpcRequest = serde_json::from_str(req_line.trim()).unwrap();
            let resp = RpcResponse::ok(parsed.id, json!({ "pong": true }));
            let mut out = serde_json::to_string(&resp).unwrap();
            out.push('\n');
            w.write_all(out.as_bytes()).await.unwrap();
            w.flush().await.unwrap();
        });

        let req = RpcRequest::new("ping", json!({}));
        let resp = send_unix_rpc_with_limits(
            &sock_path,
            &req,
            std::time::Duration::from_secs(5),
            MAX_UNIX_RPC_RESPONSE_BYTES,
        )
        .await
        .unwrap();
        assert_eq!(resp.result.unwrap()["pong"], true);
        server.await.unwrap();
        let _ = std::fs::remove_dir_all(&tmp_dir);
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn unix_watch_returns_ok_on_clean_eof_and_writes_events() {
        let (tmp_dir, sock_path) = short_test_socket_dir();
        let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

        let server = tokio::spawn(async move {
            let (stream, _) = listener.accept().await.unwrap();
            let (r, mut w) = stream.into_split();
            let mut reader = BufReader::new(r);
            let mut req_line = String::new();
            reader.read_line(&mut req_line).await.unwrap();
            w.write_all(b"{\"event\":\"sync\"}\n").await.unwrap();
            w.flush().await.unwrap();
        });

        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_unix_watch_with_limit(&sock_path, 1024, &mut out, &mut err).await;
        assert_eq!(code, ExitCode::Ok as i32);
        assert_eq!(String::from_utf8(out).unwrap(), "{\"event\":\"sync\"}\n");
        assert!(err.is_empty(), "expected no stderr on clean EOF");
        server.await.unwrap();
        let _ = std::fs::remove_dir_all(&tmp_dir);
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn unix_watch_reports_remote_error_on_oversized_frame() {
        let (tmp_dir, sock_path) = short_test_socket_dir();
        let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

        let server = tokio::spawn(async move {
            let (stream, _) = listener.accept().await.unwrap();
            let (r, mut w) = stream.into_split();
            let mut reader = BufReader::new(r);
            let mut req_line = String::new();
            let _ = reader.read_line(&mut req_line).await;
            let mut oversized = vec![b'x'; 256];
            oversized.push(b'\n');
            let _ = w.write_all(&oversized).await;
            let _ = w.flush().await;
        });

        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_unix_watch_with_limit(&sock_path, 64, &mut out, &mut err).await;
        assert_eq!(code, ExitCode::RemoteError as i32);
        let stderr = String::from_utf8(err).unwrap();
        assert!(
            stderr.contains("exceeds maximum size"),
            "unexpected oversized frame stderr: {stderr}"
        );
        let _ = server.await;
        let _ = std::fs::remove_dir_all(&tmp_dir);
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn unix_watch_reports_remote_error_on_invalid_utf8_frame() {
        let (tmp_dir, sock_path) = short_test_socket_dir();
        let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

        let server = tokio::spawn(async move {
            let (stream, _) = listener.accept().await.unwrap();
            let (r, mut w) = stream.into_split();
            let mut reader = BufReader::new(r);
            let mut req_line = String::new();
            let _ = reader.read_line(&mut req_line).await;
            let _ = w.write_all(&[0xff, 0xfe, b'\n']).await;
            let _ = w.flush().await;
        });

        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_unix_watch_with_limit(&sock_path, 1024, &mut out, &mut err).await;
        assert_eq!(code, ExitCode::RemoteError as i32);
        let stderr = String::from_utf8(err).unwrap();
        assert!(
            stderr.contains("invalid UTF-8"),
            "unexpected invalid UTF-8 stderr: {stderr}"
        );
        let _ = server.await;
        let _ = std::fs::remove_dir_all(&tmp_dir);
    }
}
