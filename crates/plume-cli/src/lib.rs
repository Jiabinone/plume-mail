use clap::{Parser, Subcommand};
use plume_core::{
    AccountId, AliasId, EmailAddress, FolderPath, MessageFlagsUpdate, MessageId, OutboxId,
    SendRequest, SmartFolder,
};
use plume_protocol::{
    AccountIdParams, AiMessageParams, AttachmentDownloadParams, FollowUpSetParams,
    MessageFlagsParams, MessageIdParams, MessageMoveParams, MessageReadParams, MessageSearchParams,
    MessagesListParams, OutboxCancelParams, OutboxListParams, RpcRequest, RpcResponse,
    SnoozeSetParams, TempAliasCreateParams, TempAliasIdParams,
};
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
    match args.command {
        CliCommand::Auth {
            provider,
            client_id,
            token_file,
            listen,
        } => return run_oauth_authorize(&provider, &client_id, &token_file, &listen).await,
        CliCommand::Watch => return run_watch(&args).await,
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
            println!("{}", serde_json::to_string_pretty(&err).unwrap());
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
        println!("{}", serde_json::to_string_pretty(&result).unwrap());
    } else {
        print_human(&args.command, &result);
    }
    ExitCode::Ok as i32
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
            RpcRequest::new("messages.list", serde_json::to_value(params).unwrap())
        }
        CliCommand::Read {
            message_id,
            allow_remote,
        } => RpcRequest::new(
            "messages.read",
            serde_json::to_value(MessageReadParams {
                message_id: MessageId::new(message_id),
                allow_remote: *allow_remote,
            })
            .unwrap(),
        ),
        CliCommand::Search {
            query,
            account,
            remote,
            limit,
        } => RpcRequest::new(
            "messages.search",
            serde_json::to_value(MessageSearchParams {
                query: query.clone(),
                account_id: account.as_deref().map(AccountId::new),
                folder: None,
                remote: *remote,
                limit: *limit,
            })
            .unwrap(),
        ),
        CliCommand::Download {
            message_id, part, ..
        } => RpcRequest::new(
            "attachments.download",
            serde_json::to_value(AttachmentDownloadParams {
                message_id: MessageId::new(message_id),
                part_id: part.clone(),
            })
            .unwrap(),
        ),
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
            RpcRequest::new("send.enqueue", serde_json::to_value(req).unwrap())
        }
        CliCommand::CancelSend { outbox_id } => RpcRequest::new(
            "send.cancel",
            serde_json::to_value(OutboxCancelParams {
                outbox_id: OutboxId::new(outbox_id),
            })
            .unwrap(),
        ),
        CliCommand::Outbox { pending_only } => RpcRequest::new(
            "outbox.list",
            serde_json::to_value(OutboxListParams {
                pending_only: *pending_only,
            })
            .unwrap(),
        ),
        CliCommand::Flag {
            message_id,
            read,
            starred,
        } => RpcRequest::new(
            "messages.set_flags",
            serde_json::to_value(MessageFlagsParams {
                message_id: MessageId::new(message_id),
                flags: MessageFlagsUpdate {
                    read: *read,
                    starred: *starred,
                    needs_reply: None,
                    pinned: None,
                },
            })
            .unwrap(),
        ),
        CliCommand::Move { message_id, to } => RpcRequest::new(
            "messages.move",
            serde_json::to_value(MessageMoveParams {
                message_id: MessageId::new(message_id),
                to_folder: FolderPath::new(to),
            })
            .unwrap(),
        ),
        CliCommand::Delete { message_id } => RpcRequest::new(
            "messages.delete",
            serde_json::to_value(MessageIdParams {
                message_id: MessageId::new(message_id),
            })
            .unwrap(),
        ),
        CliCommand::Snooze {
            message_id,
            until_ts,
            cancel,
        } => {
            if *cancel {
                RpcRequest::new(
                    "snooze.cancel",
                    serde_json::to_value(MessageIdParams {
                        message_id: MessageId::new(message_id),
                    })
                    .unwrap(),
                )
            } else {
                let ts = until_ts.ok_or_else(|| "provide --until-ts or --cancel".to_owned())?;
                RpcRequest::new(
                    "snooze.set",
                    serde_json::to_value(SnoozeSetParams {
                        message_id: MessageId::new(message_id),
                        until_ts: ts,
                    })
                    .unwrap(),
                )
            }
        }
        CliCommand::Followup {
            message_id,
            at_ts,
            dismiss,
        } => {
            if *dismiss {
                RpcRequest::new(
                    "followup.dismiss",
                    serde_json::to_value(MessageIdParams {
                        message_id: MessageId::new(message_id),
                    })
                    .unwrap(),
                )
            } else {
                let ts = at_ts.ok_or_else(|| "provide --at-ts or --dismiss".to_owned())?;
                RpcRequest::new(
                    "followup.set",
                    serde_json::to_value(FollowUpSetParams {
                        message_id: MessageId::new(message_id),
                        remind_at_ts: ts,
                    })
                    .unwrap(),
                )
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
            } => RpcRequest::new(
                "tempmail.create",
                serde_json::to_value(TempAliasCreateParams {
                    domain: domain.clone(),
                    prefix: prefix.clone(),
                    note: note.clone(),
                    ttl_secs: *ttl_secs,
                })
                .unwrap(),
            ),
            TempMailAction::Delete { alias_id } => RpcRequest::new(
                "tempmail.delete",
                serde_json::to_value(TempAliasIdParams {
                    alias_id: AliasId::new(alias_id),
                })
                .unwrap(),
            ),
            TempMailAction::Messages { alias_id } => RpcRequest::new(
                "tempmail.messages",
                serde_json::to_value(TempAliasIdParams {
                    alias_id: AliasId::new(alias_id),
                })
                .unwrap(),
            ),
        },
        CliCommand::Ai { action } => match action {
            AiAction::Summarize { message_id } => RpcRequest::new(
                "ai.summarize",
                serde_json::to_value(AiMessageParams {
                    message_id: MessageId::new(message_id),
                    target_language: None,
                    output_language: None,
                    instruction: None,
                })
                .unwrap(),
            ),
            AiAction::Translate { message_id, lang } => RpcRequest::new(
                "ai.translate",
                serde_json::to_value(AiMessageParams {
                    message_id: MessageId::new(message_id),
                    target_language: Some(lang.clone()),
                    output_language: None,
                    instruction: None,
                })
                .unwrap(),
            ),
            AiAction::Todos { message_id } => RpcRequest::new(
                "ai.extract_todos",
                serde_json::to_value(AiMessageParams {
                    message_id: MessageId::new(message_id),
                    target_language: None,
                    output_language: None,
                    instruction: None,
                })
                .unwrap(),
            ),
            AiAction::Reply {
                message_id,
                instruction,
            } => RpcRequest::new(
                "ai.draft_reply",
                serde_json::to_value(AiMessageParams {
                    message_id: MessageId::new(message_id),
                    target_language: None,
                    output_language: None,
                    instruction: instruction.clone(),
                })
                .unwrap(),
            ),
        },
        CliCommand::Sync { account } => RpcRequest::new(
            "accounts.sync_now",
            serde_json::to_value(AccountIdParams {
                account_id: AccountId::new(account),
            })
            .unwrap(),
        ),
        CliCommand::Watch | CliCommand::Auth { .. } => unreachable!(),
    })
}

