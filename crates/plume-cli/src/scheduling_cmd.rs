use crate::commands::{CliArgs, ExitCode};
use crate::rpc_client::call_rpc_ok;
use clap::{Args, Subcommand};
use plume_core::{OutOfOfficeConfig, RecurringSchedule};
use serde_json::{Value, json};
use std::io::Write;
use std::path::{Path, PathBuf};

pub const DEFAULT_LIST_LIMIT: usize = 50;
pub const MAX_LIST_LIMIT: usize = 200;
pub const DEFAULT_PREVIEW_COUNT: usize = 5;
pub const MAX_PREVIEW_COUNT: usize = 20;
pub const DEFAULT_OOO_PREVIEW_LIMIT: usize = 20;
pub const MAX_OOO_PREVIEW_LIMIT: usize = 100;

/// Arguments for `plume recurring`.
#[derive(Debug, Clone, Args, PartialEq, Eq)]
pub struct RecurringCommandArgs {
    #[command(subcommand)]
    pub action: RecurringAction,
}

/// Subcommands for `plume recurring`.
#[derive(Debug, Clone, Subcommand, PartialEq, Eq)]
pub enum RecurringAction {
    /// List recurring scheduled email rules
    List {
        #[arg(long)]
        account: Option<String>,
    },
    /// Create or update a recurring schedule from a JSON file
    Upsert {
        #[arg(long)]
        file: PathBuf,
    },
    /// Delete a recurring schedule by ID (requires --yes)
    Delete {
        id: String,
        #[arg(long)]
        yes: bool,
    },
    /// Pause a recurring schedule by ID
    Pause { id: String },
    /// Resume a paused recurring schedule by ID
    Resume { id: String },
    /// List execution run history for a recurring schedule
    Runs {
        schedule_id: String,
        #[arg(long, default_value_t = DEFAULT_LIST_LIMIT)]
        limit: usize,
    },
    /// Preview next scheduled run timestamps from a RecurringSchedule JSON file
    Preview {
        #[arg(long)]
        file: PathBuf,
        #[arg(long, default_value_t = DEFAULT_PREVIEW_COUNT)]
        count: usize,
        #[arg(long)]
        from_ts: Option<i64>,
    },
    /// Immediately trigger a manual send for a recurring schedule (requires --yes)
    RunNow {
        id: String,
        #[arg(long)]
        yes: bool,
    },
}

/// Arguments for `plume ooo`.
#[derive(Debug, Clone, Args, PartialEq, Eq)]
pub struct OooCommandArgs {
    #[command(subcommand)]
    pub action: OooAction,
}

/// Subcommands for `plume ooo`.
#[derive(Debug, Clone, Subcommand, PartialEq, Eq)]
pub enum OooAction {
    /// List all saved per-account out-of-office configurations
    List,
    /// Get out-of-office configuration for one account
    Get { account_id: String },
    /// Save out-of-office configuration from an OutOfOfficeConfig JSON file
    Set {
        #[arg(long)]
        file: PathBuf,
    },
    /// Dry-run out-of-office eligibility against recent inbox messages
    Preview {
        account_id: String,
        #[arg(long)]
        file: Option<PathBuf>,
        #[arg(long, default_value_t = DEFAULT_OOO_PREVIEW_LIMIT)]
        limit: usize,
    },
    /// List per-sender out-of-office cooldown reply log entries
    Log {
        account_id: String,
        #[arg(long, default_value_t = DEFAULT_LIST_LIMIT)]
        limit: usize,
    },
    /// Clear out-of-office cooldown reply log entries for an account (requires --yes)
    ClearLog {
        account_id: String,
        #[arg(long)]
        sender: Option<String>,
        #[arg(long)]
        yes: bool,
    },
}

/// Runs `plume recurring` against the daemon using stdio.
pub async fn run_recurring(args: &CliArgs, opts: &RecurringCommandArgs) -> i32 {
    let (mut stdout, mut stderr) = (std::io::stdout(), std::io::stderr());
    run_recurring_with_writers(args, opts, &mut stdout, &mut stderr).await
}

