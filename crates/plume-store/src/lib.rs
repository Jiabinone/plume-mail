mod ai_telemetry;
pub mod ops;
pub mod schema;
mod store_ai_cache_batch;
mod store_duplicates;
mod store_insights;
mod store_ooo;
mod store_productivity;
mod store_recurring;
mod store_rule_audit;
mod store_storage_hogs;
mod store_translation_glossary;
mod store_translation_memory;

pub use ops::{
    RagRetrievalFilter, StoredAiTelemetryTrace, StoredSenderTranslationOverride,
    StoredTranslationGlossaryEntry, StoredTranslationKindBreakdown, StoredTranslationLangBreakdown,
    StoredTranslationMemoryEntry, StoredTranslationMemoryList, StoredTranslationMemorySummary,
    UpsertTranslationGlossaryInput,
};

use plume_core::{
    AccountConfig, AccountId, AccountInfo, AccountSyncState, AttachmentCategory, AttachmentMeta,
    FolderInfo, FolderPath, IndexedAttachmentItem, MailCategory, MessageDetail, MessageFlagsUpdate,
    MessageId, MessageSummary, MessageUid, OFFLINE_MUTATION_MAX_ATTEMPTS, OfflineMutationPayload,
    OfflineMutationStatus, OtpRecord, OutboxId, OutboxItem, OutboxStatus, RagEmailCandidate,
    RetentionPolicy, RetentionPreview, RetentionRunResult, ScreenerCandidate, ScreenerDecision,
    ScreenerDecisionRecord, ScreenerDecisionResult, ScreenerSummary, SearchIndexAction,
    SearchIndexHealthReport, SearchIndexMaintenanceResult, SecurityAuditReport, SendRequest,
    SmartFolder,
};
use rusqlite::Connection;
use std::path::Path;
use thiserror::Error;
use tokio::sync::{mpsc, oneshot};

