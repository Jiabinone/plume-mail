#![forbid(unsafe_code)]

use std::io::Write;

use plume_core::{AccountId, SmartFolder};
use plume_protocol::{
    MessagesListParams, ProtoSecurityAuditReport, RpcError, RpcRequest, SecurityAuditInboxParams,
    SecurityPrivacyStatsParams,
};
use serde::Serialize;
use serde_json::{Value, json};

use crate::audit::{SecurityAuditReport, build_audit_report, build_audit_report_from_daemon};
use crate::commands::{CliArgs, ExitCode};
use crate::rpc_client::{call_rpc_ok, send_rpc};

const DEFAULT_AUDIT_MAX_FINDINGS: usize = 100;

/// Fetches privacy stats, domain policies, and inbox audit findings via `security.audit_inbox`,
/// falling back to `messages.list` when connected to an older daemon without `security.audit_inbox`.
pub(crate) async fn fetch_audit_report<W: Write, E: Write>(
    args: &CliArgs,
    account_id: Option<String>,
    clamped_limit: usize,
    clamped_top: usize,
    out: &mut W,
    err: &mut E,
) -> Result<SecurityAuditReport, i32> {
    let stats_val = call_rpc_serializing(
        args,
        "security.privacy_stats",
        SecurityPrivacyStatsParams {
            top_limit: Some(clamped_top),
        },
        out,
        err,
    )
    .await?;
    let policies_val = call_rpc_ok(args, "security.list_policies", json!({}))
        .await
        .map_err(|(code, msg)| emit_io_error(args.json, code, &msg, out, err))?;

    let audit_params = serde_json::to_value(SecurityAuditInboxParams {
        account_id: account_id.clone(),
        limit: Some(clamped_limit),
        max_findings: Some(DEFAULT_AUDIT_MAX_FINDINGS),
    })
    .map_err(|e| emit_io_error(args.json, ExitCode::Usage as i32, &e.to_string(), out, err))?;

    let req = RpcRequest::new("security.audit_inbox", audit_params);
    let resp = send_rpc(args, &req)
        .await
        .map_err(|(code, msg)| emit_io_error(args.json, code, &msg, out, err))?;

    if let Some(rpc_err) = resp.error {
        if is_method_unsupported_error(&rpc_err) {
            let messages_val = call_rpc_serializing(
                args,
                "messages.list",
                MessagesListParams {
                    smart_folder: Some(SmartFolder::UnifiedInbox),
                    account_id: account_id.map(AccountId::new),
                    folder: None,
                    unread_only: false,
                    sender: None,
                    category_filter: None,
                    label_id: None,
                    limit: clamped_limit,
                    offset: 0,
                },
                out,
                err,
            )
            .await?;
            return Ok(build_audit_report(&stats_val, &policies_val, &messages_val));
        }
        let code = match rpc_err.code {
            plume_protocol::ERR_AUTH => ExitCode::Auth as i32,
            plume_protocol::ERR_NOT_FOUND => ExitCode::NotFound as i32,
            _ => ExitCode::RemoteError as i32,
        };
        let msg = format!("rpc error ({}): {}", rpc_err.code, rpc_err.message);
        return Err(emit_io_error(args.json, code, &msg, out, err));
    }

    let result_val = resp.result.unwrap_or(Value::Null);
    let daemon_report: ProtoSecurityAuditReport =
        serde_json::from_value(result_val).map_err(|_| {
            emit_io_error(
                args.json,
                ExitCode::RemoteError as i32,
                "invalid security.audit_inbox payload from daemon",
                out,
                err,
            )
        })?;

    Ok(build_audit_report_from_daemon(
        &stats_val,
        &policies_val,
        &daemon_report,
    ))
}

pub(crate) fn is_method_unsupported_error(err: &RpcError) -> bool {
    if err.code == plume_protocol::ERR_METHOD_NOT_FOUND {
        return true;
    }
    let msg = err.message.to_ascii_lowercase();
    msg.contains("method not found")
        || msg.contains("unknown method")
        || msg.contains("not implemented")
        || msg.contains("unsupported method")
}

pub(crate) async fn call_rpc_typed<
    T: Serialize,
    R: serde::de::DeserializeOwned,
    W: Write,
    E: Write,
>(
    args: &CliArgs,
    method: &str,
    params: T,
    decode_err_msg: &str,
    out: &mut W,
    err: &mut E,
) -> Result<R, i32> {
    let resp = call_rpc_serializing(args, method, params, out, err).await?;
    serde_json::from_value(resp).map_err(|_| {
        emit_io_error(
            args.json,
            ExitCode::RemoteError as i32,
            decode_err_msg,
            out,
            err,
        )
    })
}

pub(crate) async fn call_rpc_serializing<T: Serialize, W: Write, E: Write>(
    args: &CliArgs,
    method: &str,
    params: T,
    out: &mut W,
    err: &mut E,
) -> Result<Value, i32> {
    let val = serde_json::to_value(params)
        .map_err(|e| emit_io_error(args.json, ExitCode::Usage as i32, &e.to_string(), out, err))?;
    call_rpc_ok(args, method, val)
        .await
        .map_err(|(code, msg)| emit_io_error(args.json, code, &msg, out, err))
}

pub(crate) fn emit_io_error<W: Write, E: Write>(
    json_mode: bool,
    code: i32,
    msg: &str,
    out: &mut W,
    err: &mut E,
) -> i32 {
    if json_mode {
        let _ = writeln!(out, "{}", json!({ "error": msg, "exit_code": code }));
    } else {
        let _ = writeln!(err, "error: {msg}");
    }
    code
}
