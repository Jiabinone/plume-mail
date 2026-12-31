use super::{
    ExportManifest, ExportReport, ExportedMessageEntry, compute_manifest_entries_sha, hex_encode,
    sha256_hex,
};
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use plume_core::{EmailAddress, MessageDetail};
use sha2::{Digest, Sha256};
use std::collections::HashSet;
use std::io::Write;
use std::path::{Component, Path};
use time::OffsetDateTime;
use time::format_description::well_known::Rfc2822;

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