/// Runs `plume ooo` against the daemon using stdio.
pub async fn run_ooo(args: &CliArgs, opts: &OooCommandArgs) -> i32 {
    let (mut stdout, mut stderr) = (std::io::stdout(), std::io::stderr());
    run_ooo_with_writers(args, opts, &mut stdout, &mut stderr).await
}

pub(crate) async fn run_recurring_with_writers<W: Write, E: Write>(
    args: &CliArgs,
    opts: &RecurringCommandArgs,
    out: &mut W,
    err: &mut E,
) -> i32 {
    execute_and_render(args, prepare_recurring(&opts.action), out, err).await
}

pub(crate) async fn run_ooo_with_writers<W: Write, E: Write>(
    args: &CliArgs,
    opts: &OooCommandArgs,
    out: &mut W,
    err: &mut E,
) -> i32 {
    execute_and_render(args, prepare_ooo(&opts.action), out, err).await
}

fn prepare_recurring(action: &RecurringAction) -> Result<PreparedRpc, String> {
    match action {
        RecurringAction::List { account } => {
            let acc = opt_nonempty(account.as_deref(), "--account")?;
            let params = acc.map_or_else(|| json!({}), |id| json!({ "account_id": id }));
            Ok(("recurring.list", params, HumanFormat::RecurringList))
        }
        RecurringAction::Upsert { file } => {
            let schedule = load_schedule_from_file(file)?;
            Ok((
                "recurring.upsert",
                json!({ "schedule": schedule }),
                HumanFormat::RecurringSingle,
            ))
        }
        RecurringAction::Delete { id, yes } => {
            let trimmed = req_nonempty(id, "id")?;
            require_yes(*yes, "recurring delete")?;
            Ok((
                "recurring.delete",
                json!({ "id": trimmed }),
                HumanFormat::RecurringDelete(trimmed),
            ))
        }
        RecurringAction::Pause { id } | RecurringAction::Resume { id } => {
            let trimmed = req_nonempty(id, "id")?;
            let paused = matches!(action, RecurringAction::Pause { .. });
            Ok((
                "recurring.set_paused",
                json!({ "id": trimmed, "paused": paused }),
                HumanFormat::RecurringSingle,
            ))
        }
        RecurringAction::Runs { schedule_id, limit } => {
            let trimmed = req_nonempty(schedule_id, "schedule_id")?;
            let l = validate_range(*limit, 1, MAX_LIST_LIMIT, "--limit")?;
            Ok((
                "recurring.list_runs",
                json!({ "schedule_id": trimmed, "limit": l }),
                HumanFormat::RecurringRuns,
            ))
        }
        RecurringAction::Preview {
            file,
            count,
            from_ts,
        } => {
            let c = validate_range(*count, 1, MAX_PREVIEW_COUNT, "--count")?;
            let schedule = load_schedule_from_file(file)?;
            let mut params = json!({ "schedule": schedule, "count": c });
            if let Some(ts) = from_ts {
                params["from_ts"] = json!(ts);
            }
            Ok(("recurring.preview", params, HumanFormat::RecurringPreview))
        }
        RecurringAction::RunNow { id, yes } => {
            let trimmed = req_nonempty(id, "id")?;
            require_yes(*yes, "recurring run-now")?;
            Ok((
                "recurring.run_now",
                json!({ "id": trimmed }),
                HumanFormat::RecurringRunNow,
            ))
        }
    }
}

