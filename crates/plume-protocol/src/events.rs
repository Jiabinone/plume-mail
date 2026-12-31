use plume_core::{
    AccountId, AccountSyncState, AliasId, FolderPath, MessageId, MessageSummary,
    OfflineQueueSnapshot, OtpRecord, OutboxItem, SmartFolderCounts, TempMessage,
};
use serde::{Deserialize, Serialize};
use serde_json::Value;

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum DaemonEvent {
    AccountStateChanged {
        account_id: AccountId,
        state: AccountSyncState,
        error: Option<String>,
    },
    SyncProgress {
        account_id: AccountId,
        folder: FolderPath,
        synced: usize,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        folder_display_name: Option<String>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        completed_folders: Option<usize>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        total_folders: Option<usize>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        phase: Option<String>,
    },
    NewMessage {
        message: Box<MessageSummary>,
    },
    VerificationCodeDetected {
        record: OtpRecord,
    },
    MessageUpdated {
        message_id: MessageId,
        account_id: AccountId,
    },
    OutboxUpdated {
        item: OutboxItem,
    },
    OfflineQueueUpdated {
        snapshot: OfflineQueueSnapshot,
    },
    SnoozeExpired {
        message_id: MessageId,
        account_id: AccountId,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        subject: Option<String>,
    },
    FollowUpDue {
        message_id: MessageId,
        account_id: AccountId,
        subject: String,
    },
    TempMailReceived {
        alias_id: AliasId,
        message: TempMessage,
    },
    CountsUpdated {
        total_unread: u64,
        smart_counts: SmartFolderCounts,
    },
    AiStreamDelta {
        stream_id: String,
        message_id: MessageId,
        kind: String,
        delta: String,
    },
    AiStreamCompleted {
        stream_id: String,
        message_id: MessageId,
        kind: String,
        result: Value,
    },
    AiStreamError {
        stream_id: String,
        message_id: MessageId,
        kind: String,
        error: String,
        canceled: bool,
    },
    Heartbeat {
        ts: i64,
    },
}
