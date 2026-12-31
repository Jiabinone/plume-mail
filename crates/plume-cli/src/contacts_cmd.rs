#![forbid(unsafe_code)]

use std::io::Write;

use clap::{Args, Subcommand, ValueEnum};
use plume_core::{MailCategory, SenderPreference, SenderProfile};
use plume_protocol::{
    SenderPrefAddrParams, SenderPrefResult, SenderPrefUpsertParams, SenderProfileParams,
    SenderVipSetParams,
};
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use serde_json::json;

use crate::commands::{CliArgs, ExitCode};
pub use crate::contacts_format::{
    format_contacts_list_human, format_prefs_cleared_human, format_sender_dossier_human,
    format_sender_prefs_human, format_vip_update_human,
};
use crate::rpc_client::call_rpc_ok;

pub const DEFAULT_LIST_LIMIT: usize = 50;
pub const MAX_LIST_LIMIT: usize = 500;
pub const DEFAULT_DOSSIER_LIMIT: usize = 10;
pub const MAX_DOSSIER_LIMIT: usize = 100;

/// Arguments for `plume contacts`.
#[derive(Debug, Clone, Args, PartialEq, Eq)]
pub struct ContactsCommandArgs {
    #[command(subcommand)]
    pub action: ContactsAction,
}

/// Subcommands for `plume contacts`.
#[derive(Debug, Clone, Subcommand, PartialEq, Eq)]
pub enum ContactsAction {
    /// List known contacts / sender preferences
    List {
        /// Filter to VIP senders only
        #[arg(long)]
        vip: bool,
        /// Case-insensitive substring filter on address, category, display mode, or engine
        #[arg(long)]
        query: Option<String>,
        /// Maximum number of contacts to return (1..=500)
        #[arg(long, default_value_t = DEFAULT_LIST_LIMIT)]
        limit: usize,
    },
    /// Show full relationship dossier and recent messages for a sender
    Dossier {
        email: String,
        /// Maximum recent messages to display (1..=100)
        #[arg(long, default_value_t = DEFAULT_DOSSIER_LIMIT)]
        limit: usize,
    },
    /// Promote or demote a sender's VIP status
    Vip {
        email: String,
        /// Mark sender as VIP
        #[arg(long)]
        on: bool,
        /// Remove VIP status from sender
        #[arg(long)]
        off: bool,
    },
    /// Inspect, update, or clear per-sender routing and reading preferences
    Prefs {
        email: String,
        /// Set VIP status (true or false)
        #[arg(long, value_name = "BOOL")]
        vip: Option<bool>,
        /// Set default routing category
        #[arg(long, value_enum)]
        category: Option<ContactCategoryArg>,
        /// Enable or disable automatic translation for this sender
        #[arg(long, value_name = "BOOL")]
        auto_translate: Option<bool>,
        /// Preferred translation display mode
        #[arg(long, value_enum)]
        display_mode: Option<ContactDisplayModeArg>,
        /// Preferred translation engine
        #[arg(long, value_enum)]
        engine: Option<ContactEngineArg>,
        /// Force light paper background when reading emails from this sender
        #[arg(long, value_name = "BOOL")]
        light_paper: Option<bool>,
        /// Clear all saved preferences for this sender
        #[arg(long)]
        clear: bool,
    },
}

/// Supported mail categories for `plume contacts prefs --category`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum)]
pub enum ContactCategoryArg {
    Primary,
    Updates,
    Newsletters,
    Promotions,
}

impl ContactCategoryArg {
    /// Converts the CLI argument into [`MailCategory`].
    pub fn to_mail_category(self) -> MailCategory {
        match self {
            Self::Primary => MailCategory::Primary,
            Self::Updates => MailCategory::Updates,
            Self::Newsletters => MailCategory::Newsletters,
            Self::Promotions => MailCategory::Promotions,
        }
    }
}

/// Supported translation display modes for `plume contacts prefs --display-mode`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum)]
pub enum ContactDisplayModeArg {
    Translated,
    Bilingual,
    Original,
}

impl ContactDisplayModeArg {
    /// Returns the canonical wire string stored in `SenderPreference.display_mode`.
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Translated => "translated",
            Self::Bilingual => "bilingual",
            Self::Original => "original",
        }
    }
}

/// Supported translation engines for `plume contacts prefs --engine`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum)]
pub enum ContactEngineArg {
    System,
    Ai,
}

impl ContactEngineArg {
    /// Returns the canonical wire string stored in `SenderPreference.engine`.
    pub fn as_str(self) -> &'static str {
        match self {
            Self::System => "system",
            Self::Ai => "ai",
        }
    }
}

