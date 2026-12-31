use super::{
    ArchiveInspectionReport, DateRange, ExportManifest, SenderCount, compute_manifest_entries_sha,
    format_iso_utc, hex_encode, sha256_hex,
};
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, HashMap, HashSet};
use std::fs::File;
use std::io::{BufRead, BufReader};
use std::path::Path;
use time::OffsetDateTime;
use time::format_description::well_known::Rfc2822;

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
