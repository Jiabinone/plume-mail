#![forbid(unsafe_code)]

use crate::{AccountId, FolderPath, MessageId};
use serde::{Deserialize, Serialize};

/// Metadata for one message copy belonging to a duplicate group.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DuplicateCopyInfo {
    pub message_id: MessageId,
    pub account_id: AccountId,
    pub folder_path: FolderPath,
    pub subject: String,
    pub from_addr: String,
    pub date_ts: i64,
    pub raw_size: u64,
    pub is_starred: bool,
    pub is_read: bool,
    pub is_canonical_keep: bool,
}

/// A set of duplicate local message rows sharing the same canonical deduplication key.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DuplicateMessageGroup {
    pub dedup_key: String,
    pub subject: String,
    pub from_addr: String,
    pub date_ts: i64,
    pub keep_copy: DuplicateCopyInfo,
    pub redundant_copies: Vec<DuplicateCopyInfo>,
    pub reclaimable_bytes: u64,
}

/// Report returned by `storage.scan_duplicates`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct DuplicateScanReport {
    pub total_groups: usize,
    pub total_redundant_copies: usize,
    pub total_reclaimable_bytes: u64,
    pub groups: Vec<DuplicateMessageGroup>,
}

/// Result returned by `storage.cleanup_duplicates`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct DuplicateCleanupResult {
    pub removed_count: usize,
    pub skipped_last_copy_count: usize,
    pub reclaimed_bytes: u64,
}

/// Returns a deterministic folder priority rank where lower values are preferred
/// as the canonical copy to keep:
/// `INBOX` (0) > `Sent` (1) > `Archive` (2) > custom folders (3) > `Drafts` (4) > `Trash` (5).
pub fn folder_keep_priority(folder_path: &str) -> u8 {
    let trimmed = folder_path.trim();
    let lower = trimmed.to_ascii_lowercase();

    if lower == "inbox" || trimmed == "收件箱" {
        return 0;
    }
    if lower == "sent"
        || lower == "sent mail"
        || lower == "sent messages"
        || lower.ends_with("/sent")
        || lower.ends_with("/sent mail")
        || trimmed.contains("已发送")
    {
        return 1;
    }
    if lower == "archive"
        || lower == "all mail"
        || lower.ends_with("/archive")
        || lower.ends_with("/all mail")
        || trimmed.contains("归档")
        || trimmed.contains("所有邮件")
    {
        return 2;
    }
    if lower.contains("draft") || trimmed.contains("草稿") {
        return 4;
    }
    if lower.contains("trash")
        || lower.contains("deleted")
        || lower.contains("bin")
        || lower.contains("spam")
        || lower.contains("junk")
        || trimmed.contains("已删除")
        || trimmed.contains("废纸篓")
        || trimmed.contains("垃圾邮件")
    {
        return 5;
    }
    3
}

/// Computes the canonical deduplication key for a message row.
///
/// Uses normalized `LOWER(TRIM(message_id_header))` when non-empty, or falls back to
/// `account_id | LOWER(TRIM(subject)) | LOWER(TRIM(from_addr)) | date_ts`.
pub fn normalize_dedup_key(
    account_id: &str,
    message_id_header: Option<&str>,
    subject: &str,
    from_addr: &str,
    date_ts: i64,
) -> String {
    if let Some(mid) = message_id_header.map(str::trim).filter(|s| !s.is_empty()) {
        return format!("mid:{}", mid.to_lowercase());
    }
    format!(
        "fb:{}|{}|{}|{}",
        account_id.trim(),
        subject.trim().to_lowercase(),
        from_addr.trim().to_lowercase(),
        date_ts
    )
}
