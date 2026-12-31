#![forbid(unsafe_code)]

use serde::{Deserialize, Serialize};

/// A single locally cached message ranked by local body + attachment footprint.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct StorageHeavyMessage {
    pub message_id: String,
    pub account_id: String,
    pub subject: String,
    pub from_address: String,
    #[serde(default)]
    pub from_name: Option<String>,
    pub date_ts: i64,
    pub body_bytes: u64,
    pub attachment_bytes: u64,
    pub attachment_count: u64,
    pub total_bytes: u64,
}

/// Aggregated local storage footprint for a single sender address.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct StorageHeavySender {
    pub sender_address: String,
    #[serde(default)]
    pub sender_name: Option<String>,
    pub message_count: u64,
    pub attachment_count: u64,
    pub total_bytes: u64,
}

/// Report returned by `storage.space_hogs` listing heaviest emails and senders.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct StorageSpaceHogsReport {
    #[serde(default)]
    pub top_messages: Vec<StorageHeavyMessage>,
    #[serde(default)]
    pub top_senders: Vec<StorageHeavySender>,
    #[serde(default)]
    pub total_reclaimable_bytes: u64,
}

/// Result returned by `storage.evict_message_cache`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct EvictMessageCacheResult {
    pub evicted_messages: u64,
    pub reclaimed_body_bytes: u64,
    pub reclaimed_attachment_bytes: u64,
}
