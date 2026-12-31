#![forbid(unsafe_code)]

mod export;
mod inspect;
mod markdown;
mod markdown_html;
#[cfg(test)]
mod markdown_tests;

pub use export::{
    export_eml_dir, export_mbox_file, sanitize_filename_component, sanitize_header_value,
    synthesize_eml, write_mbox,
};
pub use inspect::inspect_archive;
pub use markdown::{
    MarkdownExportOptions, export_markdown_dir, export_markdown_file, render_message_markdown,
    render_thread_markdown,
};

use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::fs::File;
use std::io::Read;
use std::path::Path;
use time::OffsetDateTime;
use time::format_description::well_known::Rfc3339;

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

pub(super) fn compute_manifest_entries_sha(entries: &[ExportedMessageEntry]) -> String {
    let mut hasher = Sha256::new();
    for entry in entries {
        hasher.update(entry.filename.as_bytes());
        hasher.update(b":");
        hasher.update(entry.sha256.as_bytes());
        hasher.update(b"\n");
    }
    hex_encode(&hasher.finalize())
}

pub(super) fn format_iso_utc(ts: i64) -> String {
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
