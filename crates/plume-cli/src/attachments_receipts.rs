#![forbid(unsafe_code)]

use std::collections::BTreeMap;
use std::path::Path;

use clap::ValueEnum;
use plume_core::{AttachmentCategory, IndexedAttachmentItem};
use serde::{Deserialize, Serialize};

use crate::attachments_cmd::{
    MAX_RECEIPTS_DAYS, format_sender, format_utc_date, render_aligned_table,
};

const SUPPORTED_CURRENCIES: &[&str] = &["USD", "EUR", "GBP", "CNY", "JPY"];

/// Output format for `plume attachments receipts`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum)]
pub enum ReceiptReportFormat {
    Text,
    Markdown,
    Csv,
}

impl ReceiptReportFormat {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Text => "text",
            Self::Markdown => "markdown",
            Self::Csv => "csv",
        }
    }
}

/// Extracted invoice/receipt line item for expense reporting.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ReceiptEntry {
    pub merchant: String,
    pub date_iso: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub currency: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub amount: Option<f64>,
    pub filename: String,
    pub message_id: String,
    pub part_id: String,
    pub sender: String,
    pub subject: String,
    pub size_bytes: u64,
    pub message_date_ts: i64,
}

/// Per-currency expense aggregation summary.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CurrencyTotal {
    pub currency: String,
    pub count: usize,
    pub total_amount: f64,
}

/// Complete expense report produced by `plume attachments receipts`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ReceiptsReport {
    pub days: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub account_id: Option<String>,
    pub receipt_count: usize,
    pub entries: Vec<ReceiptEntry>,
    pub totals_by_currency: Vec<CurrencyTotal>,
}

/// Deterministically extracts the first currency (`USD`/`EUR`/`GBP`/`CNY`/`JPY`) and numeric amount,
/// supporting both US (`1,280.00`) and European (`89,90` / `1.234,56`) decimal conventions.
pub fn extract_currency_amount(text: &str) -> Option<(&'static str, f64)> {
    let bytes = text.as_bytes();
    for (idx, ch) in text.char_indices() {
        if let Some((curr, after)) = match_symbol_at(text, idx, ch) {
            let mut pos = after;
            while bytes.get(pos) == Some(&b' ') {
                pos += 1;
            }
            if let Some((amt, _)) = parse_amount_prefix(&text[pos..], false) {
                return Some((curr, amt));
            }
        }
        if is_word_boundary_before(text, idx)
            && let Some(curr) = match_iso_code(&text[idx..])
            && !text[idx + 3..]
                .chars()
                .next()
                .is_some_and(|c| c.is_ascii_alphabetic())
        {
            let mut pos = idx + 3;
            while matches!(bytes.get(pos), Some(b' ' | b'_' | b'-')) {
                pos += 1;
            }
            if (pos > idx + 3 || bytes.get(idx + 3).is_some_and(u8::is_ascii_digit))
                && let Some((amt, _)) = parse_amount_prefix(&text[pos..], false)
            {
                return Some((curr, amt));
            }
        }
        if bytes[idx].is_ascii_digit()
            && text[..idx]
                .chars()
                .next_back()
                .is_none_or(|c| !c.is_ascii_alphanumeric() && c != '.' && c != ',')
            && let Some((amt, len)) = parse_amount_prefix(&text[idx..], true)
        {
            let mut pos = idx + len;
            while matches!(bytes.get(pos), Some(b' ' | b'_' | b'-')) {
                pos += 1;
            }
            if let Some(curr) = match_iso_code(&text[pos..])
                && !text[pos + 3..]
                    .chars()
                    .next()
                    .is_some_and(|c| c.is_ascii_alphanumeric())
            {
                return Some((curr, amt));
            }
        }
    }
    None
}

fn match_symbol_at(text: &str, idx: usize, ch: char) -> Option<(&'static str, usize)> {
    let after = idx + ch.len_utf8();
    let prefix = &text[..idx];
    let no_alpha_before = prefix
        .chars()
        .next_back()
        .is_none_or(|c| !c.is_ascii_alphabetic());
    match ch {
        '$' if has_tag_suffix(prefix, "US") || no_alpha_before => Some(("USD", after)),
        '€' if no_alpha_before => Some(("EUR", after)),
        '£' if no_alpha_before => Some(("GBP", after)),
        '¥' | '￥' if has_tag_suffix(prefix, "JP") => Some(("JPY", after)),
        '¥' | '￥' if has_tag_suffix(prefix, "CN") => Some(("CNY", after)),
        '¥' | '￥' if no_alpha_before => {
            let has_jpy = text.char_indices().any(|(i, _)| {
                is_word_boundary_before(text, i)
                    && match_iso_code(&text[i..]) == Some("JPY")
                    && !text[i + 3..]
                        .chars()
                        .next()
                        .is_some_and(|c| c.is_ascii_alphanumeric())
            });
            Some((if has_jpy { "JPY" } else { "CNY" }, after))
        }
        _ => None,
    }
}