#[derive(Debug, Error)]
pub enum StoreError {
    #[error("sqlite error: {0}")]
    Sqlite(#[from] rusqlite::Error),
    #[error("serialization error: {0}")]
    Serde(#[from] serde_json::Error),
    #[error("not found: {0}")]
    NotFound(String),
    #[error("invalid state: {0}")]
    InvalidState(String),
    #[error("store worker closed")]
    Closed,
}

pub type StoreResult<T> = std::result::Result<T, StoreError>;

#[derive(Debug, Clone)]
pub struct UpsertMessageInput {
    pub id: MessageId,
    pub account_id: AccountId,
    pub folder_path: FolderPath,
    pub uid: MessageUid,
    pub message_id_header: Option<String>,
    pub thread_id: String,
    pub in_reply_to: Option<String>,
    pub references: Vec<String>,
    pub subject: String,
    pub from_name: Option<String>,
    pub from_addr: String,
    pub to: Vec<plume_core::EmailAddress>,
    pub cc: Vec<plume_core::EmailAddress>,
    pub date_ts: i64,
    pub snippet: String,
    pub text_body: String,
    pub html_body: Option<String>,
    pub attachments: Vec<AttachmentMeta>,
    pub is_read: bool,
    pub is_starred: bool,
    pub is_draft: bool,
    pub needs_reply: bool,
    pub snooze_until_ts: Option<i64>,
    pub follow_up_at_ts: Option<i64>,
    pub otp_code: Option<String>,
    pub otp_service: Option<String>,
    pub is_automated: bool,
    pub list_unsubscribe_url: Option<String>,
    pub list_unsubscribe_mailto: Option<String>,
    pub list_unsubscribe_post: bool,
    pub authentication_results: Option<String>,
    pub reply_to: Option<String>,
    pub raw_size: u64,
}

#[derive(Debug, Clone)]
pub struct ListMessagesQuery {
    pub smart_folder: Option<SmartFolder>,
    pub account_id: Option<AccountId>,
    pub folder: Option<FolderPath>,
    pub unread_only: bool,
    pub sender: Option<String>,
    pub category_filter: Option<String>,
    pub label_id: Option<String>,
    pub limit: usize,
    pub offset: usize,
}

/// Query filters and pagination parameters for [`Store::list_attachments`].
#[derive(Debug, Clone, Default)]
pub struct ListAttachmentsQuery {
    /// Optional category filter (`None` or `Some(AttachmentCategory::All)` returns all categories).
    pub category: Option<AttachmentCategory>,
    /// Optional account scope filter.
    pub account_id: Option<AccountId>,
    /// Optional case-insensitive substring query across filename, sender, and subject.
    pub query: Option<String>,
    /// Maximum number of indexed attachments to return.
    pub limit: usize,
    /// Number of indexed attachments to skip for pagination.
    pub offset: usize,
}

/// Input parameters for enqueueing or coalescing a persistent offline remote mutation.
#[derive(Debug, Clone)]
pub struct EnqueueOfflineMutationInput {
    pub id: Option<String>,
    pub account_id: AccountId,
    pub message_id: MessageId,
    pub folder_path: FolderPath,
    pub uid: MessageUid,
    pub subject: String,
    pub payload: OfflineMutationPayload,
    pub status: Option<OfflineMutationStatus>,
    pub attempts: Option<u32>,
    pub max_attempts: Option<u32>,
    pub next_retry_ts: Option<i64>,
    pub last_error: Option<String>,
}

impl EnqueueOfflineMutationInput {
    pub fn new(
        account_id: AccountId,
        message_id: MessageId,
        folder_path: FolderPath,
        uid: MessageUid,
        subject: String,
        payload: OfflineMutationPayload,
        last_error: Option<String>,
    ) -> Self {
        Self {
            id: None,
            account_id,
            message_id,
            folder_path,
            uid,
            subject,
            payload,
            status: None,
            attempts: None,
            max_attempts: Some(OFFLINE_MUTATION_MAX_ATTEMPTS),
            next_retry_ts: None,
            last_error,
        }
    }
}

type BoxJob = Box<dyn FnOnce(&mut Connection) + Send + 'static>;

/// Thread-safe async handle to the dedicated SQLite WAL + FTS5 OS thread.
#[derive(Clone)]
pub struct Store {
    tx: mpsc::UnboundedSender<BoxJob>,
}

impl Store {
    pub fn open(path: &Path) -> StoreResult<Self> {
        if let Some(parent) = path.parent() {
            let _ = std::fs::create_dir_all(parent);
        }
        let conn = Connection::open(path)?;
        Self::from_connection(conn, true)
    }

    /// Opens the store and runs schema migrations immediately, without running a synchronous
    /// full-table category backfill on the caller's startup path. Call
    /// `backfill_mail_categories_if_needed()` in a background task once the server is listening.
    pub fn open_without_backfill(path: &Path) -> StoreResult<Self> {
        if let Some(parent) = path.parent() {
            let _ = std::fs::create_dir_all(parent);
        }
        let conn = Connection::open(path)?;
        Self::from_connection(conn, false)
    }

    pub fn open_in_memory() -> StoreResult<Self> {
        let conn = Connection::open_in_memory()?;
        Self::from_connection(conn, true)
    }

    fn from_connection(mut conn: Connection, run_backfill: bool) -> StoreResult<Self> {
        schema::initialize_schema(&conn)?;
        if run_backfill {
            ops::backfill_verification_codes_if_needed(&mut conn)?;
            ops::backfill_mail_categories_if_needed(&mut conn)?;
            ops::backfill_message_attachments_if_needed(&mut conn)?;
        }
        let (tx, mut rx) = mpsc::unbounded_channel::<BoxJob>();
        std::thread::Builder::new()
            .name("plume-sqlite".to_owned())
            .spawn(move || {
                while let Some(job) = rx.blocking_recv() {
                    job(&mut conn);
                }
            })
            .map_err(|_| StoreError::Closed)?;
        Ok(Self { tx })
    }

    async fn exec<T: Send + 'static>(
        &self,
        f: impl FnOnce(&mut Connection) -> StoreResult<T> + Send + 'static,
    ) -> StoreResult<T> {
        let (resp_tx, resp_rx) = oneshot::channel();
        self.tx
            .send(Box::new(move |conn| {
                let res = f(conn);
                let _ = resp_tx.send(res);
            }))
            .map_err(|_| StoreError::Closed)?;
        resp_rx.await.map_err(|_| StoreError::Closed)?
    }

    pub async fn upsert_account(&self, config: AccountConfig) -> StoreResult<()> {
        self.exec(move |conn| ops::upsert_account(conn, &config))
            .await
    }

    pub async fn delete_account(&self, account_id: AccountId) -> StoreResult<()> {
        self.exec(move |conn| ops::delete_account(conn, &account_id))
            .await
    }

    pub async fn list_account_configs(&self) -> StoreResult<Vec<AccountConfig>> {
        self.exec(ops::list_account_configs).await
    }

    pub async fn get_account_config(&self, account_id: AccountId) -> StoreResult<AccountConfig> {
        self.exec(move |conn| ops::get_account_config(conn, &account_id))
            .await
    }

    pub async fn list_account_infos(&self) -> StoreResult<Vec<AccountInfo>> {
        self.exec(ops::list_account_infos).await
    }

    pub async fn set_account_state(
        &self,
        account_id: AccountId,
        state: AccountSyncState,
        last_sync_ts: Option<i64>,
        last_error: Option<String>,
    ) -> StoreResult<()> {
        self.exec(move |conn| {
            ops::set_account_state(
                conn,
                &account_id,
                state,
                last_sync_ts,
                last_error.as_deref(),
            )
        })
        .await
    }

    pub async fn upsert_folders(
        &self,
        account_id: AccountId,
        folders: Vec<FolderInfo>,
    ) -> StoreResult<()> {
        self.exec(move |conn| ops::upsert_folders(conn, &account_id, &folders))
            .await
    }

    pub async fn list_folders(
        &self,
        account_id: Option<AccountId>,
    ) -> StoreResult<Vec<FolderInfo>> {
        self.exec(move |conn| ops::list_folders(conn, account_id.as_ref()))
            .await
    }

    pub async fn get_folder_sync_cursor(
        &self,
        account_id: AccountId,
        folder: FolderPath,
    ) -> StoreResult<(Option<u32>, u32)> {
        self.exec(move |conn| ops::get_folder_sync_cursor(conn, &account_id, &folder))
            .await
    }

    pub async fn update_folder_sync_cursor(
        &self,
        account_id: AccountId,
        folder: FolderPath,
        uid_validity: Option<u32>,
        highest_uid: u32,
    ) -> StoreResult<()> {
        self.exec(move |conn| {
            ops::update_folder_sync_cursor(conn, &account_id, &folder, uid_validity, highest_uid)
        })
        .await
    }

    pub async fn upsert_message(&self, input: UpsertMessageInput) -> StoreResult<()> {
        self.exec(move |conn| ops::upsert_message(conn, &input))
            .await
    }

    pub async fn list_messages(
        &self,
        query: ListMessagesQuery,
    ) -> StoreResult<Vec<MessageSummary>> {
        self.exec(move |conn| ops::list_messages(conn, &query))
            .await
    }

    pub async fn get_message_detail(
        &self,
        message_id: MessageId,
        allow_remote: bool,
        block_remote_default: bool,
    ) -> StoreResult<MessageDetail> {
        self.exec(move |conn| {
            ops::get_message_detail(conn, &message_id, allow_remote, block_remote_default)
        })
        .await
    }

    pub async fn get_thread(&self, message_id: MessageId) -> StoreResult<Vec<MessageSummary>> {
        self.exec(move |conn| ops::get_thread(conn, &message_id))
            .await
    }

    pub async fn search_messages(
        &self,
        query: String,
        account_id: Option<AccountId>,
        limit: usize,
    ) -> StoreResult<Vec<MessageSummary>> {
        self.exec(move |conn| ops::search_messages(conn, &query, account_id.as_ref(), limit))
            .await
    }

    /// Collects deduplicated, Trash/Draft/Junk-free email candidates for Daily Inbox Briefing,
    /// ordered by urgency/actionability and recency.
    pub async fn collect_briefing_candidates(
        &self,
        window_hours: u32,
        now_ts: i64,
        limit: usize,
    ) -> StoreResult<Vec<RagEmailCandidate>> {
        self.exec(move |conn| ops::collect_briefing_candidates(conn, window_hours, now_ts, limit))
            .await
    }

    /// Retrieves and ranks local email candidates for Ask My Inbox using FTS5 trigram,
    /// escaped short-term `LIKE`, attachment filename matching, and intent boosts,
    /// constrained by `filter`.
    pub async fn retrieve_inbox_rag_context_filtered(
        &self,
        question: String,
        filter: RagRetrievalFilter,
        limit: usize,
    ) -> StoreResult<Vec<RagEmailCandidate>> {
        self.exec(move |conn| {
            ops::retrieve_inbox_rag_context_filtered(conn, &question, &filter, limit)
        })
        .await
    }

    /// Fetches deduplicated, visible RAG candidates for explicit `message_ids`
    /// under `filter`, preserving caller priority order.
    pub async fn fetch_rag_candidates_by_ids(
        &self,
        message_ids: Vec<MessageId>,
        filter: RagRetrievalFilter,
    ) -> StoreResult<Vec<RagEmailCandidate>> {
        self.exec(move |conn| ops::fetch_rag_candidates_by_ids(conn, &message_ids, &filter))
            .await
    }

    /// Retrieves and ranks local email candidates for Ask My Inbox using FTS5 trigram,
    /// escaped short-term `LIKE`, attachment filename matching, and intent boosts.
    pub async fn retrieve_inbox_rag_context(
        &self,
        question: String,
        account_id: Option<AccountId>,
        limit: usize,
    ) -> StoreResult<Vec<RagEmailCandidate>> {
        let filter = RagRetrievalFilter {
            account_id,
            ..Default::default()
        };
        self.retrieve_inbox_rag_context_filtered(question, filter, limit)
            .await
    }

    pub async fn set_message_flags(
        &self,
        message_id: MessageId,
        flags: MessageFlagsUpdate,
    ) -> StoreResult<MessageSummary> {
        self.exec(move |conn| ops::set_message_flags(conn, &message_id, &flags))
            .await
    }

    pub async fn set_message_category(
        &self,
        message_id: MessageId,
        category: MailCategory,
        source: String,
        apply_to_sender: bool,
        now_ts: i64,
    ) -> StoreResult<MessageSummary> {
        self.exec(move |conn| {
            ops::set_message_category(
                conn,
                &message_id,
                category,
                &source,
                apply_to_sender,
                now_ts,
            )
        })
        .await
    }

    pub async fn clear_needs_reply_for_reply(
        &self,
        account_id: AccountId,
        in_reply_to: Option<String>,
        references: Vec<String>,
    ) -> StoreResult<Vec<MessageId>> {
        self.exec(move |conn| {
            ops::clear_needs_reply_for_reply(conn, &account_id, in_reply_to.as_deref(), &references)
        })
        .await
    }

    #[allow(clippy::too_many_arguments)]
    pub async fn clear_follow_up_on_incoming_reply(
        &self,
        account_id: AccountId,
        thread_id: String,
        in_reply_to: Option<String>,
        references: Vec<String>,
        from_addr: String,
        own_account_addr: Option<String>,
        incoming_date_ts: i64,
    ) -> StoreResult<Vec<MessageId>> {
        self.exec(move |conn| {
            ops::clear_follow_up_on_incoming_reply(
                conn,
                &account_id,
                &thread_id,
                in_reply_to.as_deref(),
                &references,
                &from_addr,
                own_account_addr.as_deref(),
                incoming_date_ts,
            )
        })
        .await
    }

    pub async fn reclassify_historical_needs_reply(&self) -> StoreResult<usize> {
        self.exec(ops::reclassify_historical_needs_reply).await
    }

    pub async fn backfill_verification_codes(&self) -> StoreResult<usize> {
        self.exec(ops::backfill_verification_codes).await
    }

    pub async fn backfill_verification_codes_if_needed(&self) -> StoreResult<usize> {
        self.exec(ops::backfill_verification_codes_if_needed).await
    }

    pub async fn update_message_otp(
        &self,
        message_id: MessageId,
        otp_code: String,
        otp_service: Option<String>,
    ) -> StoreResult<bool> {
        self.exec(move |conn| {
            ops::update_message_otp(conn, &message_id, &otp_code, otp_service.as_deref())
        })
        .await
    }

    pub async fn backfill_mail_categories(&self) -> StoreResult<usize> {
        self.exec(ops::backfill_mail_categories).await
    }

    pub async fn backfill_mail_categories_if_needed(&self) -> StoreResult<usize> {
        self.exec(ops::backfill_mail_categories_if_needed).await
    }

    /// Lists indexed non-inline attachments matching the given filters.
    pub async fn list_attachments(
        &self,
        query: ListAttachmentsQuery,
    ) -> StoreResult<Vec<IndexedAttachmentItem>> {
        self.exec(move |conn| ops::list_attachments(conn, &query))
            .await
    }

    /// Backfills `message_attachments` for any message with `has_attachments = 1`
    /// that does not yet have indexed rows.
    pub async fn backfill_message_attachments(&self) -> StoreResult<usize> {
        self.exec(ops::backfill_message_attachments).await
    }

    /// Idempotently backfills missing `message_attachments` rows (fast no-op once populated).
    pub async fn backfill_message_attachments_if_needed(&self) -> StoreResult<usize> {
        self.exec(ops::backfill_message_attachments_if_needed).await
    }

    pub async fn get_message_summary(&self, message_id: MessageId) -> StoreResult<MessageSummary> {
        self.exec(move |conn| ops::get_message_summary(conn, &message_id))
            .await
    }

    pub async fn move_message(
        &self,
        message_id: MessageId,
        to_folder: FolderPath,
    ) -> StoreResult<MessageSummary> {
        self.exec(move |conn| ops::move_message(conn, &message_id, &to_folder))
            .await
    }

    pub async fn delete_message(&self, message_id: MessageId) -> StoreResult<MessageSummary> {
        self.exec(move |conn| ops::delete_message(conn, &message_id))
            .await
    }

    pub async fn set_snooze(
        &self,
        message_id: MessageId,
        until_ts: Option<i64>,
    ) -> StoreResult<MessageSummary> {
        self.exec(move |conn| ops::set_snooze(conn, &message_id, until_ts))
            .await
    }

    pub async fn wake_expired_snoozes(
        &self,
        now_ts: i64,
    ) -> StoreResult<Vec<(MessageId, AccountId, String)>> {
        self.exec(move |conn| ops::wake_expired_snoozes(conn, now_ts))
            .await
    }

    pub async fn set_follow_up(
        &self,
        message_id: MessageId,
        remind_at_ts: Option<i64>,
    ) -> StoreResult<MessageSummary> {
        self.exec(move |conn| ops::set_follow_up(conn, &message_id, remind_at_ts))
            .await
    }

    pub async fn pop_due_follow_ups(
        &self,
        now_ts: i64,
    ) -> StoreResult<Vec<(MessageId, AccountId, String)>> {
        self.exec(move |conn| ops::pop_due_follow_ups(conn, now_ts))
            .await
    }

    pub async fn list_otps(&self, limit: usize) -> StoreResult<Vec<OtpRecord>> {
        self.exec(move |conn| ops::list_otps(conn, limit)).await
    }

    pub async fn enqueue_outbox(
        &self,
        req: SendRequest,
        now_ts: i64,
        default_undo_secs: u64,
    ) -> StoreResult<OutboxItem> {
        self.exec(move |conn| ops::enqueue_outbox(conn, &req, now_ts, default_undo_secs))
            .await
    }

    pub async fn cancel_outbox(&self, outbox_id: OutboxId, now_ts: i64) -> StoreResult<OutboxItem> {
        self.exec(move |conn| ops::cancel_outbox(conn, &outbox_id, now_ts))
            .await
    }

    pub async fn retry_outbox(&self, outbox_id: OutboxId, now_ts: i64) -> StoreResult<OutboxItem> {
        self.exec(move |conn| ops::retry_outbox(conn, &outbox_id, now_ts))
            .await
    }

    pub async fn discard_outbox(&self, outbox_id: OutboxId) -> StoreResult<OutboxItem> {
        self.exec(move |conn| ops::discard_outbox(conn, &outbox_id))
            .await
    }

    pub async fn get_outbox_request(
        &self,
        outbox_id: OutboxId,
    ) -> StoreResult<(OutboxItem, SendRequest)> {
        self.exec(move |conn| ops::get_outbox_request(conn, &outbox_id))
            .await
    }

    pub async fn promote_due_outbox(&self, now_ts: i64) -> StoreResult<Vec<OutboxItem>> {
        self.exec(move |conn| ops::promote_due_outbox(conn, now_ts))
            .await
    }

    pub async fn claim_next_queued_outbox(
        &self,
        now_ts: i64,
    ) -> StoreResult<Option<(OutboxItem, SendRequest)>> {
        self.exec(move |conn| ops::claim_next_queued_outbox(conn, now_ts))
            .await
    }

    pub async fn update_outbox_status(
        &self,
        outbox_id: OutboxId,
        status: OutboxStatus,
        last_error: Option<String>,
        now_ts: i64,
    ) -> StoreResult<OutboxItem> {
        self.exec(move |conn| {
            ops::update_outbox_status(conn, &outbox_id, status, last_error.as_deref(), now_ts)
        })
        .await
    }

    pub async fn list_outbox(&self, pending_only: bool) -> StoreResult<Vec<OutboxItem>> {
        self.exec(move |conn| ops::list_outbox(conn, pending_only))
            .await
    }

    pub async fn list_pending_outbox_upload_ids(
        &self,
    ) -> StoreResult<std::collections::HashSet<String>> {
        self.exec(ops::list_pending_outbox_upload_ids).await
    }

    pub async fn list_pending_screener_candidates(
        &self,
        limit: usize,
    ) -> StoreResult<Vec<ScreenerCandidate>> {
        self.exec(move |conn| ops::list_pending_screener_candidates(conn, limit))
            .await
    }

    pub async fn list_screener_decisions(
        &self,
        limit: usize,
    ) -> StoreResult<Vec<ScreenerDecisionRecord>> {
        self.exec(move |conn| ops::list_screener_decisions(conn, limit))
            .await
    }

    pub async fn screener_summary(&self) -> StoreResult<ScreenerSummary> {
        self.exec(|conn| ops::screener_summary(conn)).await
    }

    pub async fn apply_screener_decision(
        &self,
        sender_address: String,
        display_name: String,
        decision: ScreenerDecision,
        now_ts: Option<i64>,
    ) -> StoreResult<ScreenerDecisionResult> {
        self.exec(move |conn| {
            ops::apply_screener_decision(conn, &sender_address, &display_name, decision, now_ts)
        })
        .await
    }

    pub async fn reset_screener_decision(
        &self,
        sender_address: String,
    ) -> StoreResult<(bool, ScreenerSummary)> {
        self.exec(move |conn| ops::reset_screener_decision(conn, &sender_address))
            .await
    }

    pub async fn list_retention_policies(&self) -> StoreResult<Vec<RetentionPolicy>> {
        self.exec(|conn| ops::list_retention_policies(conn)).await
    }

    pub async fn upsert_retention_policy(
        &self,
        policy: RetentionPolicy,
    ) -> StoreResult<RetentionPolicy> {
        self.exec(move |conn| ops::upsert_retention_policy(conn, &policy, None))
            .await
    }

    pub async fn upsert_retention_policy_at(
        &self,
        policy: RetentionPolicy,
        now_ts: i64,
    ) -> StoreResult<RetentionPolicy> {
        self.exec(move |conn| ops::upsert_retention_policy(conn, &policy, Some(now_ts)))
            .await
    }

    pub async fn delete_retention_policy(&self, policy_id: String) -> StoreResult<bool> {
        self.exec(move |conn| ops::delete_retention_policy(conn, &policy_id))
            .await
    }

    pub async fn preview_retention_policy(
        &self,
        policy_id: String,
        now_ts: i64,
        sample_limit: usize,
    ) -> StoreResult<RetentionPreview> {
        self.exec(move |conn| ops::preview_retention_policy(conn, &policy_id, now_ts, sample_limit))
            .await
    }

    pub async fn execute_retention_policy(
        &self,
        policy_id: String,
        now_ts: i64,
    ) -> StoreResult<RetentionRunResult> {
        self.exec(move |conn| ops::execute_retention_policy(conn, &policy_id, now_ts))
            .await
    }

    pub async fn execute_due_retention_policies(
        &self,
        now_ts: i64,
        min_interval_secs: i64,
    ) -> StoreResult<Vec<RetentionRunResult>> {
        self.exec(move |conn| ops::execute_due_retention_policies(conn, now_ts, min_interval_secs))
            .await
    }

    pub async fn audit_inbox_security(
        &self,
        account_id: Option<String>,
        limit: Option<usize>,
        max_findings: Option<usize>,
        now_ts: i64,
    ) -> StoreResult<SecurityAuditReport> {
        self.exec(move |conn| {
            ops::audit_inbox_security(conn, account_id.as_deref(), limit, max_findings, now_ts)
        })
        .await
    }

    pub async fn get_search_index_health(
        &self,
        run_integrity_check: bool,
        now_ts: i64,
    ) -> StoreResult<SearchIndexHealthReport> {
        self.exec(move |conn| ops::compute_search_index_health(conn, run_integrity_check, now_ts))
            .await
    }

    pub async fn maintain_search_index(
        &self,
        action: SearchIndexAction,
        now_ts: i64,
    ) -> StoreResult<SearchIndexMaintenanceResult> {
        self.exec(move |conn| ops::maintain_search_index(conn, action, now_ts))
            .await
    }
}
