use crate::commands::{CliArgs, ExitCode};
pub use crate::event_stream::SseDecoder;
use crate::event_stream::{EventStream, check_subscribe_ack};
use serde_json::Value;
use std::sync::Arc;
use tokio::io::AsyncWriteExt;
use tokio::sync::Semaphore;
use tokio::task::JoinSet;

/// Default upper bound on concurrently running `plume watch --exec` hook subprocesses.
pub const DEFAULT_MAX_CONCURRENT_HOOKS: usize = 8;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WatchOptions {
    pub event: Vec<String>,
    pub account: Option<String>,
    pub from: Option<String>,
    pub contains: Option<String>,
    pub once: bool,
    pub limit: Option<usize>,
    pub timeout_secs: Option<u64>,
    pub exec: Option<String>,
    pub exec_timeout_secs: u64,
    pub quiet: bool,
    pub max_concurrent_hooks: usize,
}

impl Default for WatchOptions {
    fn default() -> Self {
        Self {
            event: Vec::new(),
            account: None,
            from: None,
            contains: None,
            once: false,
            limit: None,
            timeout_secs: None,
            exec: None,
            exec_timeout_secs: 15,
            quiet: false,
            max_concurrent_hooks: DEFAULT_MAX_CONCURRENT_HOOKS,
        }
    }
}

impl WatchOptions {
    pub fn effective_limit(&self) -> Result<Option<usize>, (i32, String)> {
        if self.limit == Some(0) {
            return Err(watch_err(ExitCode::Usage, "--limit must be greater than 0"));
        }
        Ok(if self.once { Some(1) } else { self.limit })
    }
}

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct EventMeta {
    pub event_type: Option<String>,
    pub account_id: Option<String>,
    pub message_id: Option<String>,
    pub otp_code: Option<String>,
    pub from_candidates: Vec<String>,
    pub text_candidates: Vec<String>,
}

impl EventMeta {
    pub fn from_value(val: &Value) -> Self {
        let mut meta = Self {
            event_type: extract_event_type(val),
            ..Self::default()
        };
        let roots = collect_payload_roots(val);
        meta.account_id = first_str(&roots, &["account_id", "account"]);
        meta.message_id = first_str(&roots, &["message_id"]).or_else(|| {
            roots
                .iter()
                .filter_map(|r| r.get("message"))
                .find_map(|m| non_empty_str(m.get("id")))
        });
        meta.otp_code = first_str(&roots, &["otp_code", "otp", "code"]);

        for root in &roots {
            for key in ["from", "sender", "from_addr"] {
                if let Some(v) = root.get(key) {
                    push_from_value(v, &mut meta.from_candidates);
                }
            }
            for key in [
                "subject",
                "snippet",
                "text_body",
                "otp_code",
                "code",
                "service",
                "error",
            ] {
                if let Some(s) = non_empty_str(root.get(key)) {
                    meta.text_candidates.push(s);
                }
            }
        }
        meta
    }
}

fn watch_err(code: ExitCode, msg: impl Into<String>) -> (i32, String) {
    (code as i32, msg.into())
}

fn non_empty_str(val: Option<&Value>) -> Option<String> {
    val.and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

fn extract_event_type(val: &Value) -> Option<String> {
    for key in ["event", "type", "kind"] {
        if let Some(s) = non_empty_str(val.get(key)) {
            return Some(s);
        }
    }
    if let Some(obj) = val.as_object()
        && obj.len() == 1
        && let Some((k, _)) = obj.iter().next()
        && !k.trim().is_empty()
    {
        return Some(k.trim().to_owned());
    }
    None
}

fn collect_payload_roots(val: &Value) -> Vec<&Value> {
    let mut roots = vec![val];
    if let Some(obj) = val.as_object()
        && obj.len() == 1
        && let Some((_, inner)) = obj.iter().next()
        && inner.is_object()
    {
        roots.push(inner);
    }
    let base_len = roots.len();
    for i in 0..base_len {
        for subkey in ["message", "record", "item"] {
            if let Some(sub) = roots[i].get(subkey)
                && sub.is_object()
            {
                roots.push(sub);
            }
        }
    }
    roots
}

fn first_str(roots: &[&Value], keys: &[&str]) -> Option<String> {
    roots
        .iter()
        .find_map(|r| keys.iter().find_map(|k| non_empty_str(r.get(*k))))
}

fn push_from_value(val: &Value, out: &mut Vec<String>) {
    if let Some(s) = non_empty_str(Some(val)) {
        out.push(s);
        return;
    }
    if let Some(obj) = val.as_object() {
        let name = non_empty_str(obj.get("name"));
        let addr = non_empty_str(obj.get("address"));
        if let Some(n) = &name {
            out.push(n.clone());
        }
        if let Some(a) = &addr {
            out.push(a.clone());
        }
        if let (Some(n), Some(a)) = (name, addr) {
            out.push(format!("{n} <{a}>"));
        }
    }
}

#[derive(Debug, Clone, Default)]
pub struct WatchMatcher {
    events: Vec<String>,
    account: Option<String>,
    from_substr: Option<String>,
    contains_substr: Option<String>,
}

fn clean_opt(val: &Option<String>, lowercase: bool) -> Option<String> {
    val.as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(|s| {
            if lowercase {
                s.to_lowercase()
            } else {
                s.to_owned()
            }
        })
}

impl WatchMatcher {
    pub fn from_options(opts: &WatchOptions) -> Self {
        let events = opts
            .event
            .iter()
            .flat_map(|item| item.split(','))
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_lowercase)
            .collect();
        Self {
            events,
            account: clean_opt(&opts.account, false),
            from_substr: clean_opt(&opts.from, true),
            contains_substr: clean_opt(&opts.contains, true),
        }
    }

    pub fn matches(&self, meta: &EventMeta, val: &Value, raw_json: &str) -> bool {
        if !self.events.is_empty() {
            let Some(actual) = meta.event_type.as_deref() else {
                return false;
            };
            let actual_lower = actual.to_lowercase();
            if !self
                .events
                .iter()
                .any(|exp| event_type_matches(exp, &actual_lower))
            {
                return false;
            }
        }
        if let Some(expected_account) = &self.account
            && meta.account_id.as_deref() != Some(expected_account.as_str())
        {
            return false;
        }
        if let Some(needle) = &self.from_substr
            && !meta
                .from_candidates
                .iter()
                .any(|c| c.to_lowercase().contains(needle))
        {
            return false;
        }
        if let Some(needle) = &self.contains_substr {
            let text_ok = meta
                .text_candidates
                .iter()
                .any(|t| t.to_lowercase().contains(needle))
                || raw_json.to_lowercase().contains(needle)
                || serde_json::to_string(val).is_ok_and(|s| s.to_lowercase().contains(needle));
            if !text_ok {
                return false;
            }
        }
        true
    }
}