fn has_tag_suffix(prefix: &str, tag: &str) -> bool {
    let Some(split) = prefix.len().checked_sub(tag.len()) else {
        return false;
    };
    prefix.is_char_boundary(split)
        && prefix[split..].eq_ignore_ascii_case(tag)
        && prefix[..split]
            .chars()
            .next_back()
            .is_none_or(|c| !c.is_ascii_alphanumeric())
}

fn is_word_boundary_before(text: &str, idx: usize) -> bool {
    text[..idx]
        .chars()
        .next_back()
        .is_none_or(|c| !c.is_ascii_alphanumeric())
}

fn match_iso_code(slice: &str) -> Option<&'static str> {
    (slice.len() >= 3 && slice.is_char_boundary(3)).then(|| {
        SUPPORTED_CURRENCIES
            .iter()
            .copied()
            .find(|c| slice[..3].eq_ignore_ascii_case(c))
    })?
}

fn parse_amount_prefix(s: &str, allow_trailing_alpha: bool) -> Option<(f64, usize)> {
    let bytes = s.as_bytes();
    if !bytes.first().is_some_and(u8::is_ascii_digit) {
        return None;
    }
    let mut end = 0;
    while end < bytes.len()
        && (bytes[end].is_ascii_digit()
            || (matches!(bytes[end], b'.' | b',')
                && bytes.get(end + 1).is_some_and(u8::is_ascii_digit)))
    {
        end += 1;
    }
    if !allow_trailing_alpha
        && s[end..]
            .chars()
            .next()
            .is_some_and(|c| c.is_ascii_alphabetic())
    {
        return None;
    }
    parse_numeric_token(&s[..end]).map(|v| (v, end))
}

fn parse_numeric_token(token: &str) -> Option<f64> {
    let is_grouped = |parts: &[&str]| {
        parts.len() >= 2
            && (1..=3).contains(&parts[0].len())
            && parts[1..].iter().all(|g| g.len() == 3)
    };
    let normalized = match (token.rfind('.'), token.rfind(',')) {
        (None, None) => token.to_owned(),
        (Some(_), None) => {
            let parts: Vec<&str> = token.split('.').collect();
            if parts.len() == 2 {
                token.to_owned()
            } else if is_grouped(&parts) {
                parts.concat()
            } else {
                return None;
            }
        }
        (None, Some(_)) => {
            let parts: Vec<&str> = token.split(',').collect();
            if parts.len() == 2 && parts[1].len() <= 2 {
                format!("{}.{}", parts[0], parts[1])
            } else if is_grouped(&parts) {
                parts.concat()
            } else {
                return None;
            }
        }
        (Some(dot_pos), Some(comma_pos)) if dot_pos > comma_pos => {
            let (int_p, frac_p) = (&token[..dot_pos], &token[dot_pos + 1..]);
            let groups: Vec<&str> = int_p.split(',').collect();
            if frac_p.contains('.') || !is_grouped(&groups) {
                return None;
            }
            format!("{}.{frac_p}", groups.concat())
        }
        (Some(_), Some(comma_pos)) => {
            let (int_p, frac_p) = (&token[..comma_pos], &token[comma_pos + 1..]);
            let groups: Vec<&str> = int_p.split('.').collect();
            if frac_p.contains(',') || !(1..=2).contains(&frac_p.len()) || !is_grouped(&groups) {
                return None;
            }
            format!("{}.{frac_p}", groups.concat())
        }
    };
    let val: f64 = normalized.parse().ok()?;
    (val.is_finite() && val >= 0.0).then_some(val)
}

fn round_2dp(v: f64) -> f64 {
    (v * 100.0).round() / 100.0
}

/// Returns true when an attachment item looks like an invoice or receipt candidate.
pub fn is_receipt_candidate(item: &IndexedAttachmentItem) -> bool {
    if item.category == AttachmentCategory::PdfInvoice {
        return true;
    }
    const KEYWORDS: &[&str] = &[
        "invoice",
        "receipt",
        "billing",
        "statement",
        "tax",
        "reimbursement",
        "发票",
        "账单",
        "收据",
        "报销",
    ];
    let (fn_l, subj_l) = (item.filename.to_lowercase(), item.subject.to_lowercase());
    KEYWORDS
        .iter()
        .any(|kw| fn_l.contains(kw) || subj_l.contains(kw))
        || extract_currency_amount(&item.subject).is_some()
        || extract_currency_amount(&item.filename).is_some()
}