#[derive(Debug, Serialize)]
struct ContactsListJson<'a> {
    count: usize,
    contacts: &'a [SenderPreference],
}

#[derive(Debug, Serialize)]
struct VipUpdateJson<'a> {
    sender_addr: &'a str,
    is_vip: bool,
    preference: Option<&'a SenderPreference>,
}

#[derive(Debug, Serialize)]
struct PrefsStateJson<'a> {
    sender_addr: &'a str,
    preference: Option<&'a SenderPreference>,
}

#[derive(Debug, Serialize)]
struct PrefsClearedJson<'a> {
    sender_addr: &'a str,
    deleted: bool,
}

#[derive(Debug, Deserialize)]
struct DeletePrefResult {
    deleted: bool,
}

struct Io<'a, W, E> {
    out: &'a mut W,
    err: &'a mut E,
}

#[derive(Debug, Clone, Copy)]
struct PrefsPatch {
    vip: Option<bool>,
    category: Option<ContactCategoryArg>,
    auto_translate: Option<bool>,
    display_mode: Option<ContactDisplayModeArg>,
    engine: Option<ContactEngineArg>,
    light_paper: Option<bool>,
}

impl PrefsPatch {
    fn has_any(self) -> bool {
        self.vip.is_some()
            || self.category.is_some()
            || self.auto_translate.is_some()
            || self.display_mode.is_some()
            || self.engine.is_some()
            || self.light_paper.is_some()
    }

    fn apply_to(self, pref: &mut SenderPreference) {
        if let Some(v) = self.vip {
            pref.is_vip = v.then_some(true);
        }
        if let Some(cat) = self.category {
            pref.default_category = Some(cat.to_mail_category());
        }
        if let Some(at) = self.auto_translate {
            pref.auto_translate = Some(at);
        }
        if let Some(dm) = self.display_mode {
            pref.display_mode = Some(dm.as_str().to_owned());
        }
        if let Some(eng) = self.engine {
            pref.engine = Some(eng.as_str().to_owned());
        }
        if let Some(lp) = self.light_paper {
            pref.force_light_paper = Some(lp);
        }
    }
}

/// Validates and normalizes an email address (trim + lowercase, single `@`, non-empty local/domain).
pub fn validate_and_normalize_email(raw: &str) -> Result<String, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err("email address must not be empty".to_owned());
    }
    if trimmed.chars().any(char::is_whitespace) {
        return Err("email address must not contain whitespace".to_owned());
    }
    if trimmed.contains('<') || trimmed.contains('>') {
        return Err("email address must be a bare address without angle brackets".to_owned());
    }
    let Some((local, domain)) = trimmed.split_once('@') else {
        return Err("email address must contain '@'".to_owned());
    };
    if local.is_empty() || domain.is_empty() {
        return Err("email address must have non-empty local and domain parts".to_owned());
    }
    if domain.contains('@') {
        return Err("email address must contain a single '@'".to_owned());
    }
    Ok(trimmed.to_ascii_lowercase())
}

/// Filters and deterministically sorts contacts (VIPs first, then alphabetical by normalized address).
pub fn filter_and_sort_contacts(
    items: Vec<SenderPreference>,
    vip_only: bool,
    query: Option<&str>,
    limit: usize,
) -> Vec<SenderPreference> {
    let needle = query
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_ascii_lowercase);
    let mut filtered: Vec<SenderPreference> = items
        .into_iter()
        .filter(|item| {
            if vip_only && item.is_vip != Some(true) {
                return false;
            }
            needle
                .as_deref()
                .is_none_or(|q| contact_matches_query(item, q))
        })
        .collect();

    filtered.sort_by(|a, b| {
        let vip_a = a.is_vip == Some(true);
        let vip_b = b.is_vip == Some(true);
        vip_b.cmp(&vip_a).then_with(|| {
            a.sender_addr
                .trim()
                .to_ascii_lowercase()
                .cmp(&b.sender_addr.trim().to_ascii_lowercase())
        })
    });
    filtered.truncate(limit.clamp(1, MAX_LIST_LIMIT));
    filtered
}

fn contact_matches_query(item: &SenderPreference, needle_lower: &str) -> bool {
    item.sender_addr
        .trim()
        .to_ascii_lowercase()
        .contains(needle_lower)
        || item
            .default_category
            .is_some_and(|c| c.as_str().contains(needle_lower))
        || item
            .display_mode
            .as_deref()
            .is_some_and(|m| m.to_ascii_lowercase().contains(needle_lower))
        || item
            .engine
            .as_deref()
            .is_some_and(|e| e.to_ascii_lowercase().contains(needle_lower))
}

