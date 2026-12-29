use plume_core::{
    AccountConfig, AccountId, AccountSyncState, AiConfig, AiModelInfo, AiSummaryResult, AliasId,
    AppSettings, FolderPath, MessageFlagsUpdate, MessageId, MessageSummary, MessageUid, OtpRecord,
    OutboxId, OutboxItem, SenderPreference, SmartFolder, SmartFolderCounts, TempMessage,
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
pub struct OAuthStartParams {
    pub provider: String,
    pub client_id: String,
    #[serde(default)]
    pub client_secret: Option<String>,
    pub account_id: AccountId,
    #[serde(default)]
    pub email: Option<String>,
    #[serde(default)]
    pub proxy: Option<String>,
    #[serde(default)]
    pub redirect_port: Option<u16>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OAuthStartResult {
    pub session_id: String,
    pub authorize_url: String,
    pub redirect_uri: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OAuthSessionParams {
    pub session_id: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OAuthSessionStatus {
    pub status: String,
    #[serde(default)]
    pub token_file: Option<String>,
    #[serde(default)]
    pub expires_at_ts: Option<i64>,
    #[serde(default)]
    pub error: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FoldersListParams {
    #[serde(default)]
    pub account_id: Option<AccountId>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FolderSyncParams {
    pub account_id: AccountId,
    pub folder: FolderPath,
    #[serde(default)]
    pub limit: Option<usize>,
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
pub struct SenderPrefAddrParams {
    pub sender_addr: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SenderPrefUpsertParams {
    pub preference: SenderPreference,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SenderPrefResult {
    pub preference: Option<SenderPreference>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiMessageParams {
    pub message_id: MessageId,
    #[serde(default)]
    pub target_language: Option<String>,
    #[serde(default)]
    pub output_language: Option<String>,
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
pub struct AiSummarizeStreamParams {
    pub message_id: MessageId,
    #[serde(default)]
    pub output_language: Option<String>,
    #[serde(default)]
    pub stream_id: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiSummarizeStreamResult {
    pub stream_id: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cached: Option<AiSummaryResult>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiDraftReplyStreamParams {
    pub message_id: MessageId,
    #[serde(default)]
    pub instruction: Option<String>,
    #[serde(default)]
    pub output_language: Option<String>,
    #[serde(default)]
    pub stream_id: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiDraftReplyStreamResult {
    pub stream_id: String,
    pub subject: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiCancelStreamParams {
    pub stream_id: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiCancelStreamResult {
    pub canceled: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiConfigDraftParams {
    pub config: AiConfig,
    #[serde(default)]
    pub api_key_plaintext: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiListModelsResult {
    pub models: Vec<AiModelInfo>,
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

    #[test]
    fn sync_progress_legacy_and_enriched_roundtrip() {
        let legacy_json = r#"{"type":"sync_progress","account_id":"acc-1","folder":"INBOX","synced":3}"#;
        let legacy: DaemonEvent = serde_json::from_str(legacy_json).unwrap();
        match legacy {
            DaemonEvent::SyncProgress {
                account_id,
                folder,
                synced,
                folder_display_name,
                completed_folders,
                total_folders,
                phase,
            } => {
                assert_eq!(account_id.0, "acc-1");
                assert_eq!(folder.0, "INBOX");
                assert_eq!(synced, 3);
                assert!(folder_display_name.is_none());
                assert!(completed_folders.is_none());
                assert!(total_folders.is_none());
                assert!(phase.is_none());
            }
            _ => panic!("wrong variant"),
        }

        let enriched = DaemonEvent::SyncProgress {
            account_id: AccountId::new("acc-1"),
            folder: FolderPath::new("INBOX"),
            synced: 5,
            folder_display_name: Some("Inbox".into()),
            completed_folders: Some(2),
            total_folders: Some(8),
            phase: Some("syncing_folder".into()),
        };
        let encoded = serde_json::to_string(&enriched).unwrap();
        assert!(encoded.contains(r#""completed_folders":2"#));
        assert!(encoded.contains(r#""total_folders":8"#));
        assert!(encoded.contains(r#""phase":"syncing_folder""#));
        let decoded: DaemonEvent = serde_json::from_str(&encoded).unwrap();
        match decoded {
            DaemonEvent::SyncProgress {
                completed_folders,
                total_folders,
                phase,
                folder_display_name,
                ..
            } => {
                assert_eq!(completed_folders, Some(2));
                assert_eq!(total_folders, Some(8));
                assert_eq!(phase.as_deref(), Some("syncing_folder"));
                assert_eq!(folder_display_name.as_deref(), Some("Inbox"));
            }
            _ => panic!("wrong variant"),
        }
    }

    #[test]
    fn ai_stream_events_roundtrip_with_snake_case_tags() {
        let delta = DaemonEvent::AiStreamDelta {
            stream_id: "stream-1".to_owned(),
            message_id: MessageId::new("acc:INBOX:1"),
            kind: "summarize".to_owned(),
            delta: "Hello ".to_owned(),
        };
        let delta_json = serde_json::to_string(&delta).unwrap();
        let delta_val: Value = serde_json::from_str(&delta_json).unwrap();
        assert_eq!(delta_val["type"], "ai_stream_delta");
        assert_eq!(delta_val["stream_id"], "stream-1");
        assert_eq!(delta_val["message_id"], "acc:INBOX:1");
        assert_eq!(delta_val["kind"], "summarize");
        assert_eq!(delta_val["delta"], "Hello ");
        match serde_json::from_str::<DaemonEvent>(&delta_json).unwrap() {
            DaemonEvent::AiStreamDelta {
                stream_id,
                message_id,
                kind,
                delta,
            } => {
                assert_eq!(stream_id, "stream-1");
                assert_eq!(message_id.0, "acc:INBOX:1");
                assert_eq!(kind, "summarize");
                assert_eq!(delta, "Hello ");
            }
            _ => panic!("expected AiStreamDelta"),
        }

        let completed = DaemonEvent::AiStreamCompleted {
            stream_id: "stream-1".to_owned(),
            message_id: MessageId::new("acc:INBOX:1"),
            kind: "summarize".to_owned(),
            result: serde_json::json!({
                "tldr": "Budget approved",
                "bullet_points": ["Hire 2 engineers"]
            }),
        };
        let completed_json = serde_json::to_string(&completed).unwrap();
        let completed_val: Value = serde_json::from_str(&completed_json).unwrap();
        assert_eq!(completed_val["type"], "ai_stream_completed");
        assert_eq!(completed_val["result"]["tldr"], "Budget approved");
        match serde_json::from_str::<DaemonEvent>(&completed_json).unwrap() {
            DaemonEvent::AiStreamCompleted {
                stream_id,
                message_id,
                kind,
                result,
            } => {
                assert_eq!(stream_id, "stream-1");
                assert_eq!(message_id.0, "acc:INBOX:1");
                assert_eq!(kind, "summarize");
                assert_eq!(result["tldr"], "Budget approved");
            }
            _ => panic!("expected AiStreamCompleted"),
        }

        let err = DaemonEvent::AiStreamError {
            stream_id: "stream-2".to_owned(),
            message_id: MessageId::new("acc:INBOX:2"),
            kind: "draft_reply".to_owned(),
            error: "Canceled".to_owned(),
            canceled: true,
        };
        let err_json = serde_json::to_string(&err).unwrap();
        let err_val: Value = serde_json::from_str(&err_json).unwrap();
        assert_eq!(err_val["type"], "ai_stream_error");
        assert_eq!(err_val["canceled"], true);
        match serde_json::from_str::<DaemonEvent>(&err_json).unwrap() {
            DaemonEvent::AiStreamError {
                stream_id,
                message_id,
                kind,
                error,
                canceled,
            } => {
                assert_eq!(stream_id, "stream-2");
                assert_eq!(message_id.0, "acc:INBOX:2");
                assert_eq!(kind, "draft_reply");
                assert_eq!(error, "Canceled");
                assert!(canceled);
            }
            _ => panic!("expected AiStreamError"),
        }
    }
}