fn prepare_ooo(action: &OooAction) -> Result<PreparedRpc, String> {
    match action {
        OooAction::List => Ok(("accounts.list_ooo", json!({}), HumanFormat::OooList)),
        OooAction::Get { account_id } => {
            let trimmed = req_nonempty(account_id, "account_id")?;
            Ok((
                "accounts.get_ooo",
                json!({ "account_id": trimmed }),
                HumanFormat::OooConfig,
            ))
        }
        OooAction::Set { file } => {
            let config = load_ooo_config_from_file(file, None)?;
            Ok((
                "accounts.set_ooo",
                json!({ "config": config }),
                HumanFormat::OooConfig,
            ))
        }
        OooAction::Preview {
            account_id,
            file,
            limit,
        } => {
            let trimmed = req_nonempty(account_id, "account_id")?;
            let l = validate_range(*limit, 1, MAX_OOO_PREVIEW_LIMIT, "--limit")?;
            let mut params = json!({ "account_id": trimmed, "limit": l });
            if let Some(path) = file {
                params["config"] = load_ooo_config_from_file(path, Some(&trimmed))?;
            }
            Ok(("accounts.preview_ooo", params, HumanFormat::OooPreview))
        }
        OooAction::Log { account_id, limit } => {
            let trimmed = req_nonempty(account_id, "account_id")?;
            let l = validate_range(*limit, 1, MAX_LIST_LIMIT, "--limit")?;
            Ok((
                "accounts.list_ooo_log",
                json!({ "account_id": trimmed, "limit": l }),
                HumanFormat::OooLog,
            ))
        }
        OooAction::ClearLog {
            account_id,
            sender,
            yes,
        } => {
            let trimmed = req_nonempty(account_id, "account_id")?;
            let sender_opt = opt_nonempty(sender.as_deref(), "--sender")?;
            require_yes(*yes, "ooo clear-log")?;
            let mut params = json!({ "account_id": trimmed });
            if let Some(ref addr) = sender_opt {
                params["sender_addr"] = json!(addr);
            }
            Ok((
                "accounts.clear_ooo_log",
                params,
                HumanFormat::OooClearLog {
                    account_id: trimmed,
                    sender: sender_opt,
                },
            ))
        }
    }
}

enum HumanFormat {
    RecurringList,
    RecurringSingle,
    RecurringDelete(String),
    RecurringRuns,
    RecurringPreview,
    RecurringRunNow,
    OooList,
    OooConfig,
    OooPreview,
    OooLog,
    OooClearLog {
        account_id: String,
        sender: Option<String>,
    },
}

impl HumanFormat {
    fn render(&self, val: &Value) -> String {
        match self {
            Self::RecurringList => format_recurring_list_human(val),
            Self::RecurringSingle => format_recurring_single_human(val),
            Self::RecurringDelete(id) => format_recurring_delete_human(id, val),
            Self::RecurringRuns => format_recurring_runs_human(val),
            Self::RecurringPreview => format_recurring_preview_human(val),
            Self::RecurringRunNow => format_recurring_run_now_human(val),
            Self::OooList => format_ooo_list_human(val),
            Self::OooConfig => format_ooo_config_human(val),
            Self::OooPreview => format_ooo_preview_human(val),
            Self::OooLog => format_ooo_log_human(val),
            Self::OooClearLog { account_id, sender } => {
                format_ooo_clear_log_human(account_id, sender.as_deref(), val)
            }
        }
    }
}

type PreparedRpc = (&'static str, Value, HumanFormat);

async fn execute_and_render<W: Write, E: Write>(
    args: &CliArgs,
    prepared: Result<PreparedRpc, String>,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let (method, params, human_fmt) = match prepared {
        Ok(v) => v,
        Err(msg) => return write_error(args.json, ExitCode::Usage as i32, &msg, out, err),
    };

    let result = match call_rpc_ok(args, method, params).await {
        Ok(v) => v,
        Err((code, msg)) => return write_error(args.json, code, &msg, out, err),
    };

    if args.json {
        match serde_json::to_string_pretty(&result) {
            Ok(s) => write_human(out, err, &s),
            Err(e) => write_error(
                true,
                ExitCode::RemoteError as i32,
                &format!("serialize json output: {e}"),
                out,
                err,
            ),
        }
    } else {
        write_human(out, err, &human_fmt.render(&result))
    }
}

fn req_nonempty(raw: &str, name: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        Err(format!("{name} must not be empty"))
    } else {
        Ok(trimmed.to_owned())
    }
}

fn opt_nonempty(raw: Option<&str>, flag: &str) -> Result<Option<String>, String> {
    let Some(val) = raw else { return Ok(None) };
    let trimmed = val.trim();
    if trimmed.is_empty() {
        Err(format!("{flag} must not be empty when provided"))
    } else {
        Ok(Some(trimmed.to_owned()))
    }
}

fn validate_range(val: usize, min: usize, max: usize, flag: &str) -> Result<usize, String> {
    if val < min || val > max {
        Err(format!(
            "{flag} must be between {min} and {max} (got {val})"
        ))
    } else {
        Ok(val)
    }
}

