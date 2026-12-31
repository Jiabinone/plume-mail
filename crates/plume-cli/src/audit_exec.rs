#![forbid(unsafe_code)]

use std::io::Write;

use plume_core::DomainTrustPolicy;
use plume_protocol::{
    SecurityDeletePolicyParams, SecurityListPoliciesParams, SecurityUpsertPolicyParams,
};
use serde::Serialize;
use serde_json::{Value, json};

use crate::audit::{
    AuditFormat, DomainPolicyLevelArg, SecurityPolicyAction, normalize_policy_domain,
    render_audit_markdown, render_audit_text,
};
use crate::audit_rpc::{call_rpc_serializing, call_rpc_typed, emit_io_error, fetch_audit_report};
use crate::commands::{CliArgs, ExitCode};

const MIN_AUDIT_LIMIT: usize = 1;
const MAX_AUDIT_LIMIT: usize = 500;
const MIN_TOP_TRACKERS: usize = 1;
const MAX_TOP_TRACKERS: usize = 50;

pub(crate) async fn run_audit(
    args: &CliArgs,
    account: Option<&str>,
    limit: usize,
    top_trackers: usize,
    format: AuditFormat,
    fail_on_high: bool,
) -> i32 {
    run_audit_with_io(
        args,
        account,
        limit,
        top_trackers,
        format,
        fail_on_high,
        &mut std::io::stdout(),
        &mut std::io::stderr(),
    )
    .await
}

#[allow(clippy::too_many_arguments)]
pub(crate) async fn run_audit_with_io<W: Write, E: Write>(
    args: &CliArgs,
    account: Option<&str>,
    limit: usize,
    top_trackers: usize,
    format: AuditFormat,
    fail_on_high: bool,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let clamped_limit = limit.clamp(MIN_AUDIT_LIMIT, MAX_AUDIT_LIMIT);
    let clamped_top = top_trackers.clamp(MIN_TOP_TRACKERS, MAX_TOP_TRACKERS);
    let account_id = match account {
        Some(raw) if raw.trim().is_empty() => {
            return emit_io_error(
                args.json,
                ExitCode::Usage as i32,
                "--account must not be empty",
                out,
                err,
            );
        }
        Some(raw) => Some(raw.trim().to_owned()),
        None => None,
    };

    let report =
        match fetch_audit_report(args, account_id, clamped_limit, clamped_top, out, err).await {
            Ok(r) => r,
            Err(code) => return code,
        };
    let write_code = emit_json_or_text(args.json, &report, out, err, || match format {
        AuditFormat::Text => render_audit_text(&report),
        AuditFormat::Markdown => render_audit_markdown(&report),
    });
    if write_code != ExitCode::Ok as i32 {
        return write_code;
    }
    report.exit_code(fail_on_high)
}

pub(crate) async fn run_security_policy(args: &CliArgs, action: &SecurityPolicyAction) -> i32 {
    run_security_policy_with_io(args, action, &mut std::io::stdout(), &mut std::io::stderr()).await
}

pub(crate) async fn run_security_policy_with_io<W: Write, E: Write>(
    args: &CliArgs,
    action: &SecurityPolicyAction,
    out: &mut W,
    err: &mut E,
) -> i32 {
    match action {
        SecurityPolicyAction::List { level } => {
            let params = SecurityListPoliciesParams {
                level: level.map(DomainPolicyLevelArg::to_domain_trust_level),
            };
            let policies: Vec<DomainTrustPolicy> = match call_rpc_typed(
                args,
                "security.list_policies",
                params,
                "invalid policies payload from daemon",
                out,
                err,
            )
            .await
            {
                Ok(v) => v,
                Err(code) => return code,
            };
            emit_json_or_text(args.json, &policies, out, err, || {
                format_policies_human(&policies)
            })
        }
        SecurityPolicyAction::Set {
            domain,
            level,
            note,
        } => {
            let norm_domain = match normalize_policy_domain(domain) {
                Ok(d) => d,
                Err(msg) => {
                    return emit_io_error(args.json, ExitCode::Usage as i32, &msg, out, err);
                }
            };
            let params = SecurityUpsertPolicyParams {
                domain: norm_domain,
                level: level.to_domain_trust_level(),
                note: note.clone(),
            };
            let policy: DomainTrustPolicy = match call_rpc_typed(
                args,
                "security.upsert_policy",
                params,
                "invalid policy payload from daemon",
                out,
                err,
            )
            .await
            {
                Ok(v) => v,
                Err(code) => return code,
            };
            emit_json_or_text(args.json, &policy, out, err, || {
                if policy.note.trim().is_empty() {
                    format!(
                        "Policy set: {} -> {}\n",
                        policy.domain,
                        policy.level.as_str()
                    )
                } else {
                    format!(
                        "Policy set: {} -> {} ({})\n",
                        policy.domain,
                        policy.level.as_str(),
                        policy.note
                    )
                }
            })
        }
        SecurityPolicyAction::Delete { domain } => {
            let norm_domain = match normalize_policy_domain(domain) {
                Ok(d) => d,
                Err(msg) => {
                    return emit_io_error(args.json, ExitCode::Usage as i32, &msg, out, err);
                }
            };
            let params = SecurityDeletePolicyParams {
                domain: norm_domain.clone(),
            };
            let resp = match call_rpc_serializing(args, "security.delete_policy", params, out, err)
                .await
            {
                Ok(v) => v,
                Err(code) => return code,
            };
            let deleted = resp
                .get("deleted")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let out_val = json!({ "domain": norm_domain, "deleted": deleted });
            emit_json_or_text(args.json, &out_val, out, err, || {
                if deleted {
                    format!("Deleted policy for {norm_domain}\n")
                } else {
                    format!("No policy found for {norm_domain}\n")
                }
            })
        }
    }
}

fn format_policies_human(policies: &[DomainTrustPolicy]) -> String {
    if policies.is_empty() {
        return "No domain trust policies configured.\n".to_owned();
    }
    let mut s = String::new();
    for p in policies {
        if p.note.trim().is_empty() {
            s.push_str(&format!("{}\t[{}]\n", p.domain, p.level.as_str()));
        } else {
            s.push_str(&format!(
                "{}\t[{}]\t{}\n",
                p.domain,
                p.level.as_str(),
                p.note
            ));
        }
    }
    s
}

fn emit_json_or_text<T: Serialize, W: Write, E: Write>(
    json_mode: bool,
    val: &T,
    out: &mut W,
    err: &mut E,
    human_fn: impl FnOnce() -> String,
) -> i32 {
    if json_mode {
        match serde_json::to_string_pretty(val) {
            Ok(s) => {
                let _ = writeln!(out, "{s}");
                ExitCode::Ok as i32
            }
            Err(e) => emit_io_error(
                true,
                ExitCode::RemoteError as i32,
                &format!("serialize json output: {e}"),
                out,
                err,
            ),
        }
    } else {
        let _ = write!(out, "{}", human_fn());
        ExitCode::Ok as i32
    }
}
