pub mod attachments;
pub mod briefing;
pub mod calendar;
pub mod diagnostics;
pub mod duplicates;
pub mod error;
pub mod insights;
pub mod labels;
pub mod needs_reply;
pub mod offline_queue;
pub mod ooo;
pub mod otp;
pub mod presets;
pub mod proxy;
pub mod recurring;
#[cfg(test)]
mod recurring_tests;
pub mod retention;
pub mod rule_audit;
pub mod rules;
pub mod sanitize;
pub mod screener;
pub mod search;
pub mod search_health;
pub mod secret;
pub mod security;
pub mod sync_activity;
pub mod templates;
pub mod traits;
pub mod triage;
pub mod types;
pub mod unsubscribe;

pub use attachments::{
    AttachmentCategory, IndexedAttachmentItem, classify_attachment, is_cid_referenced_in_html,
    is_effective_inline_attachment, is_inline_attachment, is_non_user_attachment,
    is_non_user_attachment_meta,
};
pub use briefing::{
    AiAskInboxResult, AiDailyBriefingResult, BriefingItem, BriefingSection, BriefingSectionKind,
    BriefingUrgency, InboxCitation, RagEmailCandidate, extract_rag_keywords,
    is_generic_rag_intent_token, sanitize_ask_citations, sanitize_briefing_result,
};
pub use calendar::*;
pub use diagnostics::{
    AccountStorageSummary, AccountSyncHealth, CachePruneRequest, CachePruneResult,
    StorageBreakdown, SyncHealthReport, SyncHealthState, VacuumResult,
};
pub use duplicates::{
    DuplicateCleanupResult, DuplicateCopyInfo, DuplicateMessageGroup, DuplicateScanReport,
    folder_keep_priority, normalize_dedup_key,
};
pub use error::{CoreError, Result};
pub use insights::{
    CategoryBreakdownItem, DEFAULT_INSIGHTS_WINDOW_DAYS, DailyVolumePoint, HourlyBucket,
    INSIGHTS_TOP_SENDERS_LIMIT, InboxInsightsOverview, InboxInsightsReport, InboxInsightsWindow,
    TopSenderInsight, clamp_insights_days,
};
pub use labels::*;
pub use needs_reply::{NeedsReplyInput, should_mark_needs_reply};
pub use offline_queue::{
    OFFLINE_MUTATION_BACKOFF_SCHEDULE_SECS, OFFLINE_MUTATION_MAX_ATTEMPTS, OfflineMutationItem,
    OfflineMutationKind, OfflineMutationPayload, OfflineMutationStatus, OfflineQueueSnapshot,
    coalesce_flag_values, coalesce_label_diff, next_retry_delay_secs,
};
pub use ooo::{
    OOO_DEFAULT_COOLDOWN_DAYS, OOO_DEFAULT_SUBJECT_PREFIX, OOO_MAX_COOLDOWN_DAYS,
    OOO_MIN_COOLDOWN_DAYS, OutOfOfficeConfig, OutOfOfficeDecision, OutOfOfficeEvalInput,
    OutOfOfficePreviewItem, OutOfOfficePreviewReport, OutOfOfficeReplyLogEntry,
    OutOfOfficeSkipReason, RenderedOutOfOfficeReply, evaluate_ooo_eligibility,
    normalize_excluded_domain, render_ooo_reply, sanitize_header_value,
};
pub use otp::{
    ExtractedOtp, OtpExtractionInput, OtpExtractionOutcome, extract_plain_text_for_otp,
    extract_verification_code, extract_verification_code_rich, has_security_otp_intent,
    validate_ai_extracted_otp,
};
pub use presets::{detect_preset_for_email, preset_by_id, provider_presets};
pub use proxy::{ProxyConfig, connect_tcp};
pub use recurring::{
    RECURRING_MAX_BODY_CHARS, RECURRING_MAX_PREVIEW_COUNT, RECURRING_MAX_SUBJECT_CHARS,
    RECURRING_MAX_TITLE_CHARS, RECURRING_MAX_TZ_OFFSET_MINUTES, RECURRING_MIN_TZ_OFFSET_MINUTES,
    RecurrenceCadence, RecurringRunEntry, RecurringRunStatus, RecurringSchedule,
    build_occurrence_idempotency_key, civil_from_days, compute_next_run_ts, days_from_civil,
    days_in_month, is_leap_year, iso_weekday_from_days, preview_next_runs,
    validate_recurring_schedule,
};
pub use retention::{
    RETENTION_MAX_DAYS, RETENTION_MIN_DAYS, RETENTION_PREVIEW_MAX_SAMPLES, RetentionAction,
    RetentionPolicy, RetentionPreview, RetentionRunResult, RetentionScope, clamp_retention_days,
    default_retention_presets, normalize_retention_domain, normalize_retention_policy,
};
pub use rule_audit::{
    RULE_EXECUTION_LOG_DEFAULT_LIMIT, RULE_EXECUTION_LOG_MAX_LIMIT, RULE_EXECUTION_LOG_MAX_ROWS,
    RuleExecutionLogEntry, RuleHitStat, RuleTriggerSource, clamp_rule_audit_limit,
    format_rule_actions_summary,
};
pub use rules::{
    MailRule, RuleAction, RuleActionKind, RuleAffectedMessage, RuleAppliedDelta,
    RuleApplyMessageResult, RuleCondition, RuleConditionField, RuleConditionOp, RuleEvalInput,
    RuleMatchMode, RulePreviewResult, RuleRunResult, evaluate_rule, normalize_rule, validate_rule,
};
pub use sanitize::{SanitizedHtml, sanitize_email_html};
pub use screener::{
    ScreenerCandidate, ScreenerDecision, ScreenerDecisionRecord, ScreenerDecisionResult,
    ScreenerSummary, extract_screener_domain, normalize_screener_sender,
};
pub use search::{
    AiParseSearchResult, StructuredSearchQuery, parse_category_alias, parse_search_query,
    parse_utc_date,
};
pub use search_health::{
    AccountIndexCoverage, FTS_INDEX_TOKENIZER, FtsShadowTableStat, SearchIndexAction,
    SearchIndexHealthReport, SearchIndexMaintenanceResult, SearchIndexStatus,
    compute_search_coverage_pct, derive_search_index_status,
};
pub use secret::{SecretValue, Vault};
pub use security::{
    AuthCheckStatus, DomainTrustLevel, DomainTrustPolicy, EmailAuthResults, MessageSecurityReport,
    MismatchedLink, PrivacyShieldStats, SecurityAnalysisInput, SecurityAuditFinding,
    SecurityAuditGrade, SecurityAuditReport, SecurityAuditSeverity, SecurityAuditSummary,
    SecurityRiskLevel, SecuritySignal, SecuritySignalKind, TrackerHostStat,
    analyze_message_security, apply_domain_trust_policy, compute_audit_score_and_grade,
    domain_lookup_candidates, normalize_policy_domain, parse_authentication_results, parse_mailbox,
};
pub use sync_activity::{
    SYNC_ACTIVITY_DEFAULT_LIMIT, SYNC_ACTIVITY_MAX_LIMIT, SYNC_ACTIVITY_MAX_MESSAGE_CHARS,
    SYNC_ACTIVITY_MAX_PER_ACCOUNT, SyncActivityEntry, SyncActivityKind, SyncActivityLevel,
    SyncActivityReport, SyncActivitySummary, clamp_sync_activity_limit, scrub_sync_error_message,
};
pub use templates::*;
pub use traits::{FetchedMessage, MailBackend, MailSender, MessageFlagsUpdate, SyncDelta};
pub use triage::{TriageConfidence, TriageInput, TriageResult, classify_message};
pub use types::*;
pub use unsubscribe::{
    UnsubscribeInfo, is_disallowed_ip, parse_list_unsubscribe_headers, validate_public_https_url,
};