fn require_yes(yes: bool, action_name: &str) -> Result<(), String> {
    if yes {
        Ok(())
    } else {
        Err(format!(
            "{action_name} requires --yes to confirm this action"
        ))
    }
}

fn read_json_object_from_file(path: &Path, wrapper_key: &str) -> Result<Value, String> {
    let raw = std::fs::read_to_string(path)
        .map_err(|e| format!("failed reading {}: {e}", path.display()))?;
    let parsed: Value = serde_json::from_str(&raw)
        .map_err(|e| format!("invalid JSON in {}: {e}", path.display()))?;
    if !parsed.is_object() {
        return Err(format!(
            "JSON root in {} must be a JSON object",
            path.display()
        ));
    }
    if let Some(obj) = parsed.as_object()
        && obj.len() == 1
        && let Some(inner) = obj.get(wrapper_key)
    {
        if !inner.is_object() {
            return Err(format!(
                "'{wrapper_key}' in {} must be a JSON object",
                path.display()
            ));
        }
        return Ok(inner.clone());
    }
    Ok(parsed)
}

fn load_schedule_from_file(path: &Path) -> Result<Value, String> {
    let obj = read_json_object_from_file(path, "schedule")?;
    let parsed: RecurringSchedule = serde_json::from_value(obj.clone())
        .map_err(|e| format!("invalid RecurringSchedule in {}: {e}", path.display()))?;
    if parsed.account_id.as_str().trim().is_empty() {
        return Err(format!(
            "RecurringSchedule in {} must have a non-empty account_id",
            path.display()
        ));
    }
    Ok(obj)
}

fn load_ooo_config_from_file(path: &Path, fallback_account: Option<&str>) -> Result<Value, String> {
    let mut obj = read_json_object_from_file(path, "config")?;
    if let Some(fallback) = fallback_account
        && let Some(map) = obj.as_object_mut()
        && map
            .get("account_id")
            .and_then(Value::as_str)
            .map(str::trim)
            .is_none_or(str::is_empty)
    {
        map.insert("account_id".to_owned(), json!(fallback));
    }
    let parsed: OutOfOfficeConfig = serde_json::from_value(obj.clone())
        .map_err(|e| format!("invalid OutOfOfficeConfig in {}: {e}", path.display()))?;
    if parsed.account_id.trim().is_empty() {
        return Err(format!(
            "OutOfOfficeConfig in {} must have a non-empty account_id",
            path.display()
        ));
    }
    Ok(obj)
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

fn format_utc_datetime(ts: i64) -> String {
    match time::OffsetDateTime::from_unix_timestamp(ts) {
        Ok(dt) => format!(
            "{:04}-{:02}-{:02} {:02}:{:02}:{:02} UTC",
            dt.year(),
            u8::from(dt.month()),
            dt.day(),
            dt.hour(),
            dt.minute(),
            dt.second()
        ),
        Err(_) => ts.to_string(),
    }
}

fn format_table<const N: usize>(headers: [&str; N], rows: Vec<[String; N]>) -> String {
    let mut widths = headers.map(str::len);
    for row in &rows {
        for (i, cell) in row.iter().enumerate() {
            widths[i] = widths[i].max(cell.len());
        }
    }
    let fmt_row = |cells: [&str; N]| -> String {
        cells
            .iter()
            .enumerate()
            .map(|(i, cell)| {
                if i + 1 == N {
                    (*cell).to_owned()
                } else {
                    format!("{cell:<w$}", w = widths[i])
                }
            })
            .collect::<Vec<_>>()
            .join("  ")
    };
    let mut lines = Vec::with_capacity(rows.len() + 1);
    lines.push(fmt_row(headers));
    for row in &rows {
        let refs: [&str; N] = std::array::from_fn(|i| row[i].as_str());
        lines.push(fmt_row(refs));
    }
    lines.join("\n")
}

fn str_or_dash(val: &Value, key: &str) -> String {
    val.get(key)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("-")
        .to_owned()
}

fn ts_or(val: &Value, key: &str, fallback: &str) -> String {
    val.get(key)
        .and_then(Value::as_i64)
        .map(format_utc_datetime)
        .unwrap_or_else(|| fallback.to_owned())
}

fn items_from<'a>(val: &'a Value, key: &str) -> &'a [Value] {
    val.get(key)
        .and_then(Value::as_array)
        .or_else(|| val.as_array())
        .map(Vec::as_slice)
        .unwrap_or(&[])
}

