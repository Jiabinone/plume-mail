#![forbid(unsafe_code)]

use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use plume_core::{EmailAddress, MessageDetail};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, HashMap, HashSet};
use std::fs::File;
use std::io::{BufRead, BufReader, Read, Write};
use std::path::{Component, Path};
use time::OffsetDateTime;
use time::format_description::well_known::{Rfc2822, Rfc3339};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DateRange {
    pub earliest_ts: i64,
    pub latest_ts: i64,
    pub earliest_iso: String,
    pub latest_iso: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SenderCount {
    pub address: String,
    pub count: usize,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ArchiveInspectionReport {
    pub path: String,
    pub kind: String,
    pub message_count: usize,
    pub total_bytes: u64,
    pub sha256: String,
    pub date_range: Option<DateRange>,
    pub unique_senders: usize,
    pub top_senders: Vec<SenderCount>,
    pub warnings: Vec<String>,
    pub valid: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExportedMessageEntry {
    pub message_id: String,
    pub account_id: String,
    pub folder_path: String,
    pub subject: String,
    pub from: String,
    pub date_ts: i64,
    pub filename: String,
    pub size_bytes: u64,
    pub sha256: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExportManifest {
    pub format: String,
    pub exported_at_ts: i64,
    pub message_count: usize,
    pub total_bytes: u64,
    pub sha256: String,
    pub messages: Vec<ExportedMessageEntry>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExportReport {
    pub format: String,
    pub output_path: String,
    pub exported_count: usize,
    pub total_bytes: u64,
    pub sha256: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub manifest_path: Option<String>,
}

/// Strips CR/LF and control characters from a header value to prevent header injection.
pub fn sanitize_header_value(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len());
    let mut prev_space = false;
    for ch in raw.chars() {
        if ch == '\r' || ch == '\n' {
            if !prev_space && !out.is_empty() {
                out.push(' ');
                prev_space = true;
            }
            continue;
        }
        if ch.is_control() && ch != '\t' {
            continue;
        }
        let mapped = if ch == '\t' { ' ' } else { ch };
        if mapped == ' ' {
            if !prev_space && !out.is_empty() {
                out.push(' ');
                prev_space = true;
            }
        } else {
            out.push(mapped);
            prev_space = false;
        }
    }
    out.trim().to_owned()
}

/// Sanitizes an email address token (no whitespace or control chars).
fn sanitize_address_token(raw: &str) -> String {
    raw.chars()
        .filter(|ch| !ch.is_control() && !ch.is_whitespace() && *ch != '<' && *ch != '>')
        .collect()
}

fn encode_rfc2047_if_needed(text: &str) -> String {
    if text.is_ascii() {
        text.to_owned()
    } else {
        format!("=?UTF-8?B?{}?=", B64.encode(text.as_bytes()))
    }
}

fn format_mailbox(addr: &EmailAddress) -> String {
    let email = sanitize_address_token(&addr.address);
    let email = if email.is_empty() {
        "unknown@invalid".to_owned()
    } else {
        email
    };
    let Some(raw_name) = addr.name.as_deref() else {
        return format!("<{email}>");
    };
    let name = sanitize_header_value(raw_name);
    if name.is_empty() {
        return format!("<{email}>");
    }
    if name.is_ascii() {
        let needs_quotes = name.chars().any(|c| {
            matches!(
                c,
                '(' | ')' | '<' | '>' | '@' | ',' | ';' | ':' | '\\' | '"' | '[' | ']' | '.'
            )
        });
        if needs_quotes {
            let escaped = name.replace('\\', "\\\\").replace('"', "\\\"");
            format!("\"{escaped}\" <{email}>")
        } else {
            format!("{name} <{email}>")
        }
    } else {
        format!("{} <{email}>", encode_rfc2047_if_needed(&name))
    }
}

fn format_address_list(addrs: &[EmailAddress]) -> String {
    addrs
        .iter()
        .map(format_mailbox)
        .collect::<Vec<_>>()
        .join(", ")
}

fn format_rfc2822_date(ts: i64) -> String {
    let dt = OffsetDateTime::from_unix_timestamp(ts).unwrap_or(OffsetDateTime::UNIX_EPOCH);
    dt.format(&Rfc2822)
        .unwrap_or_else(|_| "Thu, 01 Jan 1970 00:00:00 +0000".to_owned())
}

fn format_asctime_utc(ts: i64) -> String {
    let dt = OffsetDateTime::from_unix_timestamp(ts).unwrap_or(OffsetDateTime::UNIX_EPOCH);
    let wday = match dt.weekday() {
        time::Weekday::Sunday => "Sun",
        time::Weekday::Monday => "Mon",
        time::Weekday::Tuesday => "Tue",
        time::Weekday::Wednesday => "Wed",
        time::Weekday::Thursday => "Thu",
        time::Weekday::Friday => "Fri",
        time::Weekday::Saturday => "Sat",
    };
    let month = match dt.month() {
        time::Month::January => "Jan",
        time::Month::February => "Feb",
        time::Month::March => "Mar",
        time::Month::April => "Apr",
        time::Month::May => "May",
        time::Month::June => "Jun",
        time::Month::July => "Jul",
        time::Month::August => "Aug",
        time::Month::September => "Sep",
        time::Month::October => "Oct",
        time::Month::November => "Nov",
        time::Month::December => "Dec",
    };
    format!(
        "{wday} {month} {:>2} {:02}:{:02}:{:02} {:04}",
        dt.day(),
        dt.hour(),
        dt.minute(),
        dt.second(),
        dt.year()
    )
}

fn format_message_id(detail: &MessageDetail) -> String {
    if let Some(raw) = detail.summary.message_id_header.as_deref() {
        let cleaned = sanitize_header_value(raw);
        if !cleaned.is_empty() {
            if cleaned.starts_with('<') && cleaned.ends_with('>') {
                return cleaned;
            }
            return format!("<{}>", cleaned.trim_matches(|c| c == '<' || c == '>'));
        }
    }
    let id_token: String = detail
        .summary
        .id
        .as_str()
        .chars()
        .map(|c| {
            if c.is_ascii_alphanumeric() || c == '-' || c == '.' {
                c
            } else {
                '-'
            }
        })
        .collect();
    let id_token = if id_token.is_empty() {
        "msg".to_owned()
    } else {
        id_token
    };
    format!("<{id_token}@plume.local>")
}

fn normalize_crlf(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + s.len() / 16);
    let mut chars = s.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '\r' {
            if chars.peek() == Some(&'\n') {
                chars.next();
            }
            out.push_str("\r\n");
        } else if c == '\n' {
            out.push_str("\r\n");
        } else {
            out.push(c);
        }
    }
    out
}

fn choose_boundary(detail: &MessageDetail, text: &str, html: &str) -> String {
    let mut hasher = Sha256::new();
    hasher.update(detail.summary.id.as_str().as_bytes());
    hasher.update(text.as_bytes());
    hasher.update(html.as_bytes());
    let digest = hex_encode(&hasher.finalize());
    let mut candidate = format!("plume-alt-{}", &digest[..16]);
    let mut counter = 0usize;
    while text.contains(&candidate) || html.contains(&candidate) {
        counter += 1;
        candidate = format!("plume-alt-{}-{counter}", &digest[..12]);
    }
    candidate
}

/// Synthesizes a standards-compliant RFC 5322 `.eml` representation from a `MessageDetail`.
pub fn synthesize_eml(detail: &MessageDetail) -> String {
    let mut out = String::new();
    out.push_str(&format!(
        "From: {}\r\n",
        format_mailbox(&detail.summary.from)
    ));
    if !detail.summary.to.is_empty() {
        out.push_str(&format!(
            "To: {}\r\n",
            format_address_list(&detail.summary.to)
        ));
    }
    if !detail.cc.is_empty() {
        out.push_str(&format!("Cc: {}\r\n", format_address_list(&detail.cc)));
    }
    let clean_subject = sanitize_header_value(&detail.summary.subject);
    out.push_str(&format!(
        "Subject: {}\r\n",
        encode_rfc2047_if_needed(&clean_subject)
    ));
    out.push_str(&format!(
        "Date: {}\r\n",
        format_rfc2822_date(detail.summary.date_ts)
    ));
    out.push_str(&format!("Message-ID: {}\r\n", format_message_id(detail)));
    if let Some(in_reply_to) = detail.in_reply_to.as_deref() {
        let cleaned = sanitize_header_value(in_reply_to);
        if !cleaned.is_empty() {
            out.push_str(&format!("In-Reply-To: {cleaned}\r\n"));
        }
    }
    if !detail.references.is_empty() {
        let refs: Vec<String> = detail
            .references
            .iter()
            .map(|r| sanitize_header_value(r))
            .filter(|r| !r.is_empty())
            .collect();
        if !refs.is_empty() {
            out.push_str(&format!("References: {}\r\n", refs.join(" ")));
        }
    }
    out.push_str("MIME-Version: 1.0\r\n");

    let text_norm = normalize_crlf(&detail.text_body);
    if let Some(html_raw) = detail.html_body.as_deref().filter(|h| !h.is_empty()) {
        let html_norm = normalize_crlf(html_raw);
        let boundary = choose_boundary(detail, &text_norm, &html_norm);
        out.push_str(&format!(
            "Content-Type: multipart/alternative; boundary=\"{boundary}\"\r\n\r\n"
        ));
        out.push_str(&format!("--{boundary}\r\n"));
        out.push_str("Content-Type: text/plain; charset=\"utf-8\"\r\n");
        out.push_str("Content-Transfer-Encoding: 8bit\r\n\r\n");
        out.push_str(&text_norm);
        if !text_norm.ends_with("\r\n") {
            out.push_str("\r\n");
        }
        out.push_str(&format!("--{boundary}\r\n"));
        out.push_str("Content-Type: text/html; charset=\"utf-8\"\r\n");
        out.push_str("Content-Transfer-Encoding: 8bit\r\n\r\n");
        out.push_str(&html_norm);
        if !html_norm.ends_with("\r\n") {
            out.push_str("\r\n");
        }
        out.push_str(&format!("--{boundary}--\r\n"));
    } else {
        out.push_str("Content-Type: text/plain; charset=\"utf-8\"\r\n");
        out.push_str("Content-Transfer-Encoding: 8bit\r\n\r\n");
        out.push_str(&text_norm);
        if !text_norm.ends_with("\r\n") {
            out.push_str("\r\n");
        }
    }

    out
}

/// Writes messages as an RFC 4155 MBOX stream with `From ` separator lines and `>From ` body escaping.
pub fn write_mbox(details: &[MessageDetail], writer: &mut impl Write) -> Result<usize, String> {
    let mut written = 0usize;
    for detail in details {
        let envelope = {
            let addr = sanitize_address_token(&detail.summary.from.address);
            if addr.is_empty() {
                "MAILER-DAEMON".to_owned()
            } else {
                addr
            }
        };
        let asctime = format_asctime_utc(detail.summary.date_ts);
        writeln!(writer, "From {envelope} {asctime}").map_err(|e| format!("write mbox: {e}"))?;

        let eml = synthesize_eml(detail).replace("\r\n", "\n");
        let (headers, body) = match eml.split_once("\n\n") {
            Some((h, b)) => (h, b),
            None => (eml.as_str(), ""),
        };

        writeln!(writer, "{headers}").map_err(|e| format!("write mbox headers: {e}"))?;
        writeln!(writer).map_err(|e| format!("write mbox separator: {e}"))?;

        for line in body.split_terminator('\n') {
            let escaped_needed = line.trim_start_matches('>').starts_with("From ");
            if escaped_needed {
                writeln!(writer, ">{line}").map_err(|e| format!("write mbox body: {e}"))?;
            } else {
                writeln!(writer, "{line}").map_err(|e| format!("write mbox body: {e}"))?;
            }
        }
        writeln!(writer).map_err(|e| format!("write mbox trailing newline: {e}"))?;
        written += 1;
    }
    writer.flush().map_err(|e| format!("flush mbox: {e}"))?;
    Ok(written)
}

/// Sanitizes an arbitrary string into a single path-safe filename stem (no `/`, `\`, `..`, or control chars).
pub fn sanitize_filename_component(raw: &str, max_chars: usize) -> String {
    let mut out = String::new();
    let mut prev_underscore = false;
    for ch in raw.chars() {
        if out.chars().count() >= max_chars {
            break;
        }
        let unsafe_char = ch.is_control()
            || matches!(
                ch,
                '/' | '\\' | ':' | '*' | '?' | '"' | '<' | '>' | '|' | '\0'
            );
        if unsafe_char || ch.is_whitespace() {
            if !prev_underscore && !out.is_empty() {
                out.push('_');
                prev_underscore = true;
            }
        } else {
            out.push(ch);
            prev_underscore = false;
        }
    }
    let trimmed = out.trim_matches(|c| c == '_' || c == '.');
    if trimmed.is_empty() || trimmed == "." || trimmed == ".." {
        "message".to_owned()
    } else {
        trimmed.to_owned()
    }
}

fn build_unique_eml_filename(
    index: usize,
    detail: &MessageDetail,
    used_names: &mut HashSet<String>,
) -> String {
    let stem = sanitize_filename_component(&detail.summary.subject, 64);
    let mut hasher = Sha256::new();
    hasher.update(detail.summary.id.as_str().as_bytes());
    let short_hash = &hex_encode(&hasher.finalize())[..8];
    let mut candidate = format!("{:04}_{stem}_{short_hash}.eml", index + 1);
    let mut suffix = 1usize;
    while used_names.contains(&candidate) {
        suffix += 1;
        candidate = format!("{:04}_{stem}_{short_hash}_{suffix}.eml", index + 1);
    }
    used_names.insert(candidate.clone());
    candidate
}

/// Exports messages into an RFC 4155 `.mbox` file and returns an `ExportReport`.
pub fn export_mbox_file(details: &[MessageDetail], output: &Path) -> Result<ExportReport, String> {
    if let Some(parent) = output.parent().filter(|p| !p.as_os_str().is_empty()) {
        std::fs::create_dir_all(parent)
            .map_err(|e| format!("create output parent dir {}: {e}", parent.display()))?;
    }
    let mut buf = Vec::new();
    let exported_count = write_mbox(details, &mut buf)?;
    let total_bytes = buf.len() as u64;
    let sha256 = sha256_hex(&buf);
    std::fs::write(output, &buf)
        .map_err(|e| format!("write mbox file {}: {e}", output.display()))?;

    Ok(ExportReport {
        format: "mbox".to_owned(),
        output_path: output.display().to_string(),
        exported_count,
        total_bytes,
        sha256,
        manifest_path: None,
    })
}

/// Exports messages into individual RFC 5322 `.eml` files in `output_dir` alongside `manifest.json`.
pub fn export_eml_dir(
    details: &[MessageDetail],
    output_dir: &Path,
) -> Result<ExportReport, String> {
    std::fs::create_dir_all(output_dir)
        .map_err(|e| format!("create output dir {}: {e}", output_dir.display()))?;

    let mut used_names = HashSet::new();
    let mut entries = Vec::with_capacity(details.len());
    let mut total_bytes = 0u64;

    for (idx, detail) in details.iter().enumerate() {
        let filename = build_unique_eml_filename(idx, detail, &mut used_names);
        let rel = Path::new(&filename);
        let mut comps = rel.components();
        match (comps.next(), comps.next()) {
            (Some(Component::Normal(_)), None) => {}
            _ => return Err(format!("unsafe generated filename '{filename}'")),
        }

        let eml_bytes = synthesize_eml(detail).into_bytes();
        let size_bytes = eml_bytes.len() as u64;
        let file_sha = sha256_hex(&eml_bytes);
        let file_path = output_dir.join(rel);
        std::fs::write(&file_path, &eml_bytes)
            .map_err(|e| format!("write eml {}: {e}", file_path.display()))?;

        total_bytes += size_bytes;
        entries.push(ExportedMessageEntry {
            message_id: detail.summary.id.as_str().to_owned(),
            account_id: detail.summary.account_id.as_str().to_owned(),
            folder_path: detail.summary.folder_path.as_str().to_owned(),
            subject: detail.summary.subject.clone(),
            from: detail.summary.from.address.clone(),
            date_ts: detail.summary.date_ts,
            filename,
            size_bytes,
            sha256: file_sha,
        });
    }

    let manifest_sha = compute_manifest_entries_sha(&entries);
    let manifest = ExportManifest {
        format: "eml".to_owned(),
        exported_at_ts: OffsetDateTime::now_utc().unix_timestamp(),
        message_count: entries.len(),
        total_bytes,
        sha256: manifest_sha,
        messages: entries,
    };

    let manifest_path = output_dir.join("manifest.json");
    let manifest_bytes = serde_json::to_vec_pretty(&manifest)
        .map_err(|e| format!("serialize manifest.json: {e}"))?;
    std::fs::write(&manifest_path, &manifest_bytes)
        .map_err(|e| format!("write manifest.json: {e}"))?;

    let report_sha = sha256_hex(&manifest_bytes);
    Ok(ExportReport {
        format: "eml".to_owned(),
        output_path: output_dir.display().to_string(),
        exported_count: manifest.message_count,
        total_bytes,
        sha256: report_sha,
        manifest_path: Some(manifest_path.display().to_string()),
    })
}

fn compute_manifest_entries_sha(entries: &[ExportedMessageEntry]) -> String {
    let mut hasher = Sha256::new();
    for entry in entries {
        hasher.update(entry.filename.as_bytes());
        hasher.update(b":");
        hasher.update(entry.sha256.as_bytes());
        hasher.update(b"\n");
    }
    hex_encode(&hasher.finalize())
}

/// Inspects a local `.mbox` file, `.eml` file, or `.eml` directory without a running daemon.
pub fn inspect_archive(path: &Path) -> Result<ArchiveInspectionReport, String> {
    let meta =
        std::fs::metadata(path).map_err(|e| format!("cannot access {}: {e}", path.display()))?;
    if meta.is_dir() {
        inspect_eml_dir(path)
    } else if path
        .extension()
        .and_then(|e| e.to_str())
        .is_some_and(|e| e.eq_ignore_ascii_case("eml"))
    {
        inspect_single_eml(path)
    } else {
        inspect_mbox_file(path)
    }
}

#[derive(Default)]
struct InspectAccumulator {
    message_count: usize,
    total_bytes: u64,
    earliest_ts: Option<i64>,
    latest_ts: Option<i64>,
    sender_counts: HashMap<String, usize>,
    warnings: Vec<String>,
}

impl InspectAccumulator {
    fn record_headers(
        &mut self,
        label: &str,
        headers: &BTreeMap<String, String>,
        has_blank_sep: bool,
    ) {
        self.message_count += 1;

        if !has_blank_sep {
            self.warnings
                .push(format!("{label}: missing blank header/body separator line"));
        }

        match headers.get("from").map(String::as_str) {
            Some(from_val) if !from_val.trim().is_empty() => {
                let decoded = decode_rfc2047(from_val);
                let addr = extract_email_addr(&decoded);
                if addr.is_empty() {
                    self.warnings
                        .push(format!("{label}: empty sender address in From header"));
                } else {
                    *self.sender_counts.entry(addr).or_insert(0) += 1;
                }
            }
            _ => {
                self.warnings.push(format!("{label}: missing From header"));
            }
        }

        if !headers.contains_key("subject") {
            self.warnings
                .push(format!("{label}: missing Subject header"));
        }

        match headers.get("date").map(String::as_str) {
            Some(date_val) if !date_val.trim().is_empty() => {
                if let Ok(dt) = OffsetDateTime::parse(date_val.trim(), &Rfc2822) {
                    let ts = dt.unix_timestamp();
                    self.earliest_ts = Some(self.earliest_ts.map_or(ts, |e| e.min(ts)));
                    self.latest_ts = Some(self.latest_ts.map_or(ts, |l| l.max(ts)));
                } else {
                    self.warnings
                        .push(format!("{label}: unparseable Date header '{date_val}'"));
                }
            }
            _ => {
                self.warnings.push(format!("{label}: missing Date header"));
            }
        }
    }

    fn into_report(mut self, path: &Path, kind: &str, sha256: String) -> ArchiveInspectionReport {
        if self.message_count == 0 {
            self.warnings
                .push("archive contains zero messages".to_owned());
        }

        let date_range = match (self.earliest_ts, self.latest_ts) {
            (Some(earliest_ts), Some(latest_ts)) => Some(DateRange {
                earliest_ts,
                latest_ts,
                earliest_iso: format_iso_utc(earliest_ts),
                latest_iso: format_iso_utc(latest_ts),
            }),
            _ => None,
        };

        let unique_senders = self.sender_counts.len();
        let mut top_senders: Vec<SenderCount> = self
            .sender_counts
            .into_iter()
            .map(|(address, count)| SenderCount { address, count })
            .collect();
        top_senders.sort_by(|a, b| {
            b.count
                .cmp(&a.count)
                .then_with(|| a.address.cmp(&b.address))
        });
        top_senders.truncate(10);

        let valid = self.warnings.is_empty() && self.message_count > 0;
        ArchiveInspectionReport {
            path: path.display().to_string(),
            kind: kind.to_owned(),
            message_count: self.message_count,
            total_bytes: self.total_bytes,
            sha256,
            date_range,
            unique_senders,
            top_senders,
            warnings: self.warnings,
            valid,
        }
    }
}

fn is_mbox_from_separator(line: &str) -> bool {
    let Some(rest) = line.strip_prefix("From ") else {
        return false;
    };
    let mut parts = rest.split_whitespace();
    let envelope = parts.next();
    let remaining = parts.count();
    envelope.is_some_and(|e| !e.is_empty()) && remaining >= 4
}

fn inspect_mbox_file(path: &Path) -> Result<ArchiveInspectionReport, String> {
    let file = File::open(path).map_err(|e| format!("open {}: {e}", path.display()))?;
    let mut reader = BufReader::new(file);
    let mut hasher = Sha256::new();
    let mut acc = InspectAccumulator::default();

    let mut raw_buf = Vec::new();
    let mut in_message = false;
    let mut in_headers = false;
    let mut has_blank_sep = false;
    let mut cur_headers = BTreeMap::new();
    let mut last_header_key: Option<String> = None;
    let mut saw_non_from_before_first = false;

    loop {
        raw_buf.clear();
        let n = reader
            .read_until(b'\n', &mut raw_buf)
            .map_err(|e| format!("read {}: {e}", path.display()))?;
        if n == 0 {
            break;
        }
        hasher.update(&raw_buf);
        acc.total_bytes += n as u64;

        let line = String::from_utf8_lossy(&raw_buf);
        let trimmed = line.trim_end_matches(['\r', '\n']);

        if is_mbox_from_separator(trimmed) {
            if in_message {
                let idx = acc.message_count + 1;
                acc.record_headers(&format!("message #{idx}"), &cur_headers, has_blank_sep);
            }
            in_message = true;
            in_headers = true;
            has_blank_sep = false;
            cur_headers.clear();
            last_header_key = None;
            continue;
        }

        if !in_message {
            if !trimmed.is_empty() && !saw_non_from_before_first {
                saw_non_from_before_first = true;
                acc.warnings
                    .push("missing RFC 4155 'From ' separator before initial content".to_owned());
            }
            continue;
        }

        if in_headers {
            if trimmed.is_empty() {
                in_headers = false;
                has_blank_sep = true;
                last_header_key = None;
            } else {
                parse_header_line(trimmed, &mut cur_headers, &mut last_header_key);
            }
        }
    }

    if in_message {
        let idx = acc.message_count + 1;
        acc.record_headers(&format!("message #{idx}"), &cur_headers, has_blank_sep);
    }

    let sha256 = hex_encode(&hasher.finalize());
    Ok(acc.into_report(path, "mbox", sha256))
}

fn inspect_single_eml(path: &Path) -> Result<ArchiveInspectionReport, String> {
    let bytes = std::fs::read(path).map_err(|e| format!("read {}: {e}", path.display()))?;
    let mut acc = InspectAccumulator {
        total_bytes: bytes.len() as u64,
        ..Default::default()
    };
    let label = path
        .file_name()
        .and_then(|s| s.to_str())
        .unwrap_or("message.eml");
    parse_eml_bytes_into(label, &bytes, &mut acc);
    let sha256 = sha256_hex(&bytes);
    Ok(acc.into_report(path, "eml_file", sha256))
}

fn inspect_eml_dir(dir: &Path) -> Result<ArchiveInspectionReport, String> {
    let mut eml_files = Vec::new();
    let rd = std::fs::read_dir(dir).map_err(|e| format!("read dir {}: {e}", dir.display()))?;
    for entry in rd {
        let entry = entry.map_err(|e| format!("read dir entry: {e}"))?;
        let p = entry.path();
        if p.is_file()
            && p.extension()
                .and_then(|e| e.to_str())
                .is_some_and(|e| e.eq_ignore_ascii_case("eml"))
            && let Some(name) = p.file_name().and_then(|s| s.to_str())
        {
            eml_files.push((name.to_owned(), p));
        }
    }
    eml_files.sort_by(|a, b| a.0.cmp(&b.0));

    let mut acc = InspectAccumulator::default();
    let mut file_hashes = BTreeMap::new();

    for (name, p) in &eml_files {
        let bytes = std::fs::read(p).map_err(|e| format!("read {}: {e}", p.display()))?;
        acc.total_bytes += bytes.len() as u64;
        file_hashes.insert(name.clone(), sha256_hex(&bytes));
        parse_eml_bytes_into(name, &bytes, &mut acc);
    }

    let manifest_path = dir.join("manifest.json");
    if manifest_path.is_file() {
        match std::fs::read(&manifest_path)
            .ok()
            .and_then(|b| serde_json::from_slice::<ExportManifest>(&b).ok())
        {
            Some(manifest) => {
                if manifest.message_count != manifest.messages.len() {
                    acc.warnings.push(format!(
                        "manifest message_count ({}) does not match manifest entries ({})",
                        manifest.message_count,
                        manifest.messages.len()
                    ));
                }
                let expected_manifest_sha = compute_manifest_entries_sha(&manifest.messages);
                if !manifest.sha256.eq_ignore_ascii_case(&expected_manifest_sha) {
                    acc.warnings.push(format!(
                        "manifest sha256 mismatch (expected {}, got {})",
                        expected_manifest_sha, manifest.sha256
                    ));
                }
                let mut indexed_files = HashSet::with_capacity(manifest.messages.len());
                for entry in &manifest.messages {
                    indexed_files.insert(entry.filename.as_str());
                    match file_hashes.get(&entry.filename) {
                        None => acc.warnings.push(format!(
                            "manifest entry '{}' is missing on disk",
                            entry.filename
                        )),
                        Some(actual) if actual != &entry.sha256 => acc.warnings.push(format!(
                            "manifest checksum mismatch for '{}'",
                            entry.filename
                        )),
                        Some(_) => {}
                    }
                }
                for name in file_hashes.keys() {
                    if !indexed_files.contains(name.as_str()) {
                        acc.warnings.push(format!(
                            "unindexed .eml file '{}' is not listed in manifest.json",
                            name
                        ));
                    }
                }
            }
            None => acc
                .warnings
                .push("manifest.json is present but could not be parsed".to_owned()),
        }
    }

    let mut hasher = Sha256::new();
    for (name, digest) in &file_hashes {
        hasher.update(name.as_bytes());
        hasher.update(b":");
        hasher.update(digest.as_bytes());
        hasher.update(b"\n");
    }
    let dir_sha = hex_encode(&hasher.finalize());
    Ok(acc.into_report(dir, "eml_dir", dir_sha))
}

fn parse_eml_bytes_into(label: &str, bytes: &[u8], acc: &mut InspectAccumulator) {
    if bytes.is_empty() {
        acc.warnings.push(format!("{label}: empty .eml file"));
        return;
    }
    let text = String::from_utf8_lossy(bytes);
    let mut headers = BTreeMap::new();
    let mut last_key: Option<String> = None;
    let mut has_blank_sep = false;

    for (idx, raw_line) in text.lines().enumerate() {
        let line = raw_line.trim_end_matches('\r');
        if idx == 0 && is_mbox_from_separator(line) {
            acc.warnings.push(format!(
                "{label}: unexpected MBOX 'From ' line in .eml file"
            ));
            continue;
        }
        if line.is_empty() {
            has_blank_sep = true;
            break;
        }
        parse_header_line(line, &mut headers, &mut last_key);
    }

    acc.record_headers(label, &headers, has_blank_sep);
}

fn parse_header_line(
    line: &str,
    headers: &mut BTreeMap<String, String>,
    last_key: &mut Option<String>,
) {
    if line.starts_with(' ') || line.starts_with('\t') {
        if let Some(key) = last_key.as_ref()
            && let Some(val) = headers.get_mut(key)
        {
            val.push(' ');
            val.push_str(line.trim());
        }
        return;
    }
    if let Some((name, value)) = line.split_once(':') {
        let key = name.trim().to_ascii_lowercase();
        if !key.is_empty() {
            let v = value.trim().to_owned();
            headers
                .entry(key.clone())
                .and_modify(|existing| {
                    existing.push_str(", ");
                    existing.push_str(&v);
                })
                .or_insert(v);
            *last_key = Some(key);
        }
    }
}

fn extract_email_addr(raw: &str) -> String {
    if let (Some(start), Some(end)) = (raw.rfind('<'), raw.rfind('>'))
        && start < end
    {
        return raw[start + 1..end].trim().to_ascii_lowercase();
    }
    raw.split_whitespace()
        .find(|tok| tok.contains('@'))
        .unwrap_or(raw)
        .trim_matches(|c| matches!(c, '<' | '>' | '"' | '\'' | ',' | ';'))
        .to_ascii_lowercase()
}

fn decode_rfc2047(raw: &str) -> String {
    let mut out = String::new();
    let mut rest = raw;
    while let Some(start) = rest.find("=?") {
        out.push_str(&rest[..start]);
        let after_start = &rest[start + 2..];
        let Some(end) = after_start.find("?=") else {
            out.push_str(&rest[start..]);
            return out;
        };
        let token = &after_start[..end];
        let mut parts = token.splitn(3, '?');
        if let (Some(charset), Some(enc), Some(payload)) =
            (parts.next(), parts.next(), parts.next())
            && charset.eq_ignore_ascii_case("utf-8")
        {
            if enc.eq_ignore_ascii_case("b")
                && let Ok(decoded) = B64.decode(payload.as_bytes())
                && let Ok(s) = String::from_utf8(decoded)
            {
                out.push_str(&s);
                rest = &after_start[end + 2..];
                continue;
            } else if enc.eq_ignore_ascii_case("q")
                && let Some(s) = decode_q_word(payload)
            {
                out.push_str(&s);
                rest = &after_start[end + 2..];
                continue;
            }
        }
        out.push_str(&rest[start..start + 2 + end + 2]);
        rest = &after_start[end + 2..];
    }
    out.push_str(rest);
    out
}

fn decode_q_word(payload: &str) -> Option<String> {
    let mut bytes = Vec::with_capacity(payload.len());
    let raw = payload.as_bytes();
    let mut i = 0usize;
    while i < raw.len() {
        match raw[i] {
            b'_' => {
                bytes.push(b' ');
                i += 1;
            }
            b'=' if i + 2 < raw.len() => {
                let hi = (raw[i + 1] as char).to_digit(16)? as u8;
                let lo = (raw[i + 2] as char).to_digit(16)? as u8;
                bytes.push((hi << 4) | lo);
                i += 3;
            }
            b => {
                bytes.push(b);
                i += 1;
            }
        }
    }
    String::from_utf8(bytes).ok()
}

fn format_iso_utc(ts: i64) -> String {
    OffsetDateTime::from_unix_timestamp(ts)
        .ok()
        .and_then(|dt| dt.format(&Rfc3339).ok())
        .unwrap_or_else(|| ts.to_string())
}

pub fn sha256_hex(bytes: &[u8]) -> String {
    let digest = Sha256::digest(bytes);
    hex_encode(&digest)
}

pub fn sha256_file(path: &Path) -> Result<String, String> {
    let mut f = File::open(path).map_err(|e| format!("open {}: {e}", path.display()))?;
    let mut hasher = Sha256::new();
    let mut buf = [0u8; 16 * 1024];
    loop {
        let n = f
            .read(&mut buf)
            .map_err(|e| format!("read {}: {e}", path.display()))?;
        if n == 0 {
            break;
        }
        hasher.update(&buf[..n]);
    }
    Ok(hex_encode(&hasher.finalize()))
}

pub fn hex_encode(bytes: &[u8]) -> String {
    use std::fmt::Write as _;
    let mut out = String::with_capacity(bytes.len() * 2);
    for b in bytes {
        let _ = write!(&mut out, "{b:02x}");
    }
    out
}

pub fn print_export_human(report: &ExportReport) {
    println!(
        "Exported {} message(s) ({}) to {} ({} bytes, sha256: {})",
        report.exported_count, report.format, report.output_path, report.total_bytes, report.sha256
    );
    if let Some(manifest) = &report.manifest_path {
        println!("Manifest: {manifest}");
    }
}

pub fn print_inspect_human(report: &ArchiveInspectionReport) {
    println!("Archive: {} ({})", report.path, report.kind);
    println!(
        "Messages: {} | Size: {} bytes | Valid: {}",
        report.message_count, report.total_bytes, report.valid
    );
    println!("SHA-256: {}", report.sha256);
    if let Some(range) = &report.date_range {
        println!("Date range: {} .. {}", range.earliest_iso, range.latest_iso);
    }
    println!("Unique senders: {}", report.unique_senders);
    if !report.top_senders.is_empty() {
        println!("Top senders:");
        for s in &report.top_senders {
            println!("  - {} ({})", s.address, s.count);
        }
    }
    if !report.warnings.is_empty() {
        println!("Warnings ({}):", report.warnings.len());
        for w in &report.warnings {
            println!("  ! {w}");
        }
    }
}
