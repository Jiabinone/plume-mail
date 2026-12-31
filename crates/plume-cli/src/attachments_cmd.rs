#![forbid(unsafe_code)]

use std::io::Write;
use std::path::{Path, PathBuf};

use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use clap::{Args, Subcommand};
use plume_core::{AccountId, AttachmentCategory, IndexedAttachmentItem, MessageDetail, MessageId};
use plume_protocol::{
    AttachmentDownloadParams, AttachmentDownloadResult, AttachmentsListParams, MessageReadParams,
};
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use serde_json::json;

pub use crate::attachments_receipts::{
    CurrencyTotal, ReceiptEntry, ReceiptReportFormat, ReceiptsReport, build_receipts_report,
    extract_currency_amount, extract_merchant, is_receipt_candidate, neutralize_csv_formula,
    render_receipts_csv, render_receipts_markdown, render_receipts_text,
};
use crate::commands::{CliArgs, ExitCode};
use crate::rpc_client::call_rpc_ok;

pub const DEFAULT_LIST_LIMIT: usize = 50;
pub const MAX_LIST_LIMIT: usize = 200;
pub const DEFAULT_RECEIPTS_DAYS: u32 = 30;
pub const MAX_RECEIPTS_DAYS: u32 = 365;
pub const DEFAULT_RECEIPTS_LIMIT: usize = 200;
pub const MAX_RECEIPTS_LIMIT: usize = 500;
type CliErr = (i32, String);

/// Arguments for `plume attachments`.
#[derive(Debug, Clone, Args, PartialEq, Eq)]
pub struct AttachmentsCommandArgs {
    #[command(subcommand)]
    pub action: AttachmentsAction,
}

/// Subcommands for `plume attachments`.
#[derive(Debug, Clone, Subcommand, PartialEq, Eq)]
pub enum AttachmentsAction {
    /// List and filter indexed email attachments across accounts
    List {
        #[arg(long)]
        account: Option<String>,
        /// Category filter (all, pdf_invoice, images, documents, archives, other, or pdf/receipt/image/doc/archive)
        #[arg(long)]
        category: Option<String>,
        #[arg(long)]
        query: Option<String>,
        /// Case-insensitive substring filter on sender name or address
        #[arg(long)]
        from: Option<String>,
        #[arg(long)]
        min_size_kb: Option<u64>,
        #[arg(long, default_value_t = DEFAULT_LIST_LIMIT)]
        limit: usize,
        #[arg(long, default_value_t = 0)]
        offset: usize,
    },
    /// Download a single part or all attachments of a message safely
    Download {
        message_id: String,
        #[arg(long)]
        part: Option<String>,
        #[arg(long)]
        all: bool,
        #[arg(short, long, default_value = ".")]
        out: PathBuf,
        #[arg(long)]
        force: bool,
    },
    /// Generate a receipt & invoice expense ledger from local attachments
    Receipts {
        #[arg(long)]
        account: Option<String>,
        #[arg(long, default_value_t = DEFAULT_RECEIPTS_DAYS)]
        days: u32,
        #[arg(long, default_value_t = DEFAULT_RECEIPTS_LIMIT)]
        limit: usize,
        #[arg(long, value_enum, default_value_t = ReceiptReportFormat::Text)]
        format: ReceiptReportFormat,
        #[arg(short, long)]
        output: Option<PathBuf>,
    },
}

/// Metadata for a single file written by `plume attachments download`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SavedAttachmentFile {
    pub path: String,
    pub filename: String,
    pub part_id: String,
    pub size_bytes: u64,
    pub content_type: String,
}

#[derive(Debug, Serialize)]
struct AttachmentsListJson<'a> {
    count: usize,
    attachments: &'a [IndexedAttachmentItem],
}

#[derive(Debug, Serialize)]
struct DownloadResultJson {
    message_id: String,
    out_dir: String,
    count: usize,
    saved_files: Vec<SavedAttachmentFile>,
}

#[derive(Debug, Serialize)]
struct ReceiptsOutputMetaJson<'a> {
    output: String,
    format: &'static str,
    bytes_written: usize,
    receipt_count: usize,
    totals_by_currency: &'a [CurrencyTotal],
}

/// Normalizes a CLI category argument (including friendly aliases) into a daemon category string.
pub fn normalize_category_filter(raw: Option<&str>) -> Result<Option<String>, String> {
    let Some(val) = raw.map(str::trim) else {
        return Ok(None);
    };
    if val.is_empty() {
        return Err("--category must not be empty".to_owned());
    }
    match AttachmentCategory::parse_loose(val) {
        Some(AttachmentCategory::All) => Ok(None),
        Some(cat) => Ok(Some(cat.as_str().to_owned())),
        None => Err(format!(
            "invalid category '{val}'; expected all, pdf_invoice (pdf/receipt), images (image), documents (doc), archives (archive), or other"
        )),
    }
}