fn enabled_label(val: &Value, disabled_label: &str) -> &'static str {
    if val.get("enabled").and_then(Value::as_bool) == Some(true) {
        "enabled"
    } else if disabled_label == "paused" {
        "paused"
    } else {
        "disabled"
    }
}

/// Formats `recurring.list` response for terminal display.
pub fn format_recurring_list_human(val: &Value) -> String {
    let items = items_from(val, "schedules");
    if items.is_empty() {
        return "No recurring schedules configured.".to_owned();
    }
    let rows = items
        .iter()
        .map(|item| {
            let cadence = str_or_dash(item, "cadence");
            let hour = item.get("hour").and_then(Value::as_u64).unwrap_or(0);
            let minute = item.get("minute").and_then(Value::as_u64).unwrap_or(0);
            let runs = item.get("run_count").and_then(Value::as_u64).unwrap_or(0);
            [
                str_or_dash(item, "id"),
                enabled_label(item, "paused").to_owned(),
                str_or_dash(item, "account_id"),
                format!("{cadence} {hour:02}:{minute:02}"),
                runs.to_string(),
                ts_or(item, "next_run_ts", "-"),
                str_or_dash(item, "title"),
            ]
        })
        .collect();
    format_table(
        [
            "ID", "STATUS", "ACCOUNT", "CADENCE", "RUNS", "NEXT RUN", "TITLE",
        ],
        rows,
    )
}

fn format_recurring_single_human(val: &Value) -> String {
    format!(
        "Schedule {} ({}): status={}, next_run={}",
        str_or_dash(val, "id"),
        str_or_dash(val, "title"),
        enabled_label(val, "paused"),
        ts_or(val, "next_run_ts", "-"),
    )
}

fn format_recurring_delete_human(id: &str, val: &Value) -> String {
    if val.get("deleted").and_then(Value::as_bool) == Some(true) {
        format!("Deleted recurring schedule {id}.")
    } else {
        format!("Recurring schedule {id} was not found.")
    }
}

/// Formats `recurring.list_runs` response for terminal display.
pub fn format_recurring_runs_human(val: &Value) -> String {
    let runs = items_from(val, "runs");
    if runs.is_empty() {
        return "No recurring run entries found.".to_owned();
    }
    let rows = runs
        .iter()
        .map(|entry| {
            [
                str_or_dash(entry, "id"),
                str_or_dash(entry, "status"),
                ts_or(entry, "scheduled_for_ts", "-"),
                str_or_dash(entry, "outbox_id"),
                ts_or(entry, "created_at_ts", "-"),
            ]
        })
        .collect();
    format_table(
        ["RUN ID", "STATUS", "SCHEDULED FOR", "OUTBOX ID", "CREATED"],
        rows,
    )
}

/// Formats `recurring.preview` response for terminal display.
pub fn format_recurring_preview_human(val: &Value) -> String {
    let timestamps: Vec<i64> = val
        .get("timestamps")
        .and_then(Value::as_array)
        .map(|arr| arr.iter().filter_map(Value::as_i64).collect())
        .unwrap_or_default();
    if timestamps.is_empty() {
        return "No upcoming runs scheduled.".to_owned();
    }
    timestamps
        .into_iter()
        .enumerate()
        .map(|(idx, ts)| format!("{}. {} ({ts})", idx + 1, format_utc_datetime(ts)))
        .collect::<Vec<_>>()
        .join("\n")
}

fn format_recurring_run_now_human(val: &Value) -> String {
    let outbox_id = val
        .get("outbox_item")
        .map_or_else(|| "-".to_owned(), |item| str_or_dash(item, "id"));
    let run_id = val
        .get("run_entry")
        .map_or_else(|| "-".to_owned(), |entry| str_or_dash(entry, "id"));
    format!("Enqueued manual recurring send: outbox_id={outbox_id}, run_id={run_id}")
}