async fn send_rpc(args: &CliArgs, req: &RpcRequest) -> Result<RpcResponse, (i32, String)> {
    if let Some(base_url) = &args.url {
        let client = reqwest::Client::new();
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
        let stream = tokio::net::UnixStream::connect(&sock_path)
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
        let mut line = serde_json::to_string(req).unwrap();
        line.push('\n');
        w.write_all(line.as_bytes())
            .await
            .map_err(|e| (ExitCode::DaemonUnreachable as i32, e.to_string()))?;
        w.flush()
            .await
            .map_err(|e| (ExitCode::DaemonUnreachable as i32, e.to_string()))?;
        let mut reader = BufReader::new(r);
        let mut resp_line = String::new();
        reader
            .read_line(&mut resp_line)
            .await
            .map_err(|e| (ExitCode::DaemonUnreachable as i32, e.to_string()))?;
        serde_json::from_str(&resp_line).map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("invalid daemon json: {e}"),
            )
        })
    }
    #[cfg(not(unix))]
    {
        Err((
            ExitCode::Usage as i32,
            "use --url on non-unix platforms".to_owned(),
        ))
    }
}

async fn run_watch(args: &CliArgs) -> i32 {
    #[cfg(unix)]
    if args.url.is_none() {
        let sock_path = args.socket.clone().unwrap_or_else(default_socket_path);
        let Ok(stream) = tokio::net::UnixStream::connect(&sock_path).await else {
            eprintln!("error: cannot connect to {}", sock_path.display());
            return ExitCode::DaemonUnreachable as i32;
        };
        let (r, mut w) = stream.into_split();
        let sub = RpcRequest::new("events.subscribe", json!({}));
        let _ = w
            .write_all(format!("{}\n", serde_json::to_string(&sub).unwrap()).as_bytes())
            .await;
        let mut lines = BufReader::new(r).lines();
        while let Ok(Some(line)) = lines.next_line().await {
            println!("{line}");
        }
        return ExitCode::Ok as i32;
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
