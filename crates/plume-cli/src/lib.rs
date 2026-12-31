#![forbid(unsafe_code)]

pub mod archive;
pub mod backup;
mod commands;
mod export_backup;
mod rpc_client;

#[cfg(test)]
mod tests;

pub use commands::{
    AiAction, ArchiveAction, CliArgs, CliCommand, ExitCode, ExportFormat, TempMailAction,
};

use commands::build_rpc_request;
use export_backup::{run_backup, run_export, run_restore};
use rpc_client::{run_oauth_authorize, run_watch, send_rpc};
use serde::Serialize;
use serde_json::{Value, json};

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
