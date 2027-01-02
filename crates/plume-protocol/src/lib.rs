mod ai_autopilot;
mod ai_batch_stream;
mod ai_benchmark;
mod ai_complete_stream;
mod ai_observability;
mod ai_resilience;
mod ai_translate_batch;
mod batch_ai;
mod events;
mod insights;
mod params;
mod results;
mod retention;
mod rule_audit;
mod search_health;
mod storage_hogs;
mod sync_activity;
mod translation_glossary;
mod translation_memory;

pub use ai_autopilot::*;
pub use ai_batch_stream::*;
pub use ai_benchmark::*;
pub use ai_complete_stream::*;
pub use ai_observability::*;
pub use ai_resilience::*;
pub use ai_translate_batch::*;
pub use batch_ai::*;
pub use events::*;
pub use insights::*;
pub use params::*;
pub use results::*;
pub use retention::*;
pub use rule_audit::*;
pub use search_health::*;
pub use storage_hogs::*;
pub use sync_activity::*;
pub use translation_glossary::*;
pub use translation_memory::*;

use plume_core::SmartFolderCounts;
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
    BriefingUrgency as ProtoBriefingUrgency, DomainTrustLevel as ProtoDomainTrustLevel,
    DomainTrustPolicy as ProtoDomainTrustPolicy, DraftRequest as ProtoDraftRequest,
    DuplicateCleanupResult, DuplicateCleanupResult as ProtoDuplicateCleanupResult,
    DuplicateCopyInfo, DuplicateCopyInfo as ProtoDuplicateCopyInfo, DuplicateMessageGroup,
    DuplicateMessageGroup as ProtoDuplicateMessageGroup, DuplicateScanReport,
    DuplicateScanReport as ProtoDuplicateScanReport, EmailAddress as ProtoEmailAddress,
    FolderInfo as ProtoFolderInfo, InboxCitation, InboxCitation as ProtoInboxCitation,
    IndexedAttachmentItem, IndexedAttachmentItem as ProtoIndexedAttachmentItem,
    MailCategory as ProtoMailCategory, MailLabel as ProtoMailLabel, MailRule as ProtoMailRule,
    MessageDetail as ProtoMessageDetail, OfflineMutationItem, OfflineMutationKind,
    OfflineMutationPayload, OfflineMutationStatus,
    OfflineQueueSnapshot as ProtoOfflineQueueSnapshot,
    PrivacyShieldStats as ProtoPrivacyShieldStats, ProviderPreset as ProtoProviderPreset,
    RagEmailCandidate, RagEmailCandidate as ProtoRagEmailCandidate,
    ReplyTemplate as ProtoReplyTemplate, RetentionAction, RetentionAction as ProtoRetentionAction,
    RetentionPolicy, RetentionPolicy as ProtoRetentionPolicy, RetentionPreview,
    RetentionPreview as ProtoRetentionPreview, RetentionRunResult,
    RetentionRunResult as ProtoRetentionRunResult, RetentionScope,
    RetentionScope as ProtoRetentionScope, RulePreviewResult as ProtoRulePreviewResult,
    RuleRunResult as ProtoRuleRunResult, SavedSearch as ProtoSavedSearch, ScreenerCandidate,
    ScreenerCandidate as ProtoScreenerCandidate, ScreenerDecision,
    ScreenerDecision as ProtoScreenerDecision, ScreenerDecisionRecord,
    ScreenerDecisionRecord as ProtoScreenerDecisionRecord, ScreenerDecisionResult, ScreenerSummary,
    ScreenerSummary as ProtoScreenerSummary, SecurityAuditFinding,
    SecurityAuditFinding as ProtoSecurityAuditFinding, SecurityAuditGrade,
    SecurityAuditGrade as ProtoSecurityAuditGrade, SecurityAuditReport,
    SecurityAuditReport as ProtoSecurityAuditReport, SecurityAuditSeverity,
    SecurityAuditSeverity as ProtoSecurityAuditSeverity, SecurityAuditSummary,
    SecurityAuditSummary as ProtoSecurityAuditSummary, SendRequest as ProtoSendRequest,
    SenderProfile, SenderProfile as ProtoSenderProfile, StructuredSearchQuery,
    StructuredSearchQuery as ProtoStructuredSearchQuery,
    SubscriptionSenderSummary as ProtoSubscriptionSenderSummary,
    TrackerHostStat as ProtoTrackerHostStat,
};

#[cfg(test)]
mod tests;