/// Applies client-side `--from` and `--min-size-kb` filters to attachment rows.
pub fn filter_attachments(
    items: Vec<IndexedAttachmentItem>,
    from: Option<&str>,
    min_size_kb: Option<u64>,
) -> Vec<IndexedAttachmentItem> {
    let from_needle = from
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_ascii_lowercase);
    let min_bytes = min_size_kb.map(|kb| kb.saturating_mul(1024));
    items
        .into_iter()
        .filter(|item| {
            min_bytes.is_none_or(|min| item.size_bytes >= min)
                && from_needle.as_deref().is_none_or(|needle| {
                    item.sender_addr.to_ascii_lowercase().contains(needle)
                        || item
                            .sender_name
                            .as_deref()
                            .is_some_and(|n| n.to_ascii_lowercase().contains(needle))
                })
        })
        .collect()
}

/// Sanitizes an untrusted attachment filename into a safe single-segment basename.
pub fn sanitize_attachment_filename(raw: &str, fallback_part: &str) -> String {
    let no_ctrl: String = raw.chars().filter(|c| !c.is_control()).collect();
    let last_seg = no_ctrl
        .rsplit(['/', '\\'])
        .map(str::trim)
        .find(|s| !s.is_empty())
        .unwrap_or("");
    let safe: String = last_seg
        .chars()
        .map(|c| {
            if matches!(c, '/' | '\\' | ':') {
                '_'
            } else {
                c
            }
        })
        .collect();
    let trimmed = safe.trim();
    if trimmed.is_empty()
        || trimmed == "."
        || trimmed == ".."
        || trimmed.trim_matches('.').is_empty()
    {
        let clean: String = fallback_part
            .trim()
            .chars()
            .map(|c| {
                if c.is_ascii_alphanumeric() || c == '-' || c == '_' {
                    c
                } else {
                    '_'
                }
            })
            .collect();
        let suffix = clean.trim_matches('_');
        return if suffix.is_empty() {
            "attachment".to_owned()
        } else {
            format!("attachment-{suffix}")
        };
    }
    if trimmed.chars().count() <= 200 {
        return trimmed.to_owned();
    }
    if let Some((stem, ext)) = trimmed.rsplit_once('.')
        && !stem.is_empty()
        && !ext.is_empty()
        && ext.chars().count() <= 16
    {
        let prefix: String = stem
            .chars()
            .take(200usize.saturating_sub(ext.chars().count() + 1))
            .collect();
        if !prefix.is_empty() {
            return format!("{prefix}.{ext}");
        }
    }
    trimmed.chars().take(200).collect()
}

/// Resolves a destination path inside `dir`, appending ` (N)` before the extension unless `force` is set.
pub fn resolve_non_colliding_path(dir: &Path, filename: &str, force: bool) -> PathBuf {
    let initial = dir.join(filename);
    if force || !initial.exists() {
        return initial;
    }
    let path = Path::new(filename);
    let stem = path
        .file_stem()
        .and_then(|s| s.to_str())
        .filter(|s| !s.is_empty())
        .unwrap_or(filename);
    let ext = path
        .extension()
        .and_then(|e| e.to_str())
        .filter(|e| !e.is_empty());
    for n in 2..=10_000u32 {
        let name = ext.map_or_else(|| format!("{stem} ({n})"), |e| format!("{stem} ({n}).{e}"));
        let candidate = dir.join(name);
        if !candidate.exists() {
            return candidate;
        }
    }
    dir.join(format!("{stem} ({})", uuid::Uuid::new_v4().simple()))
}

/// Formats `plume attachments list` rows as an aligned terminal table.
pub fn render_attachments_list_human(items: &[IndexedAttachmentItem]) -> String {
    if items.is_empty() {
        return "No matching attachments found.".to_owned();
    }
    let headers = [
        "MESSAGE_ID",
        "PART",
        "SIZE",
        "CATEGORY",
        "FILENAME",
        "FROM",
        "DATE",
    ];
    let rows: Vec<[String; 7]> = items
        .iter()
        .map(|i| {
            [
                i.message_id.as_str().to_owned(),
                i.part_id.clone(),
                format_bytes(i.size_bytes),
                i.category.as_str().to_owned(),
                i.filename.clone(),
                format_sender(i.sender_name.as_deref(), &i.sender_addr),
                format_utc_date(i.message_date_ts),
            ]
        })
        .collect();
    render_aligned_table(&headers, &rows)
}