/// Executes `plume contacts` using stdout and stderr.
pub(crate) async fn run_contacts(args: &CliArgs, opts: &ContactsCommandArgs) -> i32 {
    run_contacts_with_io(args, opts, &mut std::io::stdout(), &mut std::io::stderr()).await
}

pub(crate) async fn run_contacts_with_io<W: Write, E: Write>(
    args: &CliArgs,
    opts: &ContactsCommandArgs,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let mut io = Io { out, err };
    match &opts.action {
        ContactsAction::List { vip, query, limit } => {
            run_list(args, *vip, query.as_deref(), *limit, &mut io).await
        }
        ContactsAction::Dossier { email, limit } => run_dossier(args, email, *limit, &mut io).await,
        ContactsAction::Vip { email, on, off } => run_vip(args, email, *on, *off, &mut io).await,
        ContactsAction::Prefs {
            email,
            vip,
            category,
            auto_translate,
            display_mode,
            engine,
            light_paper,
            clear,
        } => {
            let patch = PrefsPatch {
                vip: *vip,
                category: *category,
                auto_translate: *auto_translate,
                display_mode: *display_mode,
                engine: *engine,
                light_paper: *light_paper,
            };
            run_prefs(args, email, patch, *clear, &mut io).await
        }
    }
}

async fn run_list<W: Write, E: Write>(
    args: &CliArgs,
    vip_only: bool,
    query: Option<&str>,
    limit: usize,
    io: &mut Io<'_, W, E>,
) -> i32 {
    let list: Vec<SenderPreference> = match rpc_call(
        args,
        "sender_prefs.list",
        json!({}),
        "invalid sender_prefs.list response from daemon",
        io,
    )
    .await
    {
        Ok(v) => v,
        Err(code) => return code,
    };
    let filtered = filter_and_sort_contacts(list, vip_only, query, limit);
    emit_output(
        io,
        args.json,
        &ContactsListJson {
            count: filtered.len(),
            contacts: &filtered,
        },
        || format_contacts_list_human(&filtered),
    )
}

async fn run_dossier<W: Write, E: Write>(
    args: &CliArgs,
    raw_email: &str,
    limit: usize,
    io: &mut Io<'_, W, E>,
) -> i32 {
    let email = match validate_email_for_cli(args.json, raw_email, io) {
        Ok(e) => e,
        Err(code) => return code,
    };
    let capped = limit.clamp(1, MAX_DOSSIER_LIMIT);
    let params = SenderProfileParams {
        sender_addr: email,
        recent_limit: Some(capped),
    };
    let mut profile: SenderProfile = match rpc_call(
        args,
        "senders.profile",
        params,
        "invalid senders.profile response from daemon",
        io,
    )
    .await
    {
        Ok(v) => v,
        Err(code) => return code,
    };
    profile.recent_messages.truncate(capped);
    emit_output(io, args.json, &profile, || {
        format_sender_dossier_human(&profile)
    })
}

async fn run_vip<W: Write, E: Write>(
    args: &CliArgs,
    raw_email: &str,
    on: bool,
    off: bool,
    io: &mut Io<'_, W, E>,
) -> i32 {
    let email = match validate_email_for_cli(args.json, raw_email, io) {
        Ok(e) => e,
        Err(code) => return code,
    };
    if on == off {
        return write_cli_error(
            io,
            args.json,
            ExitCode::Usage as i32,
            "must specify exactly one of --on or --off",
        );
    }
    let is_vip = on;
    let params = SenderVipSetParams {
        sender_addr: email.clone(),
        is_vip,
    };
    let res: SenderPrefResult = match rpc_call(
        args,
        "senders.set_vip",
        params,
        "invalid senders.set_vip response from daemon",
        io,
    )
    .await
    {
        Ok(v) => v,
        Err(code) => return code,
    };
    emit_output(
        io,
        args.json,
        &VipUpdateJson {
            sender_addr: &email,
            is_vip,
            preference: res.preference.as_ref(),
        },
        || format_vip_update_human(&email, is_vip),
    )
}

