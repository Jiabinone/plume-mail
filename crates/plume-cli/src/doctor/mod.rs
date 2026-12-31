#![forbid(unsafe_code)]

pub mod checks;
pub use checks::*;

#[cfg(test)]
mod tests;

use crate::commands::{CliArgs, CliCommand, ExitCode};
use crate::emit_cli_error;
use crate::rpc_client::call_rpc_ok;
use plume_core::{AccountInfo, OfflineQueueSnapshot, StorageBreakdown, SyncHealthReport};
use plume_protocol::DaemonStatus;
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use serde_json::json;
use std::path::{Path, PathBuf};
use std::time::Instant;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum CheckStatus {
    Pass,
    Warn,
    Fail,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum DoctorMode {
    Local,
    Remote,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DoctorCheck {
    pub id: String,
    pub category: String,
    pub status: CheckStatus,
    pub summary: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub detail: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub hint: Option<String>,
}

impl DoctorCheck {
    fn of(id: &str, category: &str, status: CheckStatus, summary: impl Into<String>) -> Self {
        Self {
            id: id.to_owned(),
            category: category.to_owned(),
            status,
            summary: summary.into(),
            detail: None,
            hint: None,
        }
    }

    pub(super) fn pass(id: &str, category: &str, summary: impl Into<String>) -> Self {
        Self::of(id, category, CheckStatus::Pass, summary)
    }

    pub(super) fn warn(id: &str, category: &str, summary: impl Into<String>) -> Self {
        Self::of(id, category, CheckStatus::Warn, summary)
    }

    pub(super) fn fail(id: &str, category: &str, summary: impl Into<String>) -> Self {
        Self::of(id, category, CheckStatus::Fail, summary)
    }

    pub(super) fn detail(mut self, detail: impl Into<String>) -> Self {
        self.detail = Some(detail.into());
        self
    }

    pub(super) fn hint(mut self, hint: impl Into<String>) -> Self {
        self.hint = Some(hint.into());
        self
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DoctorSummary {
    pub pass: usize,
    pub warn: usize,
    pub fail: usize,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DoctorReport {
    pub overall_status: CheckStatus,
    pub mode: DoctorMode,
    pub generated_at_ts: i64,
    pub summary: DoctorSummary,
    pub checks: Vec<DoctorCheck>,
}

impl DoctorReport {
    /// Aggregates check outcomes into summary counts and an overall status.
    pub fn from_checks(mode: DoctorMode, generated_at_ts: i64, checks: Vec<DoctorCheck>) -> Self {
        let (mut pass, mut warn, mut fail) = (0usize, 0usize, 0usize);
        for check in &checks {
            match check.status {
                CheckStatus::Pass => pass += 1,
                CheckStatus::Warn => warn += 1,
                CheckStatus::Fail => fail += 1,
            }
        }
        let overall_status = if fail > 0 {
            CheckStatus::Fail
        } else if warn > 0 {
            CheckStatus::Warn
        } else {
            CheckStatus::Pass
        };
        Self {
            overall_status,
            mode,
            generated_at_ts,
            summary: DoctorSummary { pass, warn, fail },
            checks,
        }
    }

    /// Computes CLI exit code (`0` pass, `1` fail, `2` warn under `--strict`).
    pub fn exit_code(&self, strict: bool) -> i32 {
        if self.summary.fail > 0 {
            1
        } else if strict && self.summary.warn > 0 {
            2
        } else {
            0
        }
    }
}

fn resolve_data_dir(data_dir: Option<&Path>) -> PathBuf {
    if let Some(dir) = data_dir {
        return dir.to_path_buf();
    }
    if let Ok(custom) = std::env::var("PLUME_HOME")
        && !custom.trim().is_empty()
    {
        return PathBuf::from(custom);
    }
    if let Ok(home) = std::env::var("HOME") {
        return PathBuf::from(home).join(".plume");
    }
    PathBuf::from(".plume")
}

async fn call_rpc_typed<T: DeserializeOwned>(args: &CliArgs, method: &str) -> Result<T, String> {
    let val = call_rpc_ok(args, method, json!({}))
        .await
        .map_err(|(_, msg)| msg)?;
    serde_json::from_value(val).map_err(|e| format!("decode {method} response: {e}"))
}

fn unwrap_rpc_check<T>(
    id: &str,
    category: &str,
    res: Result<T, String>,
    eval: impl FnOnce(&T) -> DoctorCheck,
) -> DoctorCheck {
    match res {
        Ok(val) => eval(&val),
        Err(err) => DoctorCheck::fail(id, category, format!("RPC check failed: {err}"))
            .hint("verify daemon health and RPC compatibility"),
    }
}

fn check_mcp_readiness(args: &CliArgs, mode: DoctorMode, daemon_reachable: bool) -> DoctorCheck {
    let exe_ok = std::env::current_exe().ok().is_some_and(|p| p.exists());
    let cfg_cmd = if let Some(url) = args.url.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
        format!("plume --url {url} mcp --print-config claude")
    } else if let Some(sock) = &args.socket {
        format!(
            "plume --socket {} mcp --print-config claude",
            sock.display()
        )
    } else {
        "plume mcp --print-config claude".to_owned()
    };
    let hint = format!("run `{cfg_cmd}` for ready-to-paste client config");

    if !exe_ok {
        return DoctorCheck::warn(
            "mcp.readiness",
            "mcp",
            "could not resolve current `plume` executable path",
        )
        .hint(hint);
    }
    if mode == DoctorMode::Remote {
        let valid_url = args
            .url
            .as_deref()
            .and_then(|u| url::Url::parse(u.trim()).ok())
            .is_some_and(|u| matches!(u.scheme(), "http" | "https"));
        if !valid_url {
            let mut chk = DoctorCheck::fail(
                "mcp.readiness",
                "mcp",
                "invalid remote --url for MCP bridge",
            )
            .hint("provide a valid http:// or https:// base URL");
            if let Some(u) = &args.url {
                chk = chk.detail(u.clone());
            }
            return chk;
        }
        if let Some(tf) = &args.token_file
            && !tf.exists()
        {
            return DoctorCheck::fail(
                "mcp.readiness",
                "mcp",
                format!("MCP remote token file missing: {}", tf.display()),
            )
            .hint(hint);
        }
    }
    if !daemon_reachable {
        return DoctorCheck::warn(
            "mcp.readiness",
            "mcp",
            "plume binary ready, but target daemon is unreachable",
        )
        .hint(hint);
    }
    DoctorCheck::pass(
        "mcp.readiness",
        "mcp",
        "ready for native `plume mcp` stdio integration",
    )
    .hint(hint)
}

async fn check_daemon_connectivity(
    args: &CliArgs,
    mode: DoctorMode,
    sock_path: &Path,
) -> (DoctorCheck, bool) {
    #[cfg(unix)]
    let sock_perm_warn: Option<(u32, PathBuf)> = (mode == DoctorMode::Local)
        .then(|| std::fs::metadata(sock_path).ok())
        .flatten()
        .and_then(|m| {
            let mode_bits = checks::unix_mode(&m);
            checks::has_group_or_other_perms(mode_bits)
                .then(|| (mode_bits, sock_path.to_path_buf()))
        });
    #[cfg(not(unix))]
    let sock_perm_warn: Option<(u32, PathBuf)> = None;

    let target = args
        .url
        .clone()
        .unwrap_or_else(|| sock_path.display().to_string());
    let started = Instant::now();
    if let Err((_, msg)) = call_rpc_ok(args, "ping", json!({})).await {
        let hint = if mode == DoctorMode::Local {
            let home = sock_path.parent().unwrap_or_else(|| Path::new(".plume"));
            format!(
                "start the local daemon with `plume daemon --home \"{}\"`",
                home.display()
            )
        } else {
            "verify --url, --token-file, and remote Plume HTTP server status".to_owned()
        };
        return (
            DoctorCheck::fail(
                "daemon.connectivity",
                "daemon",
                format!("daemon unreachable ({target})"),
            )
            .detail(msg)
            .hint(hint),
            false,
        );
    }

    let status_res = call_rpc_typed::<DaemonStatus>(args, "status").await;
    let latency_ms = started.elapsed().as_millis();
    match status_res {
        Ok(st) => {
            let detail = format!(
                "endpoint={target}, demo_mode={}, uptime={}s, unread={}",
                st.demo_mode, st.uptime_secs, st.total_unread
            );
            let chk = if let Some((bits, path)) = sock_perm_warn {
                DoctorCheck::warn(
                    "daemon.connectivity",
                    "daemon",
                    format!(
                        "daemon reachable (v{}, pid {}, {} ms), but socket permissions {:04o} are broader than 0600",
                        st.version, st.pid, latency_ms, bits
                    ),
                )
                .hint(format!("run `chmod 600 \"{}\"`", path.display()))
            } else {
                DoctorCheck::pass(
                    "daemon.connectivity",
                    "daemon",
                    format!(
                        "daemon reachable (v{}, pid {}, {} ms)",
                        st.version, st.pid, latency_ms
                    ),
                )
            };
            (chk.detail(detail), true)
        }
        Err(err) => (
            DoctorCheck::fail(
                "daemon.connectivity",
                "daemon",
                format!("daemon ping succeeded but `status` failed ({latency_ms} ms)"),
            )
            .detail(err)
            .hint("restart daemon to ensure matching protocol version"),
            false,
        ),
    }
}

/// Runs full-stack local or remote diagnostics and returns a structured [`DoctorReport`].
pub async fn diagnose(args: &CliArgs, data_dir: Option<&Path>) -> DoctorReport {
    let mode = if args
        .url
        .as_deref()
        .map(str::trim)
        .is_some_and(|s| !s.is_empty())
    {
        DoctorMode::Remote
    } else {
        DoctorMode::Local
    };
    let resolved_data_dir = resolve_data_dir(data_dir);
    let sock_path = args
        .socket
        .clone()
        .unwrap_or_else(|| resolved_data_dir.join("plume.sock"));
    let rpc_args = CliArgs {
        json: args.json,
        socket: (mode == DoctorMode::Local).then(|| sock_path.clone()),
        url: args.url.clone(),
        token_file: args.token_file.clone(),
        command: CliCommand::Ping,
    };

    let mut checks = Vec::with_capacity(8);
    if mode == DoctorMode::Local {
        checks.push(check_data_dir(&resolved_data_dir));
        checks.push(check_vault_permissions(&resolved_data_dir));
    } else {
        let mut env_chk = DoctorCheck::pass(
            "env.data_dir",
            "environment",
            "remote HTTP mode (local data directory not required)",
        );
        if let Some(u) = &args.url {
            env_chk = env_chk.detail(u.clone());
        }
        checks.push(env_chk);
        checks.push(check_remote_token_permissions(args.token_file.as_deref()));
    }

    let (conn_check, reachable) = check_daemon_connectivity(&rpc_args, mode, &sock_path).await;
    checks.push(conn_check);

    if reachable {
        let (accts_res, sync_res, queue_res, storage_res) = tokio::join!(
            call_rpc_typed::<Vec<AccountInfo>>(&rpc_args, "accounts.list"),
            call_rpc_typed::<SyncHealthReport>(&rpc_args, "sync.health"),
            call_rpc_typed::<OfflineQueueSnapshot>(&rpc_args, "offline_queue.list"),
            call_rpc_typed::<StorageBreakdown>(&rpc_args, "storage.stats"),
        );
        checks.push(unwrap_rpc_check(
            "accounts.configured",
            "accounts",
            accts_res,
            |v| evaluate_accounts(v),
        ));
        checks.push(unwrap_rpc_check(
            "sync.health",
            "sync",
            sync_res,
            evaluate_sync_health,
        ));
        checks.push(unwrap_rpc_check(
            "offline_queue.backlog",
            "offline_queue",
            queue_res,
            evaluate_offline_queue,
        ));
        checks.push(unwrap_rpc_check(
            "storage.sqlite_health",
            "storage",
            storage_res,
            evaluate_storage_health,
        ));
    } else {
        for (id, cat) in [
            ("accounts.configured", "accounts"),
            ("sync.health", "sync"),
            ("offline_queue.backlog", "offline_queue"),
            ("storage.sqlite_health", "storage"),
        ] {
            checks.push(
                DoctorCheck::warn(id, cat, "skipped: daemon unreachable")
                    .hint("resolve daemon connectivity and re-run `plume doctor`"),
            );
        }
    }

    checks.push(check_mcp_readiness(&rpc_args, mode, reachable));
    let ts = time::OffsetDateTime::now_utc().unix_timestamp();
    DoctorReport::from_checks(mode, ts, checks)
}

pub fn print_doctor_human(report: &DoctorReport) {
    let mode_label = if report.mode == DoctorMode::Local {
        "local"
    } else {
        "remote"
    };
    println!("Plume Mail Doctor ({mode_label} mode)");
    for chk in &report.checks {
        let tag = match chk.status {
            CheckStatus::Pass => "[PASS]",
            CheckStatus::Warn => "[WARN]",
            CheckStatus::Fail => "[FAIL]",
        };
        println!("  {tag} {}: {}", chk.id, chk.summary);
        if let Some(detail) = &chk.detail {
            println!("         detail: {detail}");
        }
        if let Some(hint) = &chk.hint {
            println!("         hint: {hint}");
        }
    }
    let overall = match report.overall_status {
        CheckStatus::Pass => "PASS",
        CheckStatus::Warn => "WARN",
        CheckStatus::Fail => "FAIL",
    };
    println!(
        "Summary: {} passed, {} warnings, {} failed | Overall: {overall}",
        report.summary.pass, report.summary.warn, report.summary.fail
    );
}

pub async fn run_doctor(args: &CliArgs, strict: bool, data_dir: Option<&Path>) -> i32 {
    let report = diagnose(args, data_dir).await;
    if args.json {
        match crate::format_pretty_json(&report) {
            Ok(s) => println!("{s}"),
            Err(e) => return emit_cli_error(true, ExitCode::RemoteError as i32, &e),
        }
    } else {
        print_doctor_human(&report);
    }
    report.exit_code(strict)
}