fn event_type_matches(expected_lower: &str, actual_lower: &str) -> bool {
    if expected_lower == actual_lower {
        return true;
    }
    match expected_lower {
        "otp_detected" => actual_lower == "verification_code_detected",
        "sync_status" => actual_lower == "sync_progress" || actual_lower == "account_state_changed",
        _ => false,
    }
}

pub async fn run_watch(args: &CliArgs, opts: &WatchOptions) -> i32 {
    let mut stdout = std::io::stdout();
    let mut stderr = std::io::stderr();
    run_watch_with_io(args, opts, &mut stdout, &mut stderr).await
}

pub(crate) async fn run_watch_with_io<W, E>(
    args: &CliArgs,
    opts: &WatchOptions,
    out: &mut W,
    err: &mut E,
) -> i32
where
    W: std::io::Write,
    E: std::io::Write,
{
    let target_limit = match opts.effective_limit() {
        Ok(lim) => lim,
        Err((code, msg)) => {
            let _ = writeln!(err, "error: {msg}");
            return code;
        }
    };
    let mut source = match EventStream::connect(args).await {
        Ok(src) => src,
        Err((code, msg)) => {
            let _ = writeln!(err, "error: {msg}");
            return code;
        }
    };

    let matcher = WatchMatcher::from_options(opts);
    let deadline = opts
        .timeout_secs
        .map(|secs| tokio::time::Instant::now() + std::time::Duration::from_secs(secs));
    let mut matched_count = 0usize;
    let mut hook_tasks: JoinSet<Result<(), String>> = JoinSet::new();
    let hook_semaphore = Arc::new(Semaphore::new(opts.max_concurrent_hooks.max(1)));

    let exit_code = loop {
        tokio::select! {
            _ = wait_until(deadline), if deadline.is_some() => break ExitCode::Timeout as i32,
            Some(joined) = hook_tasks.join_next(), if !hook_tasks.is_empty() => {
                report_hook_join(joined, err);
            }
            frame_res = source.next_frame() => {
                match process_frame(frame_res, source.sub_id(), &matcher, opts, out, err, &mut hook_tasks, &hook_semaphore) {
                    FrameOutcome::Continue => {}
                    FrameOutcome::Matched => {
                        matched_count += 1;
                        if target_limit.is_some_and(|lim| matched_count >= lim) {
                            break ExitCode::Ok as i32;
                        }
                    }
                    FrameOutcome::Exit(code) => break code,
                }
            }
        }
    };

    if exit_code == ExitCode::Timeout as i32 {
        hook_tasks.abort_all();
    } else {
        while let Some(joined) = hook_tasks.join_next().await {
            report_hook_join(joined, err);
        }
    }
    exit_code
}

enum FrameOutcome {
    Continue,
    Matched,
    Exit(i32),
}