async fn run_prefs<W: Write, E: Write>(
    args: &CliArgs,
    raw_email: &str,
    patch: PrefsPatch,
    clear: bool,
    io: &mut Io<'_, W, E>,
) -> i32 {
    let email = match validate_email_for_cli(args.json, raw_email, io) {
        Ok(e) => e,
        Err(code) => return code,
    };
    if clear && patch.has_any() {
        return write_cli_error(
            io,
            args.json,
            ExitCode::Usage as i32,
            "cannot combine --clear with preference update flags",
        );
    }
    if clear {
        let params = SenderPrefAddrParams {
            sender_addr: email.clone(),
        };
        let res: DeletePrefResult = match rpc_call(
            args,
            "sender_prefs.delete",
            params,
            "invalid sender_prefs.delete response from daemon",
            io,
        )
        .await
        {
            Ok(v) => v,
            Err(code) => return code,
        };
        return emit_output(
            io,
            args.json,
            &PrefsClearedJson {
                sender_addr: &email,
                deleted: res.deleted,
            },
            || format_prefs_cleared_human(&email, res.deleted),
        );
    }

    let get_params = SenderPrefAddrParams {
        sender_addr: email.clone(),
    };
    let current: SenderPrefResult = match rpc_call(
        args,
        "sender_prefs.get",
        get_params,
        "invalid sender_prefs.get response from daemon",
        io,
    )
    .await
    {
        Ok(v) => v,
        Err(code) => return code,
    };
    if !patch.has_any() {
        return emit_output(
            io,
            args.json,
            &PrefsStateJson {
                sender_addr: &email,
                preference: current.preference.as_ref(),
            },
            || format_sender_prefs_human(&email, current.preference.as_ref()),
        );
    }

    let mut merged = current.preference.unwrap_or(SenderPreference {
        sender_addr: email.clone(),
        auto_translate: None,
        display_mode: None,
        engine: None,
        force_light_paper: None,
        default_category: None,
        is_vip: None,
        unsubscribed_at_ts: None,
        updated_at_ts: 0,
    });
    merged.sender_addr = email.clone();
    patch.apply_to(&mut merged);

    let updated: SenderPrefResult = match rpc_call(
        args,
        "sender_prefs.upsert",
        SenderPrefUpsertParams { preference: merged },
        "invalid sender_prefs.upsert response from daemon",
        io,
    )
    .await
    {
        Ok(v) => v,
        Err(code) => return code,
    };
    emit_output(
        io,
        args.json,
        &PrefsStateJson {
            sender_addr: &email,
            preference: updated.preference.as_ref(),
        },
        || format_sender_prefs_human(&email, updated.preference.as_ref()),
    )
}

fn validate_email_for_cli<W: Write, E: Write>(
    json_mode: bool,
    raw_email: &str,
    io: &mut Io<'_, W, E>,
) -> Result<String, i32> {
    validate_and_normalize_email(raw_email)
        .map_err(|msg| write_cli_error(io, json_mode, ExitCode::Usage as i32, &msg))
}

async fn rpc_call<T, P, W, E>(
    args: &CliArgs,
    method: &str,
    params: P,
    invalid_msg: &str,
    io: &mut Io<'_, W, E>,
) -> Result<T, i32>
where
    T: DeserializeOwned,
    P: Serialize,
    W: Write,
    E: Write,
{
    let params_val = serde_json::to_value(params).map_err(|e| {
        write_cli_error(
            io,
            args.json,
            ExitCode::RemoteError as i32,
            &format!("serialize {method} params: {e}"),
        )
    })?;
    let val = call_rpc_ok(args, method, params_val)
        .await
        .map_err(|(code, msg)| write_cli_error(io, args.json, code, &msg))?;
    serde_json::from_value(val).map_err(|e| {
        write_cli_error(
            io,
            args.json,
            ExitCode::RemoteError as i32,
            &format!("{invalid_msg}: {e}"),
        )
    })
}

fn emit_output<T: Serialize, W: Write, E: Write>(
    io: &mut Io<'_, W, E>,
    json_mode: bool,
    json_val: &T,
    human_fn: impl FnOnce() -> String,
) -> i32 {
    if json_mode {
        match crate::format_pretty_json(json_val) {
            Ok(s) => write_human_line(io, &s),
            Err(e) => write_cli_error(io, true, ExitCode::RemoteError as i32, &e),
        }
    } else {
        write_human_line(io, &human_fn())
    }
}

fn write_cli_error<W: Write, E: Write>(
    io: &mut Io<'_, W, E>,
    json_mode: bool,
    code: i32,
    msg: &str,
) -> i32 {
    if json_mode {
        let _ = writeln!(io.out, "{}", json!({ "error": msg, "exit_code": code }));
    } else {
        let _ = writeln!(io.err, "error: {msg}");
    }
    code
}

fn write_human_line<W: Write, E: Write>(io: &mut Io<'_, W, E>, text: &str) -> i32 {
    if let Err(e) = writeln!(io.out, "{text}") {
        let _ = writeln!(io.err, "error: write output: {e}");
        return ExitCode::RemoteError as i32;
    }
    ExitCode::Ok as i32
}
