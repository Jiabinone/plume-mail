#![forbid(unsafe_code)]

pub mod agent_cmds;
pub mod ai_cmd;
mod ai_format;
pub mod ai_ops_cmd;
mod ai_ops_format;
pub mod archive;
pub mod attachments_cmd;
mod attachments_receipts;
pub mod audit;
mod audit_exec;
mod audit_render;
mod audit_rpc;
pub mod backup;
pub mod batch_and_drafts;
mod commands;
pub mod contacts_cmd;
mod contacts_format;
pub mod doctor;
pub(crate) mod event_stream;
mod export_backup;
pub mod hygiene_cmd;
mod hygiene_format;
pub mod mcp;
pub mod otp_cmd;
mod rpc_client;
pub mod scheduling_cmd;
pub mod watch;
pub mod workflow_cmds;

#[cfg(test)]
mod agent_cmds_tests;
#[cfg(test)]
mod attachments_cmd_tests;
#[cfg(test)]
mod audit_tests;
#[cfg(test)]
mod batch_and_drafts_tests;
#[cfg(test)]
mod contacts_cmd_tests;
#[cfg(test)]
mod hygiene_cmd_tests;
#[cfg(test)]
mod otp_cmd_tests;
#[cfg(test)]
mod scheduling_cmd_tests;
#[cfg(test)]
mod tests;
#[cfg(test)]
mod watch_tests;
#[cfg(test)]
mod workflow_cmds_tests;

pub use agent_cmds::{ScreenerAction, ScreenerCliDecision, SubscriptionsAction};
pub use attachments_cmd::{AttachmentsAction, AttachmentsCommandArgs, ReceiptReportFormat};
pub use audit::{AuditFormat, DomainPolicyLevelArg, SecurityPolicyAction};
pub use ai_cmd::AiAction;
pub use ai_ops_cmd::{
    AiAutopilotAction, AiGlossaryAction, AiMemoryAction, AiResilienceAction,
};
pub use batch_and_drafts::{BatchAction, BatchArgs, BatchCommandArgs, DraftsAction};
pub use commands::{
    ArchiveAction, CliArgs, CliCommand, ExitCode, ExportFormat, McpClientTarget, TempMailAction,
};
pub use contacts_cmd::{
    ContactCategoryArg, ContactDisplayModeArg, ContactEngineArg, ContactsAction,
    ContactsCommandArgs,
};
pub use hygiene_cmd::{
    DuplicatesAction, DuplicatesCommandArgs, OutboxAction, OutboxCommandArgs, StorageAction,
    StorageCommandArgs,
};
pub use otp_cmd::OtpCommandArgs;
pub use scheduling_cmd::{OooAction, OooCommandArgs, RecurringAction, RecurringCommandArgs};
pub use workflow_cmds::{LabelsAction, RulesAction};

use commands::build_rpc_request;
use export_backup::{run_backup, run_export, run_restore};
use rpc_client::{run_oauth_authorize, send_rpc};
use serde::Serialize;
use serde_json::{Value, json};
use watch::{WatchOptions, run_watch};