pub(crate) fn render_aligned_table<const N: usize>(
    headers: &[&str; N],
    rows: &[[String; N]],
) -> String {
    let mut widths = headers.map(str::len);
    for row in rows {
        for (i, cell) in row.iter().enumerate() {
            widths[i] = widths[i].max(cell.chars().count());
        }
    }
    let fmt_row = |cells: &[String; N]| -> String {
        cells
            .iter()
            .enumerate()
            .map(|(i, cell)| {
                let pad = if i + 1 < N {
                    widths[i].saturating_sub(cell.chars().count())
                } else {
                    0
                };
                format!("{}{cell}{}", if i > 0 { "  " } else { "" }, " ".repeat(pad))
            })
            .collect()
    };
    let mut lines = vec![fmt_row(&headers.map(str::to_owned))];
    lines.extend(rows.iter().map(fmt_row));
    lines.join("\n")
}

pub(crate) async fn run_attachments(args: &CliArgs, opts: &AttachmentsCommandArgs) -> i32 {
    run_attachments_with_io(args, opts, &mut std::io::stdout(), &mut std::io::stderr()).await
}

pub(crate) async fn run_attachments_with_io<W: Write, E: Write>(
    args: &CliArgs,
    opts: &AttachmentsCommandArgs,
    out: &mut W,
    err: &mut E,
) -> i32 {
    let res = match &opts.action {
        AttachmentsAction::List {
            account,
            category,
            query,
            from,
            min_size_kb,
            limit,
            offset,
        } => {
            run_list(
                args,
                account.as_deref(),
                category.as_deref(),
                query.as_deref(),
                from.as_deref(),
                *min_size_kb,
                *limit,
                *offset,
                out,
            )
            .await
        }
        AttachmentsAction::Download {
            message_id,
            part,
            all,
            out: out_dir,
            force,
        } => {
            run_download(
                args,
                message_id,
                part.as_deref(),
                *all,
                out_dir,
                *force,
                out,
            )
            .await
        }
        AttachmentsAction::Receipts {
            account,
            days,
            limit,
            format,
            output,
        } => {
            run_receipts(
                args,
                account.as_deref(),
                *days,
                *limit,
                *format,
                output.as_deref(),
                out,
            )
            .await
        }
    };
    match res {
        Ok(()) => ExitCode::Ok as i32,
        Err((code, msg)) => {
            if args.json {
                let _ = writeln!(out, "{}", json!({ "error": msg, "exit_code": code }));
            } else {
                let _ = writeln!(err, "error: {msg}");
            }
            code
        }
    }
}

#[allow(clippy::too_many_arguments)]
async fn run_list<W: Write>(
    args: &CliArgs,
    account: Option<&str>,
    category: Option<&str>,
    query: Option<&str>,
    from: Option<&str>,
    min_size_kb: Option<u64>,
    limit: usize,
    offset: usize,
    out: &mut W,
) -> Result<(), CliErr> {
    let account_id = parse_optional_account(account).map_err(|m| (ExitCode::Usage as i32, m))?;
    let cat_filter =
        normalize_category_filter(category).map_err(|m| (ExitCode::Usage as i32, m))?;
    let params = AttachmentsListParams {
        category: cat_filter,
        account_id,
        query: query
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned),
        limit: limit.clamp(1, MAX_LIST_LIMIT),
        offset,
    };
    let items: Vec<IndexedAttachmentItem> = rpc_call(
        args,
        "attachments.list",
        params,
        "invalid attachments.list response from daemon",
    )
    .await?;
    let filtered = filter_attachments(items, from, min_size_kb);
    emit_output(
        out,
        args.json,
        &AttachmentsListJson {
            count: filtered.len(),
            attachments: &filtered,
        },
        || render_attachments_list_human(&filtered),
    )
}

