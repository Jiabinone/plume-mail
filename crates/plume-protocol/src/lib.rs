use plume_core::{
    AccountConfig, AccountId, AccountSyncState, AiConfig, AiModelInfo, AiSummaryResult, AliasId,
    AppSettings, DomainTrustLevel, FolderPath, MailCategory, MailLabel, MailRule,
    MessageFlagsUpdate, MessageId, MessageSummary, MessageUid, OfflineQueueSnapshot, OtpRecord,
    OutboxId, OutboxItem, ReplyTemplate, RulePreviewResult, SavedSearch, SenderPreference,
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
    #[serde(default)]
    pub flow: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OAuthStartResult {
    pub session_id: String,
    pub authorize_url: String,
    pub redirect_uri: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub user_code: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub verification_uri: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub expires_in: Option<u64>,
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
    #[serde(default)]
    pub category_filter: Option<String>,
    #[serde(default)]
    pub label_id: Option<String>,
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
pub struct MessageSetCategoryParams {
    pub message_id: MessageId,
    pub category: MailCategory,
    #[serde(default)]
    pub apply_to_sender: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MessageIdParams {
    pub message_id: MessageId,
}

/// Parameters for the `attachments.list` RPC method.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct AttachmentsListParams {
    /// Optional category filter (`"all"`, `"pdf_invoice"`, `"images"`, `"documents"`, `"archives"`, `"other"`).
    #[serde(default)]
    pub category: Option<String>,
    /// Optional account scope filter.
    #[serde(default)]
    pub account_id: Option<AccountId>,
    /// Optional case-insensitive search query across filename, sender, and subject.
    #[serde(default)]
    pub query: Option<String>,
    /// Maximum number of attachments to return (defaults to 50, clamped to 1..=200 by the daemon).
    #[serde(default = "default_limit")]
    pub limit: usize,
    /// Number of attachments to skip for pagination.
    #[serde(default)]
    pub offset: usize,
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
pub struct AttachmentUploadParams {
    pub filename: String,
    #[serde(default)]
    pub content_type: Option<String>,
    pub data_base64: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AttachmentUploadResult {
    pub upload_id: String,
    pub filename: String,
    pub content_type: String,
    pub size_bytes: u64,
    pub path: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AttachmentDeleteParams {
    pub upload_id: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AttachmentDeleteResult {
    pub deleted: bool,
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
pub struct SenderVipSetParams {
    pub sender_addr: String,
    pub is_vip: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SenderProfileParams {
    pub sender_addr: String,
    #[serde(default)]
    pub recent_limit: Option<usize>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SavedSearchUpsertParams {
    pub saved_search: SavedSearch,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SavedSearchDeleteParams {
    pub id: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ReplyTemplateUpsertParams {
    pub template: ReplyTemplate,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ReplyTemplateDeleteParams {
    pub id: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LabelUpsertParams {
    pub label: MailLabel,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LabelDeleteParams {
    pub id: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MessageSetLabelsParams {
    pub message_id: MessageId,
    pub label_ids: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MessagesBatchSetLabelsParams {
    pub message_ids: Vec<MessageId>,
    #[serde(default)]
    pub add_label_ids: Vec<String>,
    #[serde(default)]
    pub remove_label_ids: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ThreadMuteParams {
    pub thread_id: String,
    pub muted: bool,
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
pub struct AiClassifyMessageParams {
    pub message_id: MessageId,
    #[serde(default)]
    pub output_language: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiClassifyMessageResult {
    pub message: MessageSummary,
    pub category: MailCategory,
    pub reason: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SubscriptionUnsubscribeParams {
    pub sender_addr: String,
    #[serde(default)]
    pub message_id: Option<MessageId>,
    #[serde(default)]
    pub archive_existing: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SubscriptionUnsubscribeResult {
    pub status: String,
    pub sender_addr: String,
    pub target_url: Option<String>,
    pub target_mailto: Option<String>,
    pub archived_count: u64,
    pub unsubscribed_at_ts: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SubscriptionArchiveSenderParams {
    pub sender_addr: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SubscriptionArchiveSenderResult {
    pub sender_addr: String,
    pub archived_count: u64,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct AiDigestSubscriptionsParams {
    #[serde(default)]
    pub output_language: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiSubscriptionDigestItem {
    pub message_id: MessageId,
    pub sender_name: String,
    pub subject: String,
    pub takeaway: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiDigestSubscriptionsResult {
    pub headline: String,
    pub items: Vec<AiSubscriptionDigestItem>,
    pub generated_at_ts: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RuleUpsertParams {
    pub rule: MailRule,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RuleDeleteParams {
    pub rule_id: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RulePreviewParams {
    pub rule: MailRule,
    #[serde(default)]
    pub limit: Option<usize>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RuleRunParams {
    pub rule_id: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiParseRuleParams {
    pub prompt: String,
    #[serde(default)]
    pub account_id: Option<AccountId>,
    #[serde(default)]
    pub target_language: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiParseRuleResult {
    pub rule: MailRule,
    pub explanation: String,
    pub preview: RulePreviewResult,
}

/// Parameters for the `ai.parse_search` RPC method.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiParseSearchParams {
    /// Natural-language search sentence in Chinese or English.
    pub query: String,
    /// Optional BCP-47 locale hint (e.g. `"zh-Hans"`, `"en"`) for the explanation text.
    #[serde(default)]
    pub locale: Option<String>,
    /// Optional reference UTC date (`YYYY-MM-DD`); defaults to current UTC date on the daemon.
    #[serde(default)]
    pub today_date: Option<String>,
}

/// Parameters for the `ai.daily_briefing` RPC method.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiDailyBriefingParams {
    /// Optional BCP-47 locale hint (e.g. `"zh-Hans"`, `"en"`) for briefing text.
    #[serde(default)]
    pub locale: Option<String>,
    /// Optional lookback window in hours (defaults to 48, clamped to `1..=720` by the daemon).
    #[serde(default)]
    pub window_hours: Option<u32>,
    /// When true, bypasses the cached briefing and regenerates from current local candidates.
    #[serde(default)]
    pub force_refresh: bool,
}

/// Parameters for the `ai.ask_inbox` RPC method.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAskInboxParams {
    /// Natural-language question in Chinese or English to answer from local mailbox context.
    pub question: String,
    /// Optional account scope filter restricting local FTS5 retrieval to a single account.
    #[serde(default)]
    pub account_id: Option<AccountId>,
    /// Optional BCP-47 locale hint (e.g. `"zh-Hans"`, `"en"`) for the synthesized answer.
    #[serde(default)]
    pub locale: Option<String>,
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

fn default_polish_style() -> String {
    "clarity".to_owned()
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiPolishTextStreamParams {
    #[serde(default)]
    pub subject: String,
    pub body: String,
    #[serde(default = "default_polish_style")]
    pub style: String,
    #[serde(default)]
    pub include_subject: bool,
    #[serde(default)]
    pub stream_id: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiPolishTextStreamResult {
    pub stream_id: String,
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

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct OfflineQueueRetryParams {
    #[serde(default)]
    pub mutation_id: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OfflineQueueDiscardParams {
    pub mutation_id: String,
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

// Re-export key domain types for convenience.
pub use plume_core::{
    AccountColor as ProtoAccountColor, AccountConfig as ProtoAccountConfig,
    AccountInfo as ProtoAccountInfo, AiAskInboxResult, AiAskInboxResult as ProtoAiAskInboxResult,
    AiDailyBriefingResult, AiDailyBriefingResult as ProtoAiDailyBriefingResult,
    AiParseSearchResult, AiParseSearchResult as ProtoAiParseSearchResult,
    AiSummaryResult as ProtoAiSummaryResult, AiTodoItem as ProtoAiTodoItem, AttachmentCategory,
    AttachmentCategory as ProtoAttachmentCategory, BriefingItem, BriefingItem as ProtoBriefingItem,
    BriefingSection, BriefingSection as ProtoBriefingSection, BriefingSectionKind,
    BriefingSectionKind as ProtoBriefingSectionKind, BriefingUrgency,
    BriefingUrgency as ProtoBriefingUrgency, DraftRequest as ProtoDraftRequest,
    EmailAddress as ProtoEmailAddress, FolderInfo as ProtoFolderInfo, InboxCitation,
    InboxCitation as ProtoInboxCitation, IndexedAttachmentItem,
    IndexedAttachmentItem as ProtoIndexedAttachmentItem, MailCategory as ProtoMailCategory,
    MailLabel as ProtoMailLabel, MailRule as ProtoMailRule, MessageDetail as ProtoMessageDetail,
    OfflineMutationItem, OfflineMutationKind, OfflineMutationPayload, OfflineMutationStatus,
    OfflineQueueSnapshot as ProtoOfflineQueueSnapshot, ProviderPreset as ProtoProviderPreset,
    RagEmailCandidate, RagEmailCandidate as ProtoRagEmailCandidate,
    ReplyTemplate as ProtoReplyTemplate, RulePreviewResult as ProtoRulePreviewResult,
    RuleRunResult as ProtoRuleRunResult, SavedSearch as ProtoSavedSearch,
    SendRequest as ProtoSendRequest, SenderProfile, SenderProfile as ProtoSenderProfile,
    StructuredSearchQuery, StructuredSearchQuery as ProtoStructuredSearchQuery,
    SubscriptionSenderSummary as ProtoSubscriptionSenderSummary,
};

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct SecurityListPoliciesParams {
    #[serde(default)]
    pub level: Option<DomainTrustLevel>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SecurityUpsertPolicyParams {
    pub domain: String,
    pub level: DomainTrustLevel,
    #[serde(default)]
    pub note: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SecurityDeletePolicyParams {
    pub domain: String,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct SecurityPrivacyStatsParams {
    #[serde(default)]
    pub top_limit: Option<usize>,
}

pub use plume_core::{
    DomainTrustLevel as ProtoDomainTrustLevel, DomainTrustPolicy as ProtoDomainTrustPolicy,
    PrivacyShieldStats as ProtoPrivacyShieldStats, TrackerHostStat as ProtoTrackerHostStat,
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
        let legacy_json =
            r#"{"type":"sync_progress","account_id":"acc-1","folder":"INBOX","synced":3}"#;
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

    #[test]
    fn triage_and_ai_classify_params_and_result_roundtrip() {
        // MessageSetCategoryParams defaults apply_to_sender to false
        let minimal: MessageSetCategoryParams = serde_json::from_value(serde_json::json!({
            "message_id": "acc:INBOX:1",
            "category": "promotions"
        }))
        .unwrap();
        assert_eq!(minimal.message_id.0, "acc:INBOX:1");
        assert_eq!(minimal.category, MailCategory::Promotions);
        assert!(!minimal.apply_to_sender);

        let full: MessageSetCategoryParams = serde_json::from_value(serde_json::json!({
            "message_id": "acc:INBOX:2",
            "category": "primary",
            "apply_to_sender": true
        }))
        .unwrap();
        assert_eq!(full.category, MailCategory::Primary);
        assert!(full.apply_to_sender);

        // AiClassifyMessageParams defaults output_language to None
        let classify_min: AiClassifyMessageParams = serde_json::from_value(serde_json::json!({
            "message_id": "acc:INBOX:3"
        }))
        .unwrap();
        assert_eq!(classify_min.message_id.0, "acc:INBOX:3");
        assert!(classify_min.output_language.is_none());

        let classify_lang: AiClassifyMessageParams = serde_json::from_value(serde_json::json!({
            "message_id": "acc:INBOX:3",
            "output_language": "zh-CN"
        }))
        .unwrap();
        assert_eq!(classify_lang.output_language.as_deref(), Some("zh-CN"));

        // AiClassifyMessageResult round-trips message, category, and reason
        let summary = MessageSummary {
            id: MessageId::new("acc:INBOX:3"),
            account_id: AccountId::new("acc"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(3),
            message_id_header: None,
            thread_id: "t-3".to_owned(),
            subject: "Flash Sale".to_owned(),
            from: ProtoEmailAddress::new(Some("Shop".to_owned()), "deals@shop.example"),
            to: vec![],
            date_ts: 1_735_276_800,
            snippet: "50% off today".to_owned(),
            is_read: false,
            is_starred: false,
            is_draft: false,
            has_attachments: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            category: MailCategory::Promotions,
            category_source: "ai".to_owned(),
            unsubscribe_url: None,
            unsubscribe_mailto: None,
            unsubscribe_one_click: false,
            is_vip: false,
            is_pinned: false,
            is_muted: false,
            labels: Vec::new(),
        };
        let res = AiClassifyMessageResult {
            message: summary,
            category: MailCategory::Promotions,
            reason: "Promotional discount campaign".to_owned(),
        };
        let val = serde_json::to_value(&res).unwrap();
        assert_eq!(val["category"], "promotions");
        assert_eq!(val["reason"], "Promotional discount campaign");
        assert_eq!(val["message"]["category"], "promotions");
        assert_eq!(val["message"]["category_source"], "ai");
        let back: AiClassifyMessageResult = serde_json::from_value(val).unwrap();
        assert_eq!(back.category, MailCategory::Promotions);
        assert_eq!(back.reason, "Promotional discount campaign");
        assert_eq!(back.message.id.0, "acc:INBOX:3");
    }

    #[test]
    fn subscription_and_ai_digest_params_and_results_roundtrip() {
        // SubscriptionUnsubscribeParams defaults message_id to None and archive_existing to false
        let unsub_min: SubscriptionUnsubscribeParams = serde_json::from_value(serde_json::json!({
            "sender_addr": "digest@example.com"
        }))
        .unwrap();
        assert_eq!(unsub_min.sender_addr, "digest@example.com");
        assert!(unsub_min.message_id.is_none());
        assert!(!unsub_min.archive_existing);

        let unsub_full: SubscriptionUnsubscribeParams = serde_json::from_value(serde_json::json!({
            "sender_addr": "digest@example.com",
            "message_id": "acc:INBOX:9",
            "archive_existing": true
        }))
        .unwrap();
        assert_eq!(
            unsub_full.message_id.as_ref().map(|m| m.0.as_str()),
            Some("acc:INBOX:9")
        );
        assert!(unsub_full.archive_existing);

        // SubscriptionUnsubscribeResult roundtrip
        let unsub_res = SubscriptionUnsubscribeResult {
            status: "unsubscribed_one_click".to_owned(),
            sender_addr: "digest@example.com".to_owned(),
            target_url: Some("https://digest.example.com/unsub".to_owned()),
            target_mailto: None,
            archived_count: 4,
            unsubscribed_at_ts: 1_735_300_000,
        };
        let unsub_val = serde_json::to_value(&unsub_res).unwrap();
        assert_eq!(unsub_val["status"], "unsubscribed_one_click");
        assert_eq!(unsub_val["archived_count"], 4);
        let unsub_back: SubscriptionUnsubscribeResult = serde_json::from_value(unsub_val).unwrap();
        assert_eq!(unsub_back.sender_addr, "digest@example.com");
        assert_eq!(
            unsub_back.target_url.as_deref(),
            Some("https://digest.example.com/unsub")
        );
        assert!(unsub_back.target_mailto.is_none());
        assert_eq!(unsub_back.unsubscribed_at_ts, 1_735_300_000);

        // SubscriptionArchiveSenderParams / Result
        let arch_p: SubscriptionArchiveSenderParams = serde_json::from_value(serde_json::json!({
            "sender_addr": "promo@shop.example"
        }))
        .unwrap();
        assert_eq!(arch_p.sender_addr, "promo@shop.example");
        let arch_res = SubscriptionArchiveSenderResult {
            sender_addr: "promo@shop.example".to_owned(),
            archived_count: 7,
        };
        let arch_back: SubscriptionArchiveSenderResult =
            serde_json::from_value(serde_json::to_value(&arch_res).unwrap()).unwrap();
        assert_eq!(arch_back.sender_addr, "promo@shop.example");
        assert_eq!(arch_back.archived_count, 7);

        // AiDigestSubscriptionsParams defaults output_language to None
        let dig_min: AiDigestSubscriptionsParams =
            serde_json::from_value(serde_json::json!({})).unwrap();
        assert!(dig_min.output_language.is_none());

        let dig_lang: AiDigestSubscriptionsParams = serde_json::from_value(serde_json::json!({
            "output_language": "zh-CN"
        }))
        .unwrap();
        assert_eq!(dig_lang.output_language.as_deref(), Some("zh-CN"));

        // AiDigestSubscriptionsResult roundtrip
        let dig_res = AiDigestSubscriptionsResult {
            headline: "本周订阅精选".to_owned(),
            items: vec![AiSubscriptionDigestItem {
                message_id: MessageId::new("acc:INBOX:10"),
                sender_name: "TLDR Tech".to_owned(),
                subject: "Rust 1.90 Released".to_owned(),
                takeaway: "Faster incremental builds and async improvements.".to_owned(),
            }],
            generated_at_ts: 1_735_300_123,
        };
        let dig_val = serde_json::to_value(&dig_res).unwrap();
        assert_eq!(dig_val["headline"], "本周订阅精选");
        assert_eq!(dig_val["items"][0]["message_id"], "acc:INBOX:10");
        let dig_back: AiDigestSubscriptionsResult = serde_json::from_value(dig_val).unwrap();
        assert_eq!(dig_back.items.len(), 1);
        assert_eq!(dig_back.items[0].sender_name, "TLDR Tech");
        assert_eq!(dig_back.generated_at_ts, 1_735_300_123);
    }

    #[test]
    fn mail_rule_rpc_params_and_results_roundtrip() {
        let rule = MailRule {
            id: "rule-stripe".to_owned(),
            name: "Star Stripe invoices".to_owned(),
            enabled: true,
            account_id: Some(AccountId::new("work")),
            match_mode: plume_core::RuleMatchMode::All,
            conditions: vec![plume_core::RuleCondition {
                field: plume_core::RuleConditionField::FromDomain,
                op: plume_core::RuleConditionOp::Equals,
                value: "stripe.com".to_owned(),
            }],
            actions: vec![plume_core::RuleAction {
                kind: plume_core::RuleActionKind::Star,
                value: None,
            }],
            stop_processing: true,
            priority: 0,
            hit_count: 3,
            last_hit_ts: Some(1_735_300_000),
            created_at_ts: 1_735_200_000,
            updated_at_ts: 1_735_300_000,
        };

        let upsert = RuleUpsertParams { rule: rule.clone() };
        let upsert_back: RuleUpsertParams =
            serde_json::from_value(serde_json::to_value(&upsert).unwrap()).unwrap();
        assert_eq!(upsert_back.rule, rule);

        let del: RuleDeleteParams =
            serde_json::from_value(serde_json::json!({ "rule_id": "rule-stripe" })).unwrap();
        assert_eq!(del.rule_id, "rule-stripe");

        let prev_min: RulePreviewParams = serde_json::from_value(serde_json::json!({
            "rule": rule
        }))
        .unwrap();
        assert!(prev_min.limit.is_none());

        let prev_lim: RulePreviewParams = serde_json::from_value(serde_json::json!({
            "rule": rule,
            "limit": 12
        }))
        .unwrap();
        assert_eq!(prev_lim.limit, Some(12));

        let run_p: RuleRunParams =
            serde_json::from_value(serde_json::json!({ "rule_id": "rule-stripe" })).unwrap();
        assert_eq!(run_p.rule_id, "rule-stripe");

        let ai_min: AiParseRuleParams = serde_json::from_value(serde_json::json!({
            "prompt": "把来自 Stripe 的发票邮件标星"
        }))
        .unwrap();
        assert_eq!(ai_min.prompt, "把来自 Stripe 的发票邮件标星");
        assert!(ai_min.account_id.is_none());
        assert!(ai_min.target_language.is_none());

        let ai_full: AiParseRuleParams = serde_json::from_value(serde_json::json!({
            "prompt": "Star Stripe invoices",
            "account_id": "work",
            "target_language": "en"
        }))
        .unwrap();
        assert_eq!(
            ai_full.account_id.as_ref().map(AccountId::as_str),
            Some("work")
        );
        assert_eq!(ai_full.target_language.as_deref(), Some("en"));

        let parse_res = AiParseRuleResult {
            rule: rule.clone(),
            explanation: "Matches Stripe invoices and stars them.".to_owned(),
            preview: RulePreviewResult {
                matched_count: 2,
                samples: vec![],
            },
        };
        let parse_val = serde_json::to_value(&parse_res).unwrap();
        assert_eq!(parse_val["rule"]["id"], "rule-stripe");
        assert_eq!(parse_val["preview"]["matched_count"], 2);
        let parse_back: AiParseRuleResult = serde_json::from_value(parse_val).unwrap();
        assert_eq!(parse_back.rule, rule);
        assert_eq!(
            parse_back.explanation,
            "Matches Stripe invoices and stars them."
        );
        assert_eq!(parse_back.preview.matched_count, 2);
    }

    #[test]
    fn ai_parse_search_params_and_result_roundtrip() {
        let min: AiParseSearchParams = serde_json::from_value(serde_json::json!({
            "query": "上周 GitHub 发来的带附件未读邮件"
        }))
        .unwrap();
        assert_eq!(min.query, "上周 GitHub 发来的带附件未读邮件");
        assert!(min.locale.is_none());
        assert!(min.today_date.is_none());

        let full: AiParseSearchParams = serde_json::from_value(serde_json::json!({
            "query": "unread emails from github last week",
            "locale": "en",
            "today_date": "2026-03-15"
        }))
        .unwrap();
        assert_eq!(full.query, "unread emails from github last week");
        assert_eq!(full.locale.as_deref(), Some("en"));
        assert_eq!(full.today_date.as_deref(), Some("2026-03-15"));

        let mut parsed = StructuredSearchQuery {
            from: vec!["github".to_owned()],
            has_attachment: Some(true),
            is_read: Some(false),
            after_date: Some("2026-03-08".to_owned()),
            ..Default::default()
        };
        parsed.normalize();

        let res = AiParseSearchResult {
            structured_query: parsed.to_query_string(),
            parsed: parsed.clone(),
            explanation: "已转换为 GitHub、带附件、未读、最近 7 天筛选条件。".to_owned(),
        };
        let val = serde_json::to_value(&res).unwrap();
        assert_eq!(
            val["structured_query"],
            "from:github has:attachment is:unread after:2026-03-08"
        );
        assert_eq!(val["parsed"]["from"][0], "github");
        assert_eq!(val["parsed"]["has_attachment"], true);
        assert_eq!(val["parsed"]["is_read"], false);
        let back: AiParseSearchResult = serde_json::from_value(val).unwrap();
        assert_eq!(back, res);
    }

    #[test]
    fn attachments_list_params_and_indexed_item_roundtrip() {
        let min: AttachmentsListParams = serde_json::from_value(serde_json::json!({})).unwrap();
        assert!(min.category.is_none());
        assert!(min.account_id.is_none());
        assert!(min.query.is_none());
        assert_eq!(min.limit, 50);
        assert_eq!(min.offset, 0);

        let full: AttachmentsListParams = serde_json::from_value(serde_json::json!({
            "category": "pdf_invoice",
            "account_id": "gmail",
            "query": "Stripe",
            "limit": 25,
            "offset": 10
        }))
        .unwrap();
        assert_eq!(full.category.as_deref(), Some("pdf_invoice"));
        assert_eq!(
            full.account_id.as_ref().map(AccountId::as_str),
            Some("gmail")
        );
        assert_eq!(full.query.as_deref(), Some("Stripe"));
        assert_eq!(full.limit, 25);
        assert_eq!(full.offset, 10);

        let item = IndexedAttachmentItem {
            message_id: MessageId::new("gmail:INBOX:110"),
            account_id: AccountId::new("gmail"),
            part_id: "stripe-receipt-pdf".to_owned(),
            filename: "Stripe-Receipt-2026-12.pdf".to_owned(),
            content_type: "application/pdf".to_owned(),
            size_bytes: 1024,
            category: AttachmentCategory::PdfInvoice,
            is_inline: false,
            sender_name: Some("Stripe Billing".to_owned()),
            sender_addr: "billing@stripe.com".to_owned(),
            subject: "Your Stripe receipt for December 2026".to_owned(),
            message_date_ts: 1_767_000_000,
        };
        let val = serde_json::to_value(&item).unwrap();
        assert_eq!(val["category"], "pdf_invoice");
        assert_eq!(val["part_id"], "stripe-receipt-pdf");
        let back: IndexedAttachmentItem = serde_json::from_value(val).unwrap();
        assert_eq!(back, item);
    }

    #[test]
    fn ai_briefing_and_ask_inbox_params_and_results_roundtrip() {
        // AiDailyBriefingParams defaults
        let brief_min: AiDailyBriefingParams =
            serde_json::from_value(serde_json::json!({})).unwrap();
        assert!(brief_min.locale.is_none());
        assert!(brief_min.window_hours.is_none());
        assert!(!brief_min.force_refresh);

        let brief_full: AiDailyBriefingParams = serde_json::from_value(serde_json::json!({
            "locale": "zh-Hans",
            "window_hours": 72,
            "force_refresh": true
        }))
        .unwrap();
        assert_eq!(brief_full.locale.as_deref(), Some("zh-Hans"));
        assert_eq!(brief_full.window_hours, Some(72));
        assert!(brief_full.force_refresh);

        // AiDailyBriefingResult roundtrip via re-exported types
        let briefing = AiDailyBriefingResult {
            headline: "2 urgent replies and 1 receipt waiting".to_owned(),
            generated_at_ts: 1_767_000_000,
            window_hours: 48,
            analyzed_count: 12,
            sections: vec![BriefingSection {
                kind: BriefingSectionKind::UrgentReplies,
                title: "Urgent Replies".to_owned(),
                items: vec![BriefingItem {
                    message_id: MessageId::new("work:INBOX:201"),
                    sender_name: "林知遥".to_owned(),
                    subject: "Re: Plume macOS 原生客户端视觉与交互定稿评审".to_owned(),
                    summary: "Needs confirmation on undo send and remote tracking pixel toggle."
                        .to_owned(),
                    urgency: BriefingUrgency::High,
                    date_ts: 1_766_999_100,
                }],
            }],
        };
        let brief_val = serde_json::to_value(&briefing).unwrap();
        assert_eq!(brief_val["sections"][0]["kind"], "urgent_replies");
        assert_eq!(brief_val["sections"][0]["items"][0]["urgency"], "high");
        let brief_back: AiDailyBriefingResult = serde_json::from_value(brief_val).unwrap();
        assert_eq!(brief_back, briefing);

        // AiAskInboxParams defaults & full
        let ask_min: AiAskInboxParams = serde_json::from_value(serde_json::json!({
            "question": "林知遥发了什么附件？"
        }))
        .unwrap();
        assert_eq!(ask_min.question, "林知遥发了什么附件？");
        assert!(ask_min.account_id.is_none());
        assert!(ask_min.locale.is_none());

        let ask_full: AiAskInboxParams = serde_json::from_value(serde_json::json!({
            "question": "What bills arrived?",
            "account_id": "gmail",
            "locale": "en"
        }))
        .unwrap();
        assert_eq!(ask_full.question, "What bills arrived?");
        assert_eq!(
            ask_full.account_id.as_ref().map(AccountId::as_str),
            Some("gmail")
        );
        assert_eq!(ask_full.locale.as_deref(), Some("en"));

        // AiAskInboxResult & InboxCitation roundtrip
        let ask_res = AiAskInboxResult {
            answer: "Stripe sent a receipt for $49.00.".to_owned(),
            citations: vec![InboxCitation {
                message_id: MessageId::new("gmail:INBOX:110"),
                sender_name: "Stripe Billing".to_owned(),
                subject: "Your Stripe receipt for December 2026".to_owned(),
                snippet: "Thank you for your payment of $49.00.".to_owned(),
                date_ts: 1_766_996_100,
            }],
            retrieved_count: 1,
        };
        let ask_val = serde_json::to_value(&ask_res).unwrap();
        assert_eq!(ask_val["citations"][0]["message_id"], "gmail:INBOX:110");
        assert_eq!(ask_val["retrieved_count"], 1);
        let ask_back: AiAskInboxResult = serde_json::from_value(ask_val).unwrap();
        assert_eq!(ask_back, ask_res);
    }

    #[test]
    fn custom_labels_rpc_params_roundtrip() {
        let label = MailLabel {
            id: "lbl-finance".to_owned(),
            name: "Finance".to_owned(),
            color: "teal".to_owned(),
            position: 1,
            message_count: 4,
            created_at_ts: 1_767_000_000,
            updated_at_ts: 1_767_000_100,
        };
        let upsert = LabelUpsertParams {
            label: label.clone(),
        };
        let upsert_back: LabelUpsertParams =
            serde_json::from_value(serde_json::to_value(&upsert).unwrap()).unwrap();
        assert_eq!(upsert_back.label, label);

        let del: LabelDeleteParams =
            serde_json::from_value(serde_json::json!({ "id": "lbl-finance" })).unwrap();
        assert_eq!(del.id, "lbl-finance");

        let set_p: MessageSetLabelsParams = serde_json::from_value(serde_json::json!({
            "message_id": "acc:INBOX:1",
            "label_ids": ["lbl-finance", "lbl-q4"]
        }))
        .unwrap();
        assert_eq!(set_p.message_id.0, "acc:INBOX:1");
        assert_eq!(set_p.label_ids, vec!["lbl-finance", "lbl-q4"]);

        let batch_min: MessagesBatchSetLabelsParams = serde_json::from_value(serde_json::json!({
            "message_ids": ["acc:INBOX:1", "acc:INBOX:2"]
        }))
        .unwrap();
        assert_eq!(batch_min.message_ids.len(), 2);
        assert!(batch_min.add_label_ids.is_empty());
        assert!(batch_min.remove_label_ids.is_empty());

        let batch_full: MessagesBatchSetLabelsParams = serde_json::from_value(serde_json::json!({
            "message_ids": ["acc:INBOX:1"],
            "add_label_ids": ["lbl-finance"],
            "remove_label_ids": ["lbl-old"]
        }))
        .unwrap();
        assert_eq!(batch_full.add_label_ids, vec!["lbl-finance"]);
        assert_eq!(batch_full.remove_label_ids, vec!["lbl-old"]);

        let list_min: MessagesListParams = serde_json::from_value(serde_json::json!({})).unwrap();
        assert!(list_min.label_id.is_none());

        let list_lbl: MessagesListParams = serde_json::from_value(serde_json::json!({
            "label_id": "lbl-finance"
        }))
        .unwrap();
        assert_eq!(list_lbl.label_id.as_deref(), Some("lbl-finance"));
    }

    #[test]
    fn thread_mute_params_roundtrip() {
        let p = ThreadMuteParams {
            thread_id: "thread-42".to_owned(),
            muted: true,
        };
        let val = serde_json::to_value(&p).unwrap();
        assert_eq!(val["thread_id"], "thread-42");
        assert_eq!(val["muted"], true);
        let back: ThreadMuteParams = serde_json::from_value(val).unwrap();
        assert_eq!(back, p);

        let unmute: ThreadMuteParams = serde_json::from_value(serde_json::json!({
            "thread_id": "thread-42",
            "muted": false
        }))
        .unwrap();
        assert!(!unmute.muted);
    }

    #[test]
    fn offline_queue_rpc_params_and_event_roundtrip() {
        let retry_all: OfflineQueueRetryParams =
            serde_json::from_value(serde_json::json!({})).unwrap();
        assert!(retry_all.mutation_id.is_none());

        let retry_one: OfflineQueueRetryParams = serde_json::from_value(serde_json::json!({
            "mutation_id": "mut-1"
        }))
        .unwrap();
        assert_eq!(retry_one.mutation_id.as_deref(), Some("mut-1"));

        let discard: OfflineQueueDiscardParams = serde_json::from_value(serde_json::json!({
            "mutation_id": "mut-2"
        }))
        .unwrap();
        assert_eq!(discard.mutation_id, "mut-2");

        let ev = DaemonEvent::OfflineQueueUpdated {
            snapshot: OfflineQueueSnapshot::default(),
        };
        let val = serde_json::to_value(&ev).unwrap();
        assert_eq!(val["type"], "offline_queue_updated");
        assert_eq!(val["snapshot"]["total_count"], 0);
        let back: DaemonEvent = serde_json::from_value(val).unwrap();
        match back {
            DaemonEvent::OfflineQueueUpdated { snapshot } => assert_eq!(snapshot.total_count, 0),
            other => panic!("unexpected event variant: {other:?}"),
        }
    }

    #[test]
    fn security_policy_rpc_params_roundtrip() {
        let list_all: SecurityListPoliciesParams =
            serde_json::from_value(serde_json::json!({})).unwrap();
        assert!(list_all.level.is_none());

        let list_blocked: SecurityListPoliciesParams =
            serde_json::from_value(serde_json::json!({ "level": "blocked" })).unwrap();
        assert_eq!(list_blocked.level, Some(DomainTrustLevel::Blocked));

        let upsert: SecurityUpsertPolicyParams = serde_json::from_value(serde_json::json!({
            "domain": "stripe.com",
            "level": "trusted",
            "note": "Billing partner"
        }))
        .unwrap();
        assert_eq!(upsert.domain, "stripe.com");
        assert_eq!(upsert.level, DomainTrustLevel::Trusted);
        assert_eq!(upsert.note.as_deref(), Some("Billing partner"));

        let upsert_preserve_note: SecurityUpsertPolicyParams =
            serde_json::from_value(serde_json::json!({
                "domain": "stripe.com",
                "level": "suspicious"
            }))
            .unwrap();
        assert_eq!(upsert_preserve_note.domain, "stripe.com");
        assert_eq!(upsert_preserve_note.level, DomainTrustLevel::Suspicious);
        assert!(upsert_preserve_note.note.is_none());

        let del: SecurityDeletePolicyParams =
            serde_json::from_value(serde_json::json!({ "domain": "stripe.com" })).unwrap();
        assert_eq!(del.domain, "stripe.com");

        let stats: SecurityPrivacyStatsParams =
            serde_json::from_value(serde_json::json!({ "top_limit": 5 })).unwrap();
        assert_eq!(stats.top_limit, Some(5));

        let sample_stats = plume_core::PrivacyShieldStats {
            total_trackers_blocked: 12,
            messages_scanned: 8,
            messages_with_trackers: 5,
            top_tracker_hosts: vec![plume_core::TrackerHostStat {
                host: "pixel.mailtrack.io".to_owned(),
                blocked_count: 6,
                message_count: 3,
            }],
            trusted_policy_count: 1,
            suspicious_policy_count: 1,
            blocked_policy_count: 1,
        };
        let policy = plume_core::DomainTrustPolicy {
            domain: "stripe.com".to_owned(),
            level: DomainTrustLevel::Trusted,
            note: "Billing".to_owned(),
            created_at_ts: 100,
            updated_at_ts: 100,
        };
        let stats_back: plume_core::PrivacyShieldStats =
            serde_json::from_value(serde_json::to_value(&sample_stats).unwrap()).unwrap();
        assert_eq!(stats_back, sample_stats);
        let policy_back: plume_core::DomainTrustPolicy =
            serde_json::from_value(serde_json::to_value(&policy).unwrap()).unwrap();
        assert_eq!(policy_back, policy);
    }
}
