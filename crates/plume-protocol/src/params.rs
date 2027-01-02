use plume_core::{
    AccountConfig, AccountId, AiConfig, AiScenario, AliasId, AppSettings, DomainTrustLevel,
    FolderPath, MailCategory, MailLabel, MailRule, MessageFlagsUpdate, MessageId, OutboxId,
    ReplyTemplate, SavedSearch, ScreenerDecision, SenderPreference, SmartFolder,
};
use serde::{Deserialize, Serialize};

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
pub struct OAuthSessionParams {
    pub session_id: String,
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
pub struct AttachmentUploadParams {
    pub filename: String,
    #[serde(default)]
    pub content_type: Option<String>,
    pub data_base64: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AttachmentDeleteParams {
    pub upload_id: String,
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

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LabelMergeParams {
    pub source_label_ids: Vec<String>,
    pub target_label_id: String,
    #[serde(default = "default_true")]
    pub delete_sources: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LabelReorderParams {
    pub label_ids: Vec<String>,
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
pub struct AiClassifyMessageParams {
    pub message_id: MessageId,
    #[serde(default)]
    pub output_language: Option<String>,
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
pub struct SubscriptionArchiveSenderParams {
    pub sender_addr: String,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct AiDigestSubscriptionsParams {
    #[serde(default)]
    pub output_language: Option<String>,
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

/// Single prior Q&A turn attached to `ai.ask_inbox` for multi-turn conversational context.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAskHistoryTurn {
    pub question: String,
    pub answer: String,
    #[serde(default)]
    pub cited_message_ids: Vec<String>,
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
    /// Optional lookback window in hours (clamped to `1..=8760` by the daemon).
    #[serde(default)]
    pub window_hours: Option<u32>,
    /// Optional sender name or email address filter (case-insensitive substring).
    #[serde(default)]
    pub sender: Option<String>,
    /// When true, restrict retrieval to VIP senders (`sender_preferences.is_vip = 1`).
    #[serde(default)]
    pub vip_only: Option<bool>,
    /// When true, restrict retrieval to messages that have non-inline/flagged attachments.
    #[serde(default)]
    pub has_attachment: Option<bool>,
    /// Optional prior conversation turns (oldest-to-newest) for multi-turn follow-ups.
    #[serde(default)]
    pub conversation_history: Vec<AiAskHistoryTurn>,
}

/// Parameters for the `ai.ask_inbox_stream` streaming RPC method.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAskInboxStreamParams {
    /// Natural-language question in Chinese or English to answer from local mailbox context.
    pub question: String,
    /// Optional account scope filter restricting local FTS5 retrieval to a single account.
    #[serde(default)]
    pub account_id: Option<AccountId>,
    /// Optional BCP-47 locale hint (e.g. `"zh-Hans"`, `"en"`) for the synthesized answer.
    #[serde(default)]
    pub locale: Option<String>,
    /// Optional lookback window in hours (clamped to `1..=8760` by the daemon).
    #[serde(default)]
    pub window_hours: Option<u32>,
    /// Optional sender name or email address filter (case-insensitive substring).
    #[serde(default)]
    pub sender: Option<String>,
    /// When true, restrict retrieval to VIP senders (`sender_preferences.is_vip = 1`).
    #[serde(default)]
    pub vip_only: Option<bool>,
    /// When true, restrict retrieval to messages that have non-inline/flagged attachments.
    #[serde(default)]
    pub has_attachment: Option<bool>,
    /// Optional prior conversation turns (oldest-to-newest) for multi-turn follow-ups.
    #[serde(default)]
    pub conversation_history: Vec<AiAskHistoryTurn>,
    /// Optional client-assigned stream identifier used to correlate SSE events and cancellation.
    #[serde(default)]
    pub stream_id: Option<String>,
}

/// Immediate acknowledgment payload returned by `ai.ask_inbox_stream`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiAskInboxStreamResult {
    pub stream_id: String,
    pub retrieved_count: usize,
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
pub struct AiDraftReplyStreamParams {
    pub message_id: MessageId,
    #[serde(default)]
    pub instruction: Option<String>,
    #[serde(default)]
    pub output_language: Option<String>,
    #[serde(default)]
    pub stream_id: Option<String>,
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
pub struct AiCancelStreamParams {
    pub stream_id: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TranslationGlossaryParam {
    pub source: String,
    #[serde(default)]
    pub target: Option<String>,
    #[serde(default)]
    pub preserve_original: bool,
    #[serde(default)]
    pub note: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiTranslateStreamParams {
    #[serde(default)]
    pub message_id: Option<MessageId>,
    #[serde(default)]
    pub subject: String,
    pub body: String,
    #[serde(default)]
    pub target_language: Option<String>,
    #[serde(default)]
    pub tone: Option<String>,
    #[serde(default)]
    pub glossary: Vec<TranslationGlossaryParam>,
    #[serde(default)]
    pub stream_id: Option<String>,
    #[serde(default)]
    pub force_refresh: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiConfigDraftParams {
    pub config: AiConfig,
    #[serde(default)]
    pub api_key_plaintext: Option<String>,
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
    #[serde(default)]
    pub ai_fallback_api_key_plaintext: Option<String>,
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

/// Parameters for the `security.audit_inbox` RPC method.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct SecurityAuditInboxParams {
    /// Optional account scope filter; scans all accounts when `None`.
    #[serde(default)]
    pub account_id: Option<String>,
    /// Maximum number of recent non-draft inbox messages to scan (`1..=500`, default `200`).
    #[serde(default)]
    pub limit: Option<usize>,
    /// Maximum number of prioritized findings to return (`1..=100`, default `30`).
    #[serde(default)]
    pub max_findings: Option<usize>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct ScreenerListParams {
    #[serde(default = "default_limit")]
    pub limit: usize,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ScreenerDecideParams {
    pub sender_address: String,
    #[serde(default)]
    pub display_name: String,
    pub decision: ScreenerDecision,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ScreenerResetParams {
    pub sender_address: String,
}

/// Parameters for the `storage.scan_duplicates` RPC method.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct StorageScanDuplicatesParams {
    #[serde(default)]
    pub account_id: Option<AccountId>,
    #[serde(default)]
    pub limit: Option<usize>,
}

/// Parameters for the `storage.cleanup_duplicates` RPC method.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct StorageCleanupDuplicatesParams {
    pub message_ids: Vec<MessageId>,
}

/// Parameters for the `ai.complete_text` non-translation completion / structured-JSON RPC method.
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct AiCompleteTextParams {
    #[serde(default)]
    pub system: Option<String>,
    pub prompt: String,
    #[serde(default)]
    pub scenario: Option<AiScenario>,
    #[serde(default)]
    pub output_language: Option<String>,
    #[serde(default)]
    pub response_format: Option<String>,
    #[serde(default)]
    pub glossary: Vec<TranslationGlossaryParam>,
}

fn default_limit() -> usize {
    50
}

fn default_temp_ttl() -> u64 {
    3600
}

fn default_true() -> bool {
    true
}