async fn run_download<W: Write>(
    args: &CliArgs,
    message_id: &str,
    part: Option<&str>,
    all: bool,
    out_dir: &Path,
    force: bool,
    out: &mut W,
) -> Result<(), CliErr> {
    let msg_id = message_id.trim();
    if msg_id.is_empty() {
        return Err((
            ExitCode::Usage as i32,
            "message_id must not be empty".to_owned(),
        ));
    }
    if all == part.is_some() {
        return Err((
            ExitCode::Usage as i32,
            "must specify exactly one of --part <part_id> or --all".to_owned(),
        ));
    }
    if part.is_some_and(|p| p.trim().is_empty()) {
        return Err((
            ExitCode::Usage as i32,
            "--part must not be empty".to_owned(),
        ));
    }
    if out_dir.exists() && !out_dir.is_dir() {
        return Err((
            ExitCode::Usage as i32,
            format!(
                "--out '{}' exists and is not a directory",
                out_dir.display()
            ),
        ));
    }
    std::fs::create_dir_all(out_dir).map_err(|e| {
        (
            ExitCode::RemoteError as i32,
            format!(
                "failed creating output directory '{}': {e}",
                out_dir.display()
            ),
        )
    })?;

    let targets: Vec<(String, Option<String>)> = if let Some(part_id) = part {
        vec![(part_id.trim().to_owned(), None)]
    } else {
        let detail: MessageDetail = rpc_call(
            args,
            "messages.read",
            MessageReadParams {
                message_id: MessageId::new(msg_id),
                allow_remote: false,
            },
            "invalid messages.read response from daemon",
        )
        .await?;
        let list: Vec<(String, Option<String>)> = detail
            .attachments
            .into_iter()
            .filter(|a| {
                !a.is_inline
                    && !plume_core::is_non_user_attachment_meta(&a.filename, &a.content_type)
            })
            .map(|a| (a.part_id, Some(a.filename)))
            .collect();
        if list.is_empty() {
            return Err((
                ExitCode::NotFound as i32,
                format!("no downloadable attachments found for message '{msg_id}'"),
            ));
        }
        list
    };

    let mut saved_files = Vec::with_capacity(targets.len());
    for (part_id, hint_name) in targets {
        let dl: AttachmentDownloadResult = rpc_call(
            args,
            "attachments.download",
            AttachmentDownloadParams {
                message_id: MessageId::new(msg_id),
                part_id: part_id.clone(),
            },
            "invalid attachments.download response from daemon",
        )
        .await?;
        let bytes = B64.decode(dl.data_base64.trim()).map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("invalid base64 payload for part '{part_id}': {e}"),
            )
        })?;
        let raw_name = if dl.filename.trim().is_empty() {
            hint_name.as_deref().unwrap_or("")
        } else {
            &dl.filename
        };
        let safe_name = sanitize_attachment_filename(raw_name, &part_id);
        let dest = resolve_non_colliding_path(out_dir, &safe_name, force);
        write_file_atomic(&dest, &bytes).map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("failed writing '{}': {e}", dest.display()),
            )
        })?;
        saved_files.push(SavedAttachmentFile {
            path: dest.display().to_string(),
            filename: safe_name,
            part_id,
            size_bytes: bytes.len() as u64,
            content_type: dl.content_type,
        });
    }

    let payload = DownloadResultJson {
        message_id: msg_id.to_owned(),
        out_dir: out_dir.display().to_string(),
        count: saved_files.len(),
        saved_files,
    };
    emit_output(out, args.json, &payload, || {
        let mut lines: Vec<String> = payload
            .saved_files
            .iter()
            .map(|f| {
                format!(
                    "Saved {} ({}, part {})",
                    f.path,
                    format_bytes(f.size_bytes),
                    f.part_id
                )
            })
            .collect();
        if payload.count > 1 {
            lines.push(format!(
                "Downloaded {} attachments to {}.",
                payload.count, payload.out_dir
            ));
        }
        lines.join("\n")
    })
}