#[allow(clippy::too_many_arguments)]
fn process_frame<W: std::io::Write, E: std::io::Write>(
    frame_res: Result<Option<String>, (i32, String)>,
    sub_id: Option<&str>,
    matcher: &WatchMatcher,
    opts: &WatchOptions,
    out: &mut W,
    err: &mut E,
    hook_tasks: &mut JoinSet<Result<(), String>>,
    hook_semaphore: &Arc<Semaphore>,
) -> FrameOutcome {
    let raw_frame = match frame_res {
        Ok(None) => return FrameOutcome::Exit(ExitCode::Ok as i32),
        Err((code, msg)) => {
            let _ = writeln!(err, "error: {msg}");
            return FrameOutcome::Exit(code);
        }
        Ok(Some(raw)) if raw.trim().is_empty() => return FrameOutcome::Continue,
        Ok(Some(raw)) => raw,
    };

    let val: Value = match serde_json::from_str(&raw_frame) {
        Ok(v) => v,
        Err(e) => {
            let _ = writeln!(err, "warning: skipping invalid json event frame: {e}");
            return FrameOutcome::Continue;
        }
    };

    if let Some(sid) = sub_id
        && let Some(res) = check_subscribe_ack(sid, &val)
    {
        return match res {
            Ok(()) => FrameOutcome::Continue,
            Err((code, msg)) => {
                let _ = writeln!(err, "error: {msg}");
                FrameOutcome::Exit(code)
            }
        };
    }

    let meta = EventMeta::from_value(&val);
    if !matcher.matches(&meta, &val, &raw_frame) {
        return FrameOutcome::Continue;
    }

    let out_line = if raw_frame.contains('\n') {
        serde_json::to_string(&val).unwrap_or(raw_frame)
    } else {
        raw_frame
    };

    if !opts.quiet
        && let Err(e) = writeln!(out, "{out_line}").and_then(|_| out.flush())
    {
        let _ = writeln!(err, "error: failed writing watch output: {e}");
        return FrameOutcome::Exit(ExitCode::RemoteError as i32);
    }

    if let Some(cmd) = &opts.exec {
        let cmd_owned = cmd.clone();
        let json_owned = out_line;
        let exec_timeout = opts.exec_timeout_secs;
        let sem = Arc::clone(hook_semaphore);
        hook_tasks.spawn(async move {
            let Ok(_permit) = sem.acquire_owned().await else {
                return Ok(());
            };
            run_exec_hook(&cmd_owned, &meta, &json_owned, exec_timeout).await
        });
    }
    FrameOutcome::Matched
}

async fn wait_until(deadline: Option<tokio::time::Instant>) {
    match deadline {
        Some(ts) => tokio::time::sleep_until(ts).await,
        None => std::future::pending::<()>().await,
    }
}

fn report_hook_join<E: std::io::Write>(
    joined: Result<Result<(), String>, tokio::task::JoinError>,
    err: &mut E,
) {
    match joined {
        Ok(Ok(())) => {}
        Ok(Err(msg)) => {
            let _ = writeln!(err, "warning: {msg}");
        }
        Err(e) if !e.is_cancelled() => {
            let _ = writeln!(err, "warning: hook task panicked: {e}");
        }
        Err(_) => {}
    }
}

async fn run_exec_hook(
    cmd: &str,
    meta: &EventMeta,
    raw_json: &str,
    timeout_secs: u64,
) -> Result<(), String> {
    #[cfg(unix)]
    let mut command = {
        let mut c = tokio::process::Command::new("sh");
        c.arg("-c").arg(cmd);
        c
    };
    #[cfg(not(unix))]
    let mut command = {
        let mut c = tokio::process::Command::new("cmd");
        c.arg("/C").arg(cmd);
        c
    };

    command
        .stdin(std::process::Stdio::piped())
        .kill_on_drop(true)
        .env("PLUME_EVENT_TYPE", meta.event_type.as_deref().unwrap_or(""))
        .env(
            "PLUME_EVENT_ACCOUNT",
            meta.account_id.as_deref().unwrap_or(""),
        )
        .env(
            "PLUME_EVENT_MESSAGE_ID",
            meta.message_id.as_deref().unwrap_or(""),
        )
        .env("PLUME_EVENT_OTP", meta.otp_code.as_deref().unwrap_or(""))
        .env("PLUME_EVENT_JSON", raw_json);

    let mut child = command
        .spawn()
        .map_err(|e| format!("failed spawning hook `{cmd}`: {e}"))?;
    let mut stdin_opt = child.stdin.take();
    let payload = format!("{raw_json}\n");

    let wait_fut = async {
        if let Some(mut stdin) = stdin_opt.take() {
            let _ = stdin.write_all(payload.as_bytes()).await;
            let _ = stdin.shutdown().await;
        }
        child.wait().await
    };

    match tokio::time::timeout(std::time::Duration::from_secs(timeout_secs), wait_fut).await {
        Ok(Ok(status)) if status.success() => Ok(()),
        Ok(Ok(status)) => Err(format!("hook `{cmd}` exited with status {status}")),
        Ok(Err(e)) => Err(format!("hook `{cmd}` wait failed: {e}")),
        Err(_) => {
            let _ = child.kill().await;
            let _ = child.wait().await;
            Err(format!("hook `{cmd}` timed out after {timeout_secs}s"))
        }
    }
}
