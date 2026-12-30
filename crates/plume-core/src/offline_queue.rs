#![forbid(unsafe_code)]

use crate::traits::MessageFlagsUpdate;
use crate::types::{AccountId, FolderPath, MessageId, MessageUid};
use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;

/// Default maximum retry attempts before a queued mutation transitions to `Failed`.
pub const OFFLINE_MUTATION_MAX_ATTEMPTS: u32 = 8;

/// Capped exponential-backoff schedule in seconds: 15s, 30s, 60s, 120s, 240s, 300s.
pub const OFFLINE_MUTATION_BACKOFF_SCHEDULE_SECS: [i64; 6] = [15, 30, 60, 120, 240, 300];

/// Returns the deterministic capped exponential backoff delay (in seconds) for a given
/// prior failure attempt count (`0` -> 15s, `1` -> 30s, ..., `>= 5` -> 300s).
pub fn next_retry_delay_secs(attempts: u32) -> i64 {
    let idx = usize::try_from(attempts)
        .unwrap_or(OFFLINE_MUTATION_BACKOFF_SCHEDULE_SECS.len() - 1)
        .min(OFFLINE_MUTATION_BACKOFF_SCHEDULE_SECS.len() - 1);
    OFFLINE_MUTATION_BACKOFF_SCHEDULE_SECS[idx]
}

/// Kind of remote message mutation queued for offline replay.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum OfflineMutationKind {
    SetFlags,
    MoveMessage,
    DeleteMessage,
    SetLabels,
}

impl OfflineMutationKind {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::SetFlags => "set_flags",
            Self::MoveMessage => "move_message",
            Self::DeleteMessage => "delete_message",
            Self::SetLabels => "set_labels",
        }
    }

    pub fn from_db_str(raw: &str) -> Option<Self> {
        match raw {
            "set_flags" => Some(Self::SetFlags),
            "move_message" => Some(Self::MoveMessage),
            "delete_message" => Some(Self::DeleteMessage),
            "set_labels" => Some(Self::SetLabels),
            _ => None,
        }
    }
}

/// Lifecycle state of an offline mutation row.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum OfflineMutationStatus {
    Pending,
    Retrying,
    Failed,
}

impl OfflineMutationStatus {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::Pending => "pending",
            Self::Retrying => "retrying",
            Self::Failed => "failed",
        }
    }

    pub fn from_db_str(raw: &str) -> Option<Self> {
        match raw {
            "pending" => Some(Self::Pending),
            "retrying" => Some(Self::Retrying),
            "failed" => Some(Self::Failed),
            _ => None,
        }
    }
}

/// Typed payload describing the remote mutation to execute on replay.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum OfflineMutationPayload {
    SetFlags {
        #[serde(default, skip_serializing_if = "Option::is_none")]
        read: Option<bool>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        starred: Option<bool>,
    },
    MoveMessage {
        to_folder: FolderPath,
    },
    DeleteMessage,
    SetLabels {
        #[serde(default, skip_serializing_if = "Option::is_none")]
        message_id_header: Option<String>,
        #[serde(default)]
        added: Vec<String>,
        #[serde(default)]
        removed: Vec<String>,
    },
}

impl OfflineMutationPayload {
    pub fn kind(&self) -> OfflineMutationKind {
        match self {
            Self::SetFlags { .. } => OfflineMutationKind::SetFlags,
            Self::MoveMessage { .. } => OfflineMutationKind::MoveMessage,
            Self::DeleteMessage => OfflineMutationKind::DeleteMessage,
            Self::SetLabels { .. } => OfflineMutationKind::SetLabels,
        }
    }

    pub fn to_flags_update(&self) -> Option<MessageFlagsUpdate> {
        match self {
            Self::SetFlags { read, starred } => Some(MessageFlagsUpdate {
                read: *read,
                starred: *starred,
                needs_reply: None,
                pinned: None,
            }),
            _ => None,
        }
    }
}

/// Coalesces an incoming flag mutation onto an existing pending flag mutation.
/// Incoming `Some(v)` overrides the previous value; `None` preserves the existing value.
pub fn coalesce_flag_values(
    existing_read: Option<bool>,
    existing_starred: Option<bool>,
    incoming_read: Option<bool>,
    incoming_starred: Option<bool>,
) -> (Option<bool>, Option<bool>) {
    (
        incoming_read.or(existing_read),
        incoming_starred.or(existing_starred),
    )
}

/// Coalesces an incoming label diff `(added, removed)` onto an existing pending label diff.
/// Opposite operations on the same label cancel cleanly; outputs are deduplicated and sorted.
pub fn coalesce_label_diff(
    existing_added: &[String],
    existing_removed: &[String],
    incoming_added: &[String],
    incoming_removed: &[String],
) -> (Vec<String>, Vec<String>) {
    let mut added: BTreeSet<String> = existing_added.iter().cloned().collect();
    let mut removed: BTreeSet<String> = existing_removed.iter().cloned().collect();

    for name in incoming_added {
        if !removed.remove(name) {
            added.insert(name.clone());
        }
    }
    for name in incoming_removed {
        if !added.remove(name) {
            removed.insert(name.clone());
        }
    }

    (added.into_iter().collect(), removed.into_iter().collect())
}