async fn run_receipts<W: Write>(
    args: &CliArgs,
    account: Option<&str>,
    days: u32,
    limit: usize,
    format: ReceiptReportFormat,
    output_path: Option<&Path>,
    out: &mut W,
) -> Result<(), CliErr> {
    if !(1..=MAX_RECEIPTS_DAYS).contains(&days) {
        return Err((
            ExitCode::Usage as i32,
            format!("--days must be between 1 and {MAX_RECEIPTS_DAYS}"),
        ));
    }
    let account_id = parse_optional_account(account).map_err(|m| (ExitCode::Usage as i32, m))?;
    let max_items = limit.clamp(1, MAX_RECEIPTS_LIMIT);
    let mut collected = Vec::new();
    let mut offset = 0usize;
    while collected.len() < max_items {
        let page_limit = (max_items - collected.len()).min(MAX_LIST_LIMIT);
        let page: Vec<IndexedAttachmentItem> = rpc_call(
            args,
            "attachments.list",
            AttachmentsListParams {
                category: Some("pdf_invoice".to_owned()),
                account_id: account_id.clone(),
                query: None,
                limit: page_limit,
                offset,
            },
            "invalid attachments.list response from daemon",
        )
        .await?;
        let count = page.len();
        collected.extend(page);
        if count < page_limit {
            break;
        }
        offset = offset.saturating_add(count);
    }
    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let report = build_receipts_report(
        &collected,
        days,
        account_id.map(|id| id.as_str().to_owned()),
        now_ts,
    );
    let render = || match format {
        ReceiptReportFormat::Text => render_receipts_text(&report),
        ReceiptReportFormat::Markdown => render_receipts_markdown(&report),
        ReceiptReportFormat::Csv => render_receipts_csv(&report),
    };
    if let Some(dest) = output_path {
        let rendered = render();
        if let Some(parent) = dest.parent().filter(|p| !p.as_os_str().is_empty()) {
            std::fs::create_dir_all(parent).map_err(|e| {
                (
                    ExitCode::RemoteError as i32,
                    format!(
                        "failed creating parent directory '{}': {e}",
                        parent.display()
                    ),
                )
            })?;
        }
        write_file_atomic(dest, rendered.as_bytes()).map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("failed writing '{}': {e}", dest.display()),
            )
        })?;
        let meta = ReceiptsOutputMetaJson {
            output: dest.display().to_string(),
            format: format.as_str(),
            bytes_written: rendered.len(),
            receipt_count: report.receipt_count,
            totals_by_currency: &report.totals_by_currency,
        };
        return emit_output(out, args.json, &meta, || {
            format!(
                "Wrote {} receipt report ({} receipts, {} bytes) to {}.",
                meta.format, meta.receipt_count, meta.bytes_written, meta.output
            )
        });
    }
    emit_output(out, args.json, &report, render)
}

fn parse_optional_account(account: Option<&str>) -> Result<Option<AccountId>, String> {
    match account {
        Some(raw) if raw.trim().is_empty() => Err("--account must not be empty".to_owned()),
        Some(raw) => Ok(Some(AccountId::new(raw.trim()))),
        None => Ok(None),
    }
}

fn write_file_atomic(dest: &Path, bytes: &[u8]) -> std::io::Result<()> {
    let parent = dest
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    let tmp = parent.join(format!(".plume-tmp-{}", uuid::Uuid::new_v4().simple()));
    let res = (|| -> std::io::Result<()> {
        let mut f = std::fs::File::create(&tmp)?;
        f.write_all(bytes)?;
        f.flush()
    })();
    if let Err(e) = res {
        let _ = std::fs::remove_file(&tmp);
        return Err(e);
    }
    if let Err(e) = std::fs::rename(&tmp, dest) {
        let _ = std::fs::remove_file(&tmp);
        return Err(e);
    }
    Ok(())
}

async fn rpc_call<P: Serialize, R: DeserializeOwned>(
    args: &CliArgs,
    method: &str,
    params: P,
    invalid_msg: &str,
) -> Result<R, CliErr> {
    let params_val =
        serde_json::to_value(params).map_err(|e| (ExitCode::Usage as i32, e.to_string()))?;
    let val = call_rpc_ok(args, method, params_val).await?;
    serde_json::from_value(val)
        .map_err(|e| (ExitCode::RemoteError as i32, format!("{invalid_msg}: {e}")))
}

fn emit_output<T: Serialize, W: Write>(
    out: &mut W,
    json_mode: bool,
    json_val: &T,
    human_fn: impl FnOnce() -> String,
) -> Result<(), CliErr> {
    let text = if json_mode {
        crate::format_pretty_json(json_val).map_err(|e| (ExitCode::RemoteError as i32, e))?
    } else {
        human_fn()
    };
    writeln!(out, "{text}")
        .map_err(|e| (ExitCode::RemoteError as i32, format!("write output: {e}")))
}

fn format_bytes(bytes: u64) -> String {
    if bytes < 1024 {
        format!("{bytes} B")
    } else if bytes < 1024 * 1024 {
        format!("{:.1} KB", bytes as f64 / 1024.0)
    } else {
        format!("{:.1} MB", bytes as f64 / (1024.0 * 1024.0))
    }
}

pub(crate) fn format_sender(name: Option<&str>, addr: &str) -> String {
    match name.map(str::trim).filter(|s| !s.is_empty()) {
        Some(n) => format!("{n} <{addr}>"),
        None => addr.to_owned(),
    }
}

pub(crate) fn format_utc_date(ts: i64) -> String {
    match time::OffsetDateTime::from_unix_timestamp(ts) {
        Ok(dt) => format!(
            "{:04}-{:02}-{:02}",
            dt.year(),
            u8::from(dt.month()),
            dt.day()
        ),
        Err(_) => ts.to_string(),
    }
}