/// Formats `accounts.list_ooo` response for terminal display.
pub fn format_ooo_list_human(val: &Value) -> String {
    let configs = items_from(val, "configs");
    if configs.is_empty() {
        return "No out-of-office configurations saved.".to_owned();
    }
    let rows = configs
        .iter()
        .map(|cfg| {
            let cooldown = cfg
                .get("reply_once_per_sender_days")
                .and_then(Value::as_u64)
                .unwrap_or(7);
            [
                str_or_dash(cfg, "account_id"),
                enabled_label(cfg, "disabled").to_owned(),
                format!("{cooldown}d"),
                format!(
                    "{} -> {}",
                    ts_or(cfg, "start_ts", "-"),
                    ts_or(cfg, "end_ts", "-")
                ),
                str_or_dash(cfg, "subject_prefix"),
            ]
        })
        .collect();
    format_table(
        ["ACCOUNT", "STATUS", "COOLDOWN", "WINDOW", "SUBJECT PREFIX"],
        rows,
    )
}

/// Formats `accounts.get_ooo` / `accounts.set_ooo` response for terminal display.
pub fn format_ooo_config_human(val: &Value) -> String {
    let cooldown = val
        .get("reply_once_per_sender_days")
        .and_then(Value::as_u64)
        .unwrap_or(7);
    let known_only = val
        .get("only_known_senders")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let excluded: Vec<&str> = val
        .get("excluded_domains")
        .and_then(Value::as_array)
        .map(|arr| arr.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default();
    let excluded_label = if excluded.is_empty() {
        "none".to_owned()
    } else {
        excluded.join(", ")
    };
    format!(
        "Account: {}\nStatus: {}\nCooldown: {cooldown} day(s)\nSubject Prefix: {}\nWindow: {} -> {}\nKnown Senders Only: {known_only}\nExcluded Domains: {excluded_label}",
        str_or_dash(val, "account_id"),
        enabled_label(val, "disabled"),
        str_or_dash(val, "subject_prefix"),
        ts_or(val, "start_ts", "none"),
        ts_or(val, "end_ts", "none"),
    )
}

/// Formats `accounts.preview_ooo` response for terminal display.
pub fn format_ooo_preview_human(val: &Value) -> String {
    let eligible = val
        .get("eligible_count")
        .and_then(Value::as_u64)
        .unwrap_or(0);
    let skipped = val
        .get("skipped_count")
        .and_then(Value::as_u64)
        .unwrap_or(0);
    let header = format!(
        "OOO Preview for {}: eligible={eligible}, skipped={skipped}",
        str_or_dash(val, "account_id")
    );
    let items = items_from(val, "items");
    if items.is_empty() {
        return format!("{header}\nNo recent messages evaluated.");
    }
    let rows = items
        .iter()
        .map(|item| {
            let decision = if item.get("eligible").and_then(Value::as_bool) == Some(true) {
                "eligible".to_owned()
            } else {
                format!("skip:{}", str_or_dash(item, "skip_reason"))
            };
            [
                str_or_dash(item, "message_id"),
                str_or_dash(item, "sender_addr"),
                decision,
                str_or_dash(item, "subject"),
            ]
        })
        .collect();
    format!(
        "{header}\n{}",
        format_table(["MESSAGE ID", "SENDER", "DECISION", "SUBJECT"], rows)
    )
}

/// Formats `accounts.list_ooo_log` response for terminal display.
pub fn format_ooo_log_human(val: &Value) -> String {
    let entries = items_from(val, "entries");
    if entries.is_empty() {
        return "No out-of-office cooldown log entries found.".to_owned();
    }
    let rows = entries
        .iter()
        .map(|entry| {
            [
                str_or_dash(entry, "account_id"),
                str_or_dash(entry, "sender_addr"),
                ts_or(entry, "last_replied_ts", "-"),
            ]
        })
        .collect();
    format_table(["ACCOUNT", "SENDER", "LAST REPLIED"], rows)
}

fn format_ooo_clear_log_human(account_id: &str, sender: Option<&str>, val: &Value) -> String {
    let removed = val.get("removed").and_then(Value::as_u64).unwrap_or(0);
    match sender {
        Some(addr) => format!(
            "Cleared {removed} out-of-office cooldown log entry(s) for {account_id} (sender: {addr})."
        ),
        None => format!("Cleared {removed} out-of-office cooldown log entry(s) for {account_id}."),
    }
}