/// Single persisted offline mutation entry returned to RPC clients and UI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OfflineMutationItem {
    pub id: String,
    pub account_id: AccountId,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub account_display_name: Option<String>,
    pub message_id: MessageId,
    pub folder_path: FolderPath,
    pub uid: MessageUid,
    pub subject: String,
    pub kind: OfflineMutationKind,
    pub payload: OfflineMutationPayload,
    pub status: OfflineMutationStatus,
    pub attempts: u32,
    pub max_attempts: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub next_retry_ts: Option<i64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub last_error: Option<String>,
    pub created_at_ts: i64,
    pub updated_at_ts: i64,
}

/// Aggregated snapshot of the offline mutation queue.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct OfflineQueueSnapshot {
    pub items: Vec<OfflineMutationItem>,
    pub pending_count: usize,
    pub failed_count: usize,
    pub total_count: usize,
}

impl OfflineQueueSnapshot {
    pub fn from_items(items: Vec<OfflineMutationItem>) -> Self {
        let mut pending_count = 0usize;
        let mut failed_count = 0usize;
        for item in &items {
            match item.status {
                OfflineMutationStatus::Pending | OfflineMutationStatus::Retrying => {
                    pending_count += 1;
                }
                OfflineMutationStatus::Failed => {
                    failed_count += 1;
                }
            }
        }
        let total_count = items.len();
        Self {
            items,
            pending_count,
            failed_count,
            total_count,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn backoff_schedule_is_exponential_and_capped() {
        assert_eq!(next_retry_delay_secs(0), 15);
        assert_eq!(next_retry_delay_secs(1), 30);
        assert_eq!(next_retry_delay_secs(2), 60);
        assert_eq!(next_retry_delay_secs(3), 120);
        assert_eq!(next_retry_delay_secs(4), 240);
        assert_eq!(next_retry_delay_secs(5), 300);
        assert_eq!(next_retry_delay_secs(6), 300);
        assert_eq!(next_retry_delay_secs(100), 300);
        assert_eq!(next_retry_delay_secs(u32::MAX), 300);
    }

    #[test]
    fn coalesce_flags_preserves_unspecified_and_overrides_specified() {
        // Mark read, then star -> both preserved
        let (r, s) = coalesce_flag_values(Some(true), None, None, Some(true));
        assert_eq!((r, s), (Some(true), Some(true)));

        // Then mark unread -> read flips to false, starred stays true
        let (r2, s2) = coalesce_flag_values(r, s, Some(false), None);
        assert_eq!((r2, s2), (Some(false), Some(true)));
    }

    #[test]
    fn coalesce_label_diff_cancels_opposite_mutations() {
        let (added, removed) = coalesce_label_diff(
            &["Finance".to_owned(), "Q4".to_owned()],
            &["Old".to_owned()],
            &["Old".to_owned(), "Urgent".to_owned()],
            &["Q4".to_owned()],
        );
        assert_eq!(added, vec!["Finance".to_owned(), "Urgent".to_owned()]);
        assert!(removed.is_empty());
    }

    #[test]
    fn snapshot_counts_pending_retrying_and_failed() {
        let make = |id: &str, status: OfflineMutationStatus| OfflineMutationItem {
            id: id.to_owned(),
            account_id: AccountId::new("work"),
            account_display_name: Some("Work".to_owned()),
            message_id: MessageId::new("work:INBOX:1"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(1),
            subject: "Test".to_owned(),
            kind: OfflineMutationKind::DeleteMessage,
            payload: OfflineMutationPayload::DeleteMessage,
            status,
            attempts: 1,
            max_attempts: OFFLINE_MUTATION_MAX_ATTEMPTS,
            next_retry_ts: Some(1_767_000_030),
            last_error: None,
            created_at_ts: 1_767_000_000,
            updated_at_ts: 1_767_000_000,
        };

        let snap = OfflineQueueSnapshot::from_items(vec![
            make("m1", OfflineMutationStatus::Pending),
            make("m2", OfflineMutationStatus::Retrying),
            make("m3", OfflineMutationStatus::Failed),
        ]);
        assert_eq!(snap.pending_count, 2);
        assert_eq!(snap.failed_count, 1);
        assert_eq!(snap.total_count, 3);
    }

    #[test]
    fn offline_mutation_json_roundtrip_uses_snake_case() {
        let item = OfflineMutationItem {
            id: "mut-1".to_owned(),
            account_id: AccountId::new("icloud"),
            account_display_name: Some("iCloud".to_owned()),
            message_id: MessageId::new("icloud:INBOX:42"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(42),
            subject: "Flight confirmation".to_owned(),
            kind: OfflineMutationKind::MoveMessage,
            payload: OfflineMutationPayload::MoveMessage {
                to_folder: FolderPath::new("Archive"),
            },
            status: OfflineMutationStatus::Pending,
            attempts: 2,
            max_attempts: OFFLINE_MUTATION_MAX_ATTEMPTS,
            next_retry_ts: Some(1_767_000_060),
            last_error: Some("connection reset".to_owned()),
            created_at_ts: 1_767_000_000,
            updated_at_ts: 1_767_000_010,
        };
        let val = serde_json::to_value(&item).unwrap();
        assert_eq!(val["kind"], "move_message");
        assert_eq!(val["status"], "pending");
        assert_eq!(val["payload"]["type"], "move_message");
        assert_eq!(val["payload"]["to_folder"], "Archive");
        let back: OfflineMutationItem = serde_json::from_value(val).unwrap();
        assert_eq!(back, item);
    }
}
