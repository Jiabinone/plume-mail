use crate::commands::{CliArgs, ExitCode};
use crate::event_stream::{EventStream, check_subscribe_ack};
use crate::rpc_client::call_rpc_ok;
use clap::Args;
use plume_core::EmailAddress;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::io::Write;
use std::process::{Command, Stdio};
use std::time::Duration;

pub const DEFAULT_WAIT_TIMEOUT_SECS: u64 = 60;
pub const MAX_WAIT_TIMEOUT_SECS: u64 = 3600;
pub const DEFAULT_OTP_LIMIT: usize = 10;
pub const MAX_OTP_LIMIT: usize = 50;

/// Arguments for `plume otp`.
#[derive(Debug, Clone, Args, PartialEq, Eq)]
pub struct OtpCommandArgs {
    /// Filter by service name, sender address, or subject (case-insensitive substring)
    #[arg(long)]
    pub service: Option<String>,
    /// Exclude codes older than this many seconds
    #[arg(long)]
    pub max_age: Option<u64>,
    /// Select only the single newest matching verification code
    #[arg(long)]
    pub latest: bool,
    /// Output only the bare verification code (implies --latest; exits with NotFound if none match)
    #[arg(long)]
    pub raw: bool,
    /// Copy the latest matching verification code to the system clipboard
    #[arg(long)]
    pub copy: bool,
    /// Wait for a newly arriving matching verification code if none currently match
    #[arg(long)]
    pub wait: bool,
    /// Skip pre-existing stored codes and wait only for a newly arrived otp_detected event
    #[arg(long)]
    pub fresh_only: bool,
    /// Maximum seconds to wait in --wait mode (1..=3600)
    #[arg(long, default_value_t = DEFAULT_WAIT_TIMEOUT_SECS)]
    pub timeout: u64,
    /// Maximum number of codes to show in list mode (1..=50)
    #[arg(long, default_value_t = DEFAULT_OTP_LIMIT)]
    pub limit: usize,
}

impl Default for OtpCommandArgs {
    fn default() -> Self {
        Self {
            service: None,
            max_age: None,
            latest: false,
            raw: false,
            copy: false,
            wait: false,
            fresh_only: false,
            timeout: DEFAULT_WAIT_TIMEOUT_SECS,
            limit: DEFAULT_OTP_LIMIT,
        }
    }
}

/// Normalized OTP record returned by `plume otp`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OtpEntry {
    pub message_id: String,
    pub account_id: String,
    pub code: String,
    pub service: Option<String>,
    pub from: EmailAddress,
    pub subject: String,
    pub date_ts: i64,
}

#[derive(Serialize)]
struct OtpListJson<'a> {
    count: usize,
    otps: &'a [OtpEntry],
    copied: bool,
}

#[derive(Serialize)]
struct OtpSingleJson<'a> {
    otp: &'a OtpEntry,
    copied: bool,
}

/// Abstraction over system clipboard writes for testability without spawning OS tools.
pub trait ClipboardWriter {
    fn copy_text(&mut self, text: &str) -> Result<(), String>;
}

/// Production clipboard writer using native OS tools without invoking a shell.
#[derive(Debug, Default, Clone, Copy)]
pub struct SystemClipboard;

impl ClipboardWriter for SystemClipboard {
    fn copy_text(&mut self, text: &str) -> Result<(), String> {
        #[cfg(target_os = "macos")]
        {
            run_clipboard_cmd("pbcopy", &[], text)
        }
        #[cfg(all(unix, not(target_os = "macos")))]
        {
            let candidates: [(&str, &[&str]); 3] = [
                ("wl-copy", &[]),
                ("xclip", &["-selection", "clipboard"]),
                ("xsel", &["--clipboard", "--input"]),
            ];
            let mut errs = Vec::new();
            for (bin, args) in candidates {
                match run_clipboard_cmd(bin, args, text) {
                    Ok(()) => return Ok(()),
                    Err(e) => errs.push(format!("{bin}: {e}")),
                }
            }
            Err(format!("clipboard copy failed ({})", errs.join("; ")))
        }
        #[cfg(not(unix))]
        {
            let _ = text;
            Err("clipboard copy is not supported on this platform".to_owned())
        }
    }
}

