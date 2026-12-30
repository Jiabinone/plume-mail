#![forbid(unsafe_code)]

use crate::archive::hex_encode;
use plume_core::{MailLabel, MailRule, ReplyTemplate, SavedSearch, SenderPreference};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

pub const BACKUP_SCHEMA_VERSION: u32 = 1;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BackupCategoryCounts {
    pub rules: usize,
    pub saved_searches: usize,
    pub labels: usize,
    pub templates: usize,
    pub sender_preferences: usize,
    pub trusted_senders: usize,
    pub total: usize,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
struct CanonicalBackupPayload<'a> {
    schema_version: u32,
    exported_at_ts: i64,
    rules: &'a [MailRule],
    saved_searches: &'a [SavedSearch],
    labels: &'a [MailLabel],
    templates: &'a [ReplyTemplate],
    sender_preferences: &'a [SenderPreference],
    trusted_senders: &'a [String],
}

/// Versioned, SHA-256-verified non-credential productivity configuration bundle.
/// Strictly excludes passwords, OAuth tokens, API keys, and vault material.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PlumeBackupBundle {
    pub schema_version: u32,
    pub exported_at_ts: i64,
    pub sha256: String,
    #[serde(default)]
    pub rules: Vec<MailRule>,
    #[serde(default)]
    pub saved_searches: Vec<SavedSearch>,
    #[serde(default)]
    pub labels: Vec<MailLabel>,
    #[serde(default)]
    pub templates: Vec<ReplyTemplate>,
    #[serde(default)]
    pub sender_preferences: Vec<SenderPreference>,
    #[serde(default)]
    pub trusted_senders: Vec<String>,
}

impl PlumeBackupBundle {
    pub fn new(
        exported_at_ts: i64,
        rules: Vec<MailRule>,
        saved_searches: Vec<SavedSearch>,
        labels: Vec<MailLabel>,
        templates: Vec<ReplyTemplate>,
        sender_preferences: Vec<SenderPreference>,
        trusted_senders: Vec<String>,
    ) -> Result<Self, String> {
        let mut bundle = Self {
            schema_version: BACKUP_SCHEMA_VERSION,
            exported_at_ts,
            sha256: String::new(),
            rules,
            saved_searches,
            labels,
            templates,
            sender_preferences,
            trusted_senders,
        };
        bundle.sha256 = bundle.compute_sha256()?;
        Ok(bundle)
    }

    pub fn compute_sha256(&self) -> Result<String, String> {
        let payload = CanonicalBackupPayload {
            schema_version: self.schema_version,
            exported_at_ts: self.exported_at_ts,
            rules: &self.rules,
            saved_searches: &self.saved_searches,
            labels: &self.labels,
            templates: &self.templates,
            sender_preferences: &self.sender_preferences,
            trusted_senders: &self.trusted_senders,
        };
        let bytes = serde_json::to_vec(&payload)
            .map_err(|e| format!("serialize canonical backup payload: {e}"))?;
        Ok(hex_encode(&Sha256::digest(&bytes)))
    }

    pub fn verify(&self) -> Result<(), String> {
        if self.schema_version != BACKUP_SCHEMA_VERSION {
            return Err(format!(
                "unsupported backup schema_version {} (expected {BACKUP_SCHEMA_VERSION})",
                self.schema_version
            ));
        }
        let expected = self.compute_sha256()?;
        if !self.sha256.trim().eq_ignore_ascii_case(&expected) {
            return Err(format!(
                "backup integrity check failed: sha256 mismatch (expected {expected}, got {})",
                self.sha256
            ));
        }
        Ok(())
    }

    pub fn counts(&self) -> BackupCategoryCounts {
        let rules = self.rules.len();
        let saved_searches = self.saved_searches.len();
        let labels = self.labels.len();
        let templates = self.templates.len();
        let sender_preferences = self.sender_preferences.len();
        let trusted_senders = self.trusted_senders.len();
        BackupCategoryCounts {
            rules,
            saved_searches,
            labels,
            templates,
            sender_preferences,
            trusted_senders,
            total: rules
                + saved_searches
                + labels
                + templates
                + sender_preferences
                + trusted_senders,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BackupReport {
    pub output_path: String,
    pub schema_version: u32,
    pub exported_at_ts: i64,
    pub sha256: String,
    pub total_bytes: u64,
    pub counts: BackupCategoryCounts,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RestoreReport {
    pub input_path: String,
    pub schema_version: u32,
    pub sha256: String,
    pub dry_run: bool,
    pub restored: BackupCategoryCounts,
}

pub fn print_backup_human(report: &BackupReport) {
    println!(
        "Backed up {} item(s) to {} ({} bytes, schema v{}, sha256: {})",
        report.counts.total,
        report.output_path,
        report.total_bytes,
        report.schema_version,
        report.sha256
    );
    println!(
        "  rules: {}, saved_searches: {}, labels: {}, templates: {}, sender_preferences: {}, trusted_senders: {}",
        report.counts.rules,
        report.counts.saved_searches,
        report.counts.labels,
        report.counts.templates,
        report.counts.sender_preferences,
        report.counts.trusted_senders
    );
}

pub fn print_restore_human(report: &RestoreReport) {
    let mode = if report.dry_run {
        "Dry-run preview"
    } else {
        "Restored"
    };
    println!(
        "{mode}: {} item(s) from {} (schema v{}, sha256: {})",
        report.restored.total, report.input_path, report.schema_version, report.sha256
    );
    println!(
        "  rules: {}, saved_searches: {}, labels: {}, templates: {}, sender_preferences: {}, trusted_senders: {}",
        report.restored.rules,
        report.restored.saved_searches,
        report.restored.labels,
        report.restored.templates,
        report.restored.sender_preferences,
        report.restored.trusted_senders
    );
}