pub async fn run_cli(args: CliArgs) -> i32 {
    match &args.command {
        CliCommand::Auth {
            provider,
            client_id,
            token_file,
            listen,
        } => return run_oauth_authorize(provider, client_id, token_file, listen).await,
        CliCommand::Watch {
            event,
            account,
            from,
            contains,
            once,
            limit,
            timeout_secs,
            exec,
            exec_timeout_secs,
            quiet,
        } => {
            let opts = WatchOptions {
                event: event.clone(),
                account: account.clone(),
                from: from.clone(),
                contains: contains.clone(),
                once: *once,
                limit: *limit,
                timeout_secs: *timeout_secs,
                exec: exec.clone(),
                exec_timeout_secs: *exec_timeout_secs,
                quiet: *quiet,
                max_concurrent_hooks: watch::DEFAULT_MAX_CONCURRENT_HOOKS,
            };
            return run_watch(&args, &opts).await;
        }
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
            group_threads,
            strip_quotes,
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
                *group_threads,
                *strip_quotes,
            )
            .await;
        }
        CliCommand::Backup { output } => return run_backup(&args, output).await,
        CliCommand::Restore { input, dry_run } => {
            return run_restore(&args, input, *dry_run).await;
        }
        CliCommand::Mcp {
            allow_triage,
            allow_send,
            max_body_chars,
            print_config,
        } => {
            return mcp::run_mcp(
                &args,
                *allow_triage,
                *allow_send,
                *max_body_chars,
                *print_config,
            )
            .await;
        }
        CliCommand::Doctor { strict, data_dir } => {
            return doctor::run_doctor(&args, *strict, data_dir.as_deref()).await;
        }
        CliCommand::Thread { message_id } => {
            return workflow_cmds::run_thread(&args, message_id).await;
        }
        CliCommand::Labels { action } => {
            return workflow_cmds::run_labels(&args, action).await;
        }
        CliCommand::Rules { action } => {
            return workflow_cmds::run_rules(&args, action).await;
        }
        CliCommand::Insights { days, account } => {
            return workflow_cmds::run_insights(&args, *days, account.as_deref()).await;
        }
        CliCommand::Drafts { action } => {
            return batch_and_drafts::run_drafts(&args, action).await;
        }
        CliCommand::Batch(batch) => {
            return batch_and_drafts::run_batch(&args, batch).await;
        }
        CliCommand::Ask {
            question,
            account,
            window_hours,
            lang,
            from,
            vip,
            has_attachment,
        } => {
            return agent_cmds::run_ask(
                &args,
                question,
                agent_cmds::AskOptions {
                    account: account.as_deref(),
                    window_hours: *window_hours,
                    lang: lang.as_deref(),
                    from: from.as_deref(),
                    vip_only: *vip,
                    has_attachment: *has_attachment,
                },
            )
            .await;
        }
        CliCommand::Screener { action } => {
            return agent_cmds::run_screener(&args, action).await;
        }
        CliCommand::Subscriptions { action } => {
            return agent_cmds::run_subscriptions(&args, action).await;
        }
        CliCommand::Health => {
            return agent_cmds::run_health(&args).await;
        }
        CliCommand::Audit {
            account,
            limit,
            top_trackers,
            format,
            fail_on_high,
        } => {
            return audit::run_audit(
                &args,
                account.as_deref(),
                *limit,
                *top_trackers,
                *format,
                *fail_on_high,
            )
            .await;
        }
        CliCommand::Security { action } => {
            return audit::run_security_policy(&args, action).await;
        }
        CliCommand::Contacts(opts) => {
            return contacts_cmd::run_contacts(&args, opts).await;
        }
        CliCommand::Attachments(opts) => {
            return attachments_cmd::run_attachments(&args, opts).await;
        }
        CliCommand::Otp(opts) => {
            return otp_cmd::run_otp(&args, opts).await;
        }
        CliCommand::Recurring(opts) => {
            return scheduling_cmd::run_recurring(&args, opts).await;
        }
        CliCommand::Ooo(opts) => {
            return scheduling_cmd::run_ooo(&args, opts).await;
        }
        CliCommand::Storage(opts) => {
            return hygiene_cmd::run_storage(&args, opts).await;
        }
        CliCommand::Outbox(opts) => {
            return hygiene_cmd::run_outbox(&args, opts).await;
        }
        CliCommand::Muted => {
            return hygiene_cmd::run_muted(&args).await;
        }
        CliCommand::Ai { action } => {
            return ai_cmd::run_ai_command(&args, action).await;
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

pub(crate) fn format_pretty_json<T: Serialize>(val: &T) -> Result<String, String> {
    serde_json::to_string_pretty(val).map_err(|e| format!("serialize json output: {e}"))
}

pub(crate) fn emit_cli_error(json_mode: bool, code: i32, msg: &str) -> i32 {
    if json_mode {
        println!("{}", json!({ "error": msg, "exit_code": code }));
    } else {
        eprintln!("error: {msg}");
    }
    code
}

pub(crate) fn emit_cli_output<T: Serialize>(
    json_mode: bool,
    val: &T,
    human_fn: impl FnOnce(&T),
) -> i32 {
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

fn print_human(_cmd: &CliCommand, val: &Value) {
    println!("{}", serde_json::to_string_pretty(val).unwrap_or_default());
}