#[cfg(unix)]
pub(crate) fn run_clipboard_cmd(bin: &str, args: &[&str], text: &str) -> Result<(), String> {
    let mut child = Command::new(bin)
        .args(args)
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| format!("failed to launch {bin}: {e}"))?;
    if let Some(mut stdin) = child.stdin.take() {
        stdin
            .write_all(text.as_bytes())
            .map_err(|e| format!("failed writing to {bin} stdin: {e}"))?;
    }
    let output = child
        .wait_with_output()
        .map_err(|e| format!("failed waiting for {bin}: {e}"))?;
    if output.status.success() {
        return Ok(());
    }
    let stderr = String::from_utf8_lossy(&output.stderr).trim().to_owned();
    if stderr.is_empty() {
        Err(format!("{bin} exited with status {}", output.status))
    } else {
        Err(format!("{bin} failed: {stderr}"))
    }
}

fn non_empty_str(val: Option<&Value>) -> Option<String> {
    val.and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

fn parse_email_from_str(raw: &str) -> EmailAddress {
    let trimmed = raw.trim();
    if let Some((left, right)) = trimmed.rsplit_once('<')
        && let Some(addr) = right.strip_suffix('>')
        && !addr.trim().is_empty()
    {
        let name_trimmed = left.trim().trim_matches('"');
        let name = (!name_trimmed.is_empty()).then(|| name_trimmed.to_owned());
        return EmailAddress::new(name, addr.trim());
    }
    EmailAddress::new(None, trimmed)
}

fn parse_email_address(val: &Value) -> EmailAddress {
    for key in ["from", "sender"] {
        if let Some(v) = val.get(key) {
            if let Some(obj) = v.as_object() {
                return EmailAddress {
                    name: non_empty_str(obj.get("name")),
                    address: non_empty_str(obj.get("address")).unwrap_or_default(),
                };
            }
            if let Some(s) = non_empty_str(Some(v)) {
                return parse_email_from_str(&s);
            }
        }
    }
    for key in ["sender_addr", "from_addr"] {
        if let Some(s) = non_empty_str(val.get(key)) {
            return parse_email_from_str(&s);
        }
    }
    EmailAddress::new(None, "")
}

/// Parses a single OTP JSON object from `otp.list` or `otp_detected` event payloads.
pub fn parse_otp_entry_from_value(val: &Value) -> Result<OtpEntry, String> {
    if !val.is_object() {
        return Err("otp entry must be a json object".to_owned());
    }
    let code = ["code", "otp_code", "otp"]
        .into_iter()
        .find_map(|k| non_empty_str(val.get(k)))
        .ok_or_else(|| "otp entry is missing verification code".to_owned())?;
    Ok(OtpEntry {
        message_id: ["message_id", "id"]
            .into_iter()
            .find_map(|k| non_empty_str(val.get(k)))
            .unwrap_or_default(),
        account_id: ["account_id", "account"]
            .into_iter()
            .find_map(|k| non_empty_str(val.get(k)))
            .unwrap_or_default(),
        code,
        service: ["service", "otp_service"]
            .into_iter()
            .find_map(|k| non_empty_str(val.get(k))),
        from: parse_email_address(val),
        subject: non_empty_str(val.get("subject")).unwrap_or_default(),
        date_ts: val
            .get("date_ts")
            .or_else(|| val.get("received_at_ts"))
            .and_then(Value::as_i64)
            .unwrap_or(0),
    })
}

/// Parses the `otp.list` RPC result JSON into normalized `OtpEntry` items.
pub fn parse_otp_list(val: &Value) -> Result<Vec<OtpEntry>, String> {
    let arr = val
        .as_array()
        .or_else(|| val.get("otps").and_then(Value::as_array))
        .or_else(|| val.get("items").and_then(Value::as_array))
        .ok_or_else(|| "invalid otp.list response from daemon".to_owned())?;
    arr.iter().map(parse_otp_entry_from_value).collect()
}

/// Extracts an `OtpEntry` when a daemon stream frame represents an `otp_detected` event.
pub fn parse_otp_event(val: &Value) -> Option<OtpEntry> {
    let (kind, root) = ["type", "event", "kind"]
        .into_iter()
        .find_map(|k| non_empty_str(val.get(k)).map(|t| (t, val)))
        .or_else(|| {
            let obj = val.as_object()?;
            (obj.len() == 1)
                .then(|| obj.iter().next())
                .flatten()
                .filter(|(k, _)| !k.trim().is_empty())
                .map(|(k, inner)| (k.trim().to_owned(), inner))
        })?;
    let normalized = kind.to_lowercase();
    if !matches!(
        normalized.as_str(),
        "verification_code_detected" | "otp_detected" | "verificationcodedetected"
    ) {
        return None;
    }
    let payload = root
        .get("record")
        .or_else(|| root.get("item"))
        .filter(|v| v.is_object())
        .unwrap_or(root);
    parse_otp_entry_from_value(payload).ok()
}

/// Case-insensitive substring check matching `service`, sender address/name, or `subject`.
pub fn matches_service(entry: &OtpEntry, query: Option<&str>) -> bool {
    let Some(needle) = query.map(str::trim).filter(|s| !s.is_empty()) else {
        return true;
    };
    let needle = needle.to_lowercase();
    entry
        .service
        .as_deref()
        .is_some_and(|s| s.to_lowercase().contains(&needle))
        || entry.from.address.to_lowercase().contains(&needle)
        || entry
            .from
            .name
            .as_deref()
            .is_some_and(|n| n.to_lowercase().contains(&needle))
        || entry.subject.to_lowercase().contains(&needle)
}

/// Filters OTP records by service query and max age, then sorts newest-first.
pub fn filter_and_sort_otps(
    entries: Vec<OtpEntry>,
    service: Option<&str>,
    max_age_secs: Option<u64>,
    now_ts: i64,
) -> Vec<OtpEntry> {
    let max_age_i64 = max_age_secs.map(|s| i64::try_from(s).unwrap_or(i64::MAX));
    let mut filtered: Vec<OtpEntry> = entries
        .into_iter()
        .filter(|e| {
            matches_service(e, service)
                && max_age_i64.is_none_or(|limit| now_ts.saturating_sub(e.date_ts).max(0) <= limit)
        })
        .collect();
    filtered.sort_by(|a, b| {
        b.date_ts
            .cmp(&a.date_ts)
            .then_with(|| a.message_id.cmp(&b.message_id))
    });
    filtered
}

/// Formats relative age (e.g. `2m ago`) deterministically against `now_ts`.
pub fn format_age(now_ts: i64, date_ts: i64) -> String {
    if date_ts <= 0 {
        return "unknown".to_owned();
    }
    let diff = now_ts.saturating_sub(date_ts).max(0);
    if diff < 60 {
        format!("{diff}s ago")
    } else if diff < 3600 {
        format!("{}m ago", diff / 60)
    } else if diff < 86_400 {
        format!("{}h ago", diff / 3600)
    } else {
        format!("{}d ago", diff / 86_400)
    }
}

fn format_sender_label(from: &EmailAddress) -> String {
    let addr = from.address.trim();
    match from.name.as_deref().map(str::trim) {
        Some(name) if !name.is_empty() && !addr.is_empty() => format!("{name} <{addr}>"),
        _ if !addr.is_empty() => addr.to_owned(),
        _ => "-".to_owned(),
    }
}

/// Formats OTP entries as a clean human-readable table.
pub fn format_otp_table(entries: &[OtpEntry], now_ts: i64, copied: bool) -> String {
    if entries.is_empty() {
        return "No matching verification codes found.".to_owned();
    }
    let rows: Vec<[String; 5]> = entries
        .iter()
        .map(|e| {
            [
                e.service.clone().unwrap_or_else(|| "-".to_owned()),
                e.code.clone(),
                format_age(now_ts, e.date_ts),
                format_sender_label(&e.from),
                if e.message_id.is_empty() {
                    "-".to_owned()
                } else {
                    e.message_id.clone()
                },
            ]
        })
        .collect();

    let headers = ["SERVICE", "CODE", "AGE", "SENDER", "MESSAGE ID"];
    let mut w = headers.map(str::len);
    for row in &rows {
        for (i, cell) in row.iter().enumerate() {
            w[i] = w[i].max(cell.len());
        }
    }
    let fmt = |c: [&str; 5]| {
        format!(
            "{:<w0$}  {:<w1$}  {:<w2$}  {:<w3$}  {}",
            c[0],
            c[1],
            c[2],
            c[3],
            c[4],
            w0 = w[0],
            w1 = w[1],
            w2 = w[2],
            w3 = w[3]
        )
    };
    let mut lines = vec![fmt(headers)];
    for r in &rows {
        lines.push(fmt([&r[0], &r[1], &r[2], &r[3], &r[4]]));
    }
    if copied {
        lines.push(format!("Copied code {} to clipboard.", entries[0].code));
    }
    lines.join("\n")
}

/// Runs `plume otp` against the daemon using system clipboard and stdio.
pub async fn run_otp(args: &CliArgs, opts: &OtpCommandArgs) -> i32 {
    let mut clipboard = SystemClipboard;
    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let (mut stdout, mut stderr) = (std::io::stdout(), std::io::stderr());
    run_otp_with_deps(
        args,
        opts,
        now_ts,
        None,
        &mut clipboard,
        &mut stdout,
        &mut stderr,
    )
    .await
}

pub(crate) async fn run_otp_with_deps<W: Write, E: Write, C: ClipboardWriter>(
    args: &CliArgs,
    opts: &OtpCommandArgs,
    now_ts: i64,
    wait_duration_override: Option<Duration>,
    clipboard: &mut C,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let wait_mode = opts.wait || opts.fresh_only;
    let single_mode = opts.latest || opts.raw || wait_mode;
    let limit = opts.limit.clamp(1, MAX_OTP_LIMIT);
    let wait_duration = wait_duration_override
        .unwrap_or_else(|| Duration::from_secs(opts.timeout.clamp(1, MAX_WAIT_TIMEOUT_SECS)));

    if !opts.fresh_only {
        let val = match call_rpc_ok(args, "otp.list", json!({})).await {
            Ok(v) => v,
            Err((code, msg)) => return write_error(args.json, code, &msg, out, err),
        };
        let parsed = match parse_otp_list(&val) {
            Ok(items) => items,
            Err(msg) => {
                return write_error(args.json, ExitCode::RemoteError as i32, &msg, out, err);
            }
        };
        let mut matches =
            filter_and_sort_otps(parsed, opts.service.as_deref(), opts.max_age, now_ts);

        if single_mode {
            if let Some(entry) = matches.into_iter().next() {
                return render_single_otp(&entry, args.json, opts, now_ts, clipboard, out, err);
            }
            if !wait_mode {
                return write_error(
                    args.json,
                    ExitCode::NotFound as i32,
                    "no matching verification code found",
                    out,
                    err,
                );
            }
        } else {
            matches.truncate(limit);
            let copied = match copy_if_requested(opts.copy, matches.first(), clipboard) {
                Ok(c) => c,
                Err(msg) => {
                    return write_error(args.json, ExitCode::RemoteError as i32, &msg, out, err);
                }
            };
            if args.json {
                return write_json(
                    out,
                    err,
                    &OtpListJson {
                        count: matches.len(),
                        otps: &matches,
                        copied,
                    },
                );
            }
            return write_human(out, err, &format_otp_table(&matches, now_ts, copied));
        }
    }

    match wait_for_matching_otp(args, opts.service.as_deref(), wait_duration).await {
        Ok(entry) => render_single_otp(&entry, args.json, opts, now_ts, clipboard, out, err),
        Err((code, msg)) => write_error(args.json, code, &msg, out, err),
    }
}

fn copy_if_requested<C: ClipboardWriter>(
    copy: bool,
    entry: Option<&OtpEntry>,
    clipboard: &mut C,
) -> Result<bool, String> {
    if copy && let Some(item) = entry {
        clipboard.copy_text(&item.code)?;
        return Ok(true);
    }
    Ok(false)
}

fn render_single_otp<W: Write, E: Write, C: ClipboardWriter>(
    entry: &OtpEntry,
    json_mode: bool,
    opts: &OtpCommandArgs,
    now_ts: i64,
    clipboard: &mut C,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let copied = match copy_if_requested(opts.copy, Some(entry), clipboard) {
        Ok(c) => c,
        Err(msg) => return write_error(json_mode, ExitCode::RemoteError as i32, &msg, out, err),
    };
    if opts.raw {
        return write_human(out, err, &entry.code);
    }
    if json_mode {
        return write_json(out, err, &OtpSingleJson { otp: entry, copied });
    }
    let rendered = format_otp_table(std::slice::from_ref(entry), now_ts, copied);
    write_human(out, err, &rendered)
}

fn write_json<W: Write, E: Write, T: Serialize>(out: &mut W, err: &mut E, val: &T) -> i32 {
    match serde_json::to_string_pretty(val) {
        Ok(s) => write_human(out, err, &s),
        Err(e) => write_error(
            true,
            ExitCode::RemoteError as i32,
            &format!("serialize json output: {e}"),
            out,
            err,
        ),
    }
}

fn write_human<W: Write, E: Write>(out: &mut W, err: &mut E, text: &str) -> i32 {
    if let Err(e) = writeln!(out, "{text}").and_then(|_| out.flush()) {
        let _ = writeln!(err, "error: failed writing output: {e}");
        return ExitCode::RemoteError as i32;
    }
    ExitCode::Ok as i32
}

fn write_error<W: Write, E: Write>(
    json_mode: bool,
    code: i32,
    msg: &str,
    out: &mut W,
    err: &mut E,
) -> i32 {
    if json_mode {
        let payload = json!({ "error": msg, "exit_code": code });
        if let Err(e) = writeln!(out, "{payload}").and_then(|_| out.flush()) {
            let _ = writeln!(err, "error: failed writing json error: {e}");
            return ExitCode::RemoteError as i32;
        }
        return code;
    }
    let _ = writeln!(err, "error: {msg}");
    code
}

fn stream_err(code: ExitCode, msg: impl Into<String>) -> (i32, String) {
    (code as i32, msg.into())
}

async fn wait_for_matching_otp(
    args: &CliArgs,
    service_query: Option<&str>,
    wait_duration: Duration,
) -> Result<OtpEntry, (i32, String)> {
    let mut source = EventStream::connect(args).await?;
    let deadline = tokio::time::Instant::now() + wait_duration;
    loop {
        tokio::select! {
            _ = tokio::time::sleep_until(deadline) => {
                return Err(stream_err(
                    ExitCode::Timeout,
                    format!("timed out after {}s waiting for matching verification code", wait_duration.as_secs()),
                ));
            }
            frame_res = source.next_frame() => {
                let raw = match frame_res? {
                    Some(line) if !line.trim().is_empty() => line,
                    Some(_) => continue,
                    None => return Err(stream_err(
                        ExitCode::RemoteError,
                        "daemon event stream closed before a matching verification code arrived",
                    )),
                };
                let Ok(val) = serde_json::from_str::<Value>(&raw) else { continue; };
                if let Some(sub_id) = source.sub_id()
                    && let Some(ack_res) = check_subscribe_ack(sub_id, &val)
                {
                    ack_res?;
                    continue;
                }
                if let Some(entry) = parse_otp_event(&val)
                    && matches_service(&entry, service_query)
                {
                    return Ok(entry);
                }
            }
        }
    }
}