/// Extracts a human-friendly merchant label from sender and filename metadata.
pub fn extract_merchant(sender_name: Option<&str>, sender_addr: &str, filename: &str) -> String {
    if let Some(name) = sender_name
        .map(|s| s.trim().trim_matches('"').trim())
        .filter(|s| {
            !s.is_empty()
                && !matches!(
                    s.to_ascii_lowercase().as_str(),
                    "noreply" | "no-reply" | "do-not-reply" | "mailer-daemon"
                )
        })
    {
        return name.to_owned();
    }
    if let Some((_, domain)) = sender_addr.trim().rsplit_once('@')
        && !domain.is_empty()
    {
        return domain.to_ascii_lowercase();
    }
    let trimmed = sender_addr.trim();
    if !trimmed.is_empty() {
        return trimmed.to_owned();
    }
    Path::new(filename)
        .file_stem()
        .and_then(|s| s.to_str())
        .filter(|s| !s.is_empty())
        .unwrap_or("unknown")
        .to_owned()
}

/// Builds a deterministic [`ReceiptsReport`] from attachment items within `days` of `now_ts`.
pub fn build_receipts_report(
    items: &[IndexedAttachmentItem],
    days: u32,
    account_id: Option<String>,
    now_ts: i64,
) -> ReceiptsReport {
    let clamped_days = days.clamp(1, MAX_RECEIPTS_DAYS);
    let cutoff_ts = now_ts.saturating_sub(i64::from(clamped_days) * 86_400);
    let mut entries: Vec<ReceiptEntry> = items
        .iter()
        .filter(|item| item.message_date_ts >= cutoff_ts && is_receipt_candidate(item))
        .map(|item| {
            let detected = extract_currency_amount(&item.subject)
                .or_else(|| extract_currency_amount(&item.filename));
            ReceiptEntry {
                merchant: extract_merchant(
                    item.sender_name.as_deref(),
                    &item.sender_addr,
                    &item.filename,
                ),
                date_iso: format_utc_date(item.message_date_ts),
                currency: detected.map(|(c, _)| c.to_owned()),
                amount: detected.map(|(_, a)| round_2dp(a)),
                filename: item.filename.clone(),
                message_id: item.message_id.as_str().to_owned(),
                part_id: item.part_id.clone(),
                sender: format_sender(item.sender_name.as_deref(), &item.sender_addr),
                subject: item.subject.clone(),
                size_bytes: item.size_bytes,
                message_date_ts: item.message_date_ts,
            }
        })
        .collect();
    entries.sort_by(|a, b| {
        b.message_date_ts
            .cmp(&a.message_date_ts)
            .then_with(|| a.message_id.cmp(&b.message_id))
            .then_with(|| a.part_id.cmp(&b.part_id))
    });

    let mut by_curr: BTreeMap<String, (usize, f64)> = BTreeMap::new();
    for entry in &entries {
        if let (Some(curr), Some(amt)) = (&entry.currency, entry.amount) {
            let slot = by_curr.entry(curr.clone()).or_insert((0, 0.0));
            slot.0 += 1;
            slot.1 += amt;
        }
    }
    let totals_by_currency = by_curr
        .into_iter()
        .map(|(currency, (count, total))| CurrencyTotal {
            currency,
            count,
            total_amount: round_2dp(total),
        })
        .collect();
    ReceiptsReport {
        days: clamped_days,
        account_id,
        receipt_count: entries.len(),
        entries,
        totals_by_currency,
    }
}

