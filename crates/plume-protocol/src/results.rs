use plume_core::{
    AiModelInfo, AiSummaryResult, MailCategory, MailLabel, MailRule, MessageId, MessageSummary,
    MessageUid, RulePreviewResult, ScreenerCandidate, ScreenerDecisionRecord, ScreenerSummary,
    SenderPreference,
};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AccountTestResult {
    pub ok: bool,
    pub message: String,
    pub folders_found: usize,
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
pub struct AttachmentDownloadResult {
    pub filename: String,
    pub content_type: String,
    pub size_bytes: u64,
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
pub struct AttachmentDeleteResult {
    pub deleted: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SenderPrefResult {
    pub preference: Option<SenderPreference>,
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
pub struct AiClassifyMessageResult {
    pub message: MessageSummary,
    pub category: MailCategory,
    pub reason: String,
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
pub struct SubscriptionArchiveSenderResult {
    pub sender_addr: String,
    pub archived_count: u64,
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
pub struct AiParseRuleResult {
    pub rule: MailRule,
    pub explanation: String,
    pub preview: RulePreviewResult,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiSummarizeStreamResult {
    pub stream_id: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cached: Option<AiSummaryResult>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiDraftReplyStreamResult {
    pub stream_id: String,
    pub subject: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiPolishTextStreamResult {
    pub stream_id: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiTranslateStreamResult {
    pub stream_id: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cached: Option<AiTranslateResult>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiCompleteTextResult {
    pub text: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiCancelStreamResult {
    pub canceled: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiListModelsResult {
    pub models: Vec<AiModelInfo>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DraftSavedResult {
    pub uid: MessageUid,
    pub message_id: MessageId,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScreenerListPendingResult {
    pub candidates: Vec<ScreenerCandidate>,
    pub summary: ScreenerSummary,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScreenerListDecisionsResult {
    pub decisions: Vec<ScreenerDecisionRecord>,
    pub summary: ScreenerSummary,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScreenerDecideResult {
    pub record: ScreenerDecisionRecord,
    pub affected_messages: u64,
    pub summary: ScreenerSummary,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScreenerResetResult {
    pub removed: bool,
    pub summary: ScreenerSummary,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LabelMergeResult {
    pub merged_source_count: usize,
    pub migrated_links: usize,
    pub target_label: MailLabel,
    pub labels: Vec<MailLabel>,
}
