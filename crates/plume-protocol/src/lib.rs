use plume_core::{
    AccountConfig, AccountId, AccountSyncState, AliasId, AppSettings, FolderPath,
    MessageFlagsUpdate, MessageId, MessageSummary, MessageUid, OtpRecord, OutboxId, OutboxItem,
    SmartFolder, SmartFolderCounts, TempMessage,
};
use serde::{Deserialize, Serialize};
use serde_json::Value;

pub const ERR_INVALID_REQUEST: i32 = -32600;
pub const ERR_METHOD_NOT_FOUND: i32 = -32601;
pub const ERR_INVALID_PARAMS: i32 = -32602;
pub const ERR_INTERNAL: i32 = -32000;
pub const ERR_AUTH: i32 = -32001;
pub const ERR_NOT_FOUND: i32 = -32004;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RpcRequest {
    pub id: String,
    pub method: String,
    #[serde(default)]
    pub params: Value,
}

impl RpcRequest {
    pub fn new(method: impl Into<String>, params: Value) -> Self {
        Self {
            id: uuid::Uuid::new_v4().to_string(),
            method: method.into(),
            params,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RpcError {
    pub code: i32,
    pub message: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub data: Option<Value>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RpcResponse {
    pub id: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub result: Option<Value>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub error: Option<RpcError>,
}

impl RpcResponse {
    pub fn ok(id: impl Into<String>, result: Value) -> Self {
        Self {
            id: id.into(),
            result: Some(result),
            error: None,
        }
    }

    pub fn err(id: impl Into<String>, code: i32, message: impl Into<String>) -> Self {
        Self {
            id: id.into(),
            result: None,
            error: Some(RpcError {
                code,
                message: message.into(),
                data: None,
            }),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DaemonStatus {
    pub version: String,
    pub pid: u32,
    pub uptime_secs: u64,
    pub demo_mode: bool,
    pub socket_path: Option<String>,
    pub http_listen: Option<String>,
    pub account_count: usize,
    pub total_unread: u64,
    pub smart_counts: SmartFolderCounts,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AccountUpsertParams {
    pub config: AccountConfig,
    /// Optional plaintext password / app password to encrypt directly into the daemon vault.
    #[serde(default)]
    pub secret_plaintext: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AccountIdParams {
    pub account_id: AccountId,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AccountTestResult {
    pub ok: bool,
    pub message: String,
    pub folders_found: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FoldersListParams {
    #[serde(default)]
    pub account_id: Option<AccountId>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MessagesListParams {
    #[serde(default)]
    pub smart_folder: Option<SmartFolder>,
    #[serde(default)]
    pub account_id: Option<AccountId>,
    #[serde(default)]
    pub folder: Option<FolderPath>,
    #[serde(default)]
    pub unread_only: bool,
    #[serde(default)]
    pub sender: Option<String>,
    #[serde(default = "default_limit")]
    pub limit: usize,
    #[serde(default)]
    pub offset: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MessageReadParams {
    pub message_id: MessageId,
    #[serde(default)]
    pub allow_remote: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MessageSearchParams {
    pub query: String,
    #[serde(default)]
    pub account_id: Option<AccountId>,
    #[serde(default)]
    pub folder: Option<FolderPath>,
    #[serde(default)]
    pub remote: bool,
    #[serde(default = "default_limit")]
    pub limit: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MessageFlagsParams {
    pub message_id: MessageId,
    pub flags: MessageFlagsUpdate,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MessageMoveParams {
    pub message_id: MessageId,
    pub to_folder: FolderPath,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MessageIdParams {
    pub message_id: MessageId,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AttachmentDownloadParams {
    pub message_id: MessageId,
    pub part_id: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AttachmentDownloadResult {
    pub filename: String,
    pub content_type: String,
    pub size_bytes: u64,
    pub data_base64: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OutboxCancelParams {
    pub outbox_id: OutboxId,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OutboxListParams {
    #[serde(default)]
    pub pending_only: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SnoozeSetParams {
    pub message_id: MessageId,
    pub until_ts: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FollowUpSetParams {
    pub message_id: MessageId,
    pub remind_at_ts: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TrustSenderParams {
    pub sender_address: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiMessageParams {
    pub message_id: MessageId,
    #[serde(default)]
    pub target_language: Option<String>,
    #[serde(default)]
    pub instruction: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiTranslateResult {
    pub target_language: String,
    pub translated_subject: String,
    pub translated_body: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiDraftReplyResult {
    pub subject: String,
    pub body: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TempAliasCreateParams {
    #[serde(default)]
    pub domain: Option<String>,
    #[serde(default)]
    pub prefix: Option<String>,
    #[serde(default)]
    pub note: Option<String>,
    #[serde(default = "default_temp_ttl")]
    pub ttl_secs: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TempAliasIdParams {
    pub alias_id: AliasId,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct UpdateSettingsParams {
    pub settings: AppSettings,
    #[serde(default)]
    pub ai_api_key_plaintext: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DraftSavedResult {
    pub uid: MessageUid,
    pub message_id: MessageId,
}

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
    SnoozeExpired {
        message_id: MessageId,
        account_id: AccountId,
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
    Heartbeat {
        ts: i64,
    },
}

// Re-export key domain types for convenience.
pub use plume_core::{
    AccountColor as ProtoAccountColor, AccountConfig as ProtoAccountConfig,
    AccountInfo as ProtoAccountInfo, AiSummaryResult as ProtoAiSummaryResult,
    AiTodoItem as ProtoAiTodoItem, DraftRequest as ProtoDraftRequest,
    EmailAddress as ProtoEmailAddress, FolderInfo as ProtoFolderInfo,
    MessageDetail as ProtoMessageDetail, ProviderPreset as ProtoProviderPreset,
    SendRequest as ProtoSendRequest,
};

fn default_limit() -> usize {
    50
}

fn default_temp_ttl() -> u64 {
    3600
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn daemon_event_serializes_with_snake_case_type_tag() {
        let ev = DaemonEvent::Heartbeat { ts: 1735276800 };
        let json = serde_json::to_string(&ev).unwrap();
        assert_eq!(json, r#"{"type":"heartbeat","ts":1735276800}"#);
        let parsed: DaemonEvent = serde_json::from_str(&json).unwrap();
        match parsed {
            DaemonEvent::Heartbeat { ts } => assert_eq!(ts, 1735276800),
            _ => panic!("wrong variant"),
        }
    }

    #[test]
    fn rpc_request_roundtrip() {
        let req = RpcRequest::new("ping", serde_json::json!({}));
        let s = serde_json::to_string(&req).unwrap();
        let back: RpcRequest = serde_json::from_str(&s).unwrap();
        assert_eq!(back.method, "ping");
        assert_eq!(back.id, req.id);
    }
}