/// Renders a [`ReceiptsReport`] as crisp aligned terminal text with per-currency totals.
pub fn render_receipts_text(report: &ReceiptsReport) -> String {
    let scope = report.account_id.as_deref().unwrap_or("all accounts");
    let mut out = format!(
        "Plume Receipts & Expense Ledger (last {} days, scope: {})\nReceipts: {}\n",
        report.days, scope, report.receipt_count
    );
    if report.entries.is_empty() {
        out.push_str("\nNo matching receipts or invoices found.");
        return out;
    }
    let headers = [
        "DATE",
        "MERCHANT",
        "CURRENCY",
        "AMOUNT",
        "FILENAME",
        "MESSAGE_ID",
    ];
    let rows: Vec<[String; 6]> = report
        .entries
        .iter()
        .map(|e| {
            [
                e.date_iso.clone(),
                e.merchant.clone(),
                e.currency.clone().unwrap_or_else(|| "-".to_owned()),
                e.amount
                    .map(|a| format!("{a:.2}"))
                    .unwrap_or_else(|| "-".to_owned()),
                e.filename.clone(),
                e.message_id.clone(),
            ]
        })
        .collect();
    out.push('\n');
    out.push_str(&render_aligned_table(&headers, &rows));
    out.push_str("\n\nTotals by Currency:\n");
    if report.totals_by_currency.is_empty() {
        out.push_str("  (no amounts detected)");
    } else {
        for (i, t) in report.totals_by_currency.iter().enumerate() {
            if i > 0 {
                out.push('\n');
            }
            let noun = if t.count == 1 { "receipt" } else { "receipts" };
            out.push_str(&format!(
                "  {}: {:.2} ({} {})",
                t.currency, t.total_amount, t.count, noun
            ));
        }
    }
    out
}

/// Renders a [`ReceiptsReport`] as a GitHub-Flavored Markdown expense report.
pub fn render_receipts_markdown(report: &ReceiptsReport) -> String {
    let esc = |s: &str| s.replace('|', "\\|").replace(['\r', '\n'], " ");
    let scope = report.account_id.as_deref().unwrap_or("all accounts");
    let mut out = format!(
        "# Plume Receipts & Expense Ledger\n\n- **Window**: Last {} days\n- **Scope**: `{}`\n- **Receipts**: {}\n\n",
        report.days, scope, report.receipt_count
    );
    if report.entries.is_empty() {
        out.push_str("_No matching receipts or invoices found._\n");
        return out;
    }
    out.push_str("| Date | Merchant | Currency | Amount | Filename | Sender | Message ID |\n| --- | --- | --- | ---: | --- | --- | --- |\n");
    for e in &report.entries {
        let amt = e
            .amount
            .map(|a| format!("{a:.2}"))
            .unwrap_or_else(|| "-".to_owned());
        out.push_str(&format!(
            "| {} | {} | {} | {} | `{}` | {} | `{}` |\n",
            esc(&e.date_iso),
            esc(&e.merchant),
            esc(e.currency.as_deref().unwrap_or("-")),
            amt,
            esc(&e.filename),
            esc(&e.sender),
            esc(&e.message_id)
        ));
    }
    out.push_str("\n## Totals by Currency\n\n");
    if report.totals_by_currency.is_empty() {
        out.push_str("_No amounts detected._\n");
    } else {
        out.push_str("| Currency | Receipts | Total |\n| --- | ---: | ---: |\n");
        for t in &report.totals_by_currency {
            out.push_str(&format!(
                "| {} | {} | {:.2} |\n",
                t.currency, t.count, t.total_amount
            ));
        }
    }
    out
}

/// Neutralizes spreadsheet formula-injection prefixes (`=`, `+`, `-`, `@`, `\t`, `\r`) with `'`.
pub fn neutralize_csv_formula(cell: &str) -> String {
    let triggers = ['=', '+', '-', '@', '\t', '\r'];
    if cell.starts_with(triggers) || cell.trim_start_matches(' ').starts_with(triggers) {
        format!("'{cell}")
    } else {
        cell.to_owned()
    }
}

/// Renders a [`ReceiptsReport`] as UTF-8 BOM RFC 4180 CSV with formula-injection neutralization.
pub fn render_receipts_csv(report: &ReceiptsReport) -> String {
    let escape_csv = |cell: &str| {
        let safe = neutralize_csv_formula(cell);
        if safe.contains([',', '"', '\n', '\r']) {
            format!("\"{}\"", safe.replace('"', "\"\""))
        } else {
            safe
        }
    };
    let mut out = String::from(
        "\u{FEFF}date_iso,merchant,currency,amount,filename,message_id,part_id,sender,subject,size_bytes\r\n",
    );
    for e in &report.entries {
        let amt = e.amount.map(|a| format!("{a:.2}")).unwrap_or_default();
        let fields = [
            e.date_iso.as_str(),
            e.merchant.as_str(),
            e.currency.as_deref().unwrap_or(""),
            amt.as_str(),
            e.filename.as_str(),
            e.message_id.as_str(),
            e.part_id.as_str(),
            e.sender.as_str(),
            e.subject.as_str(),
        ];
        for (i, f) in fields.iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            out.push_str(&escape_csv(f));
        }
        out.push_str(&format!(",{}\r\n", e.size_bytes));
    }
    out
}
