pub mod ops;
pub mod schema;

use plume_core::{
    AccountConfig, AccountId, AccountInfo, AccountSyncState, AliasId, AppSettings,
    AttachmentCategory, AttachmentMeta, DomainTrustLevel, DomainTrustPolicy, FolderInfo,
    FolderPath, IndexedAttachmentItem, MailCategory, MailLabel, MailRule, MessageDetail,
    MessageFlagsUpdate, MessageId, MessageSummary, MessageUid, OFFLINE_MUTATION_MAX_ATTEMPTS,
    OfflineMutationItem, OfflineMutationPayload, OfflineMutationStatus, OfflineQueueSnapshot,
    OtpRecord, OutboxId, OutboxItem, OutboxStatus, PrivacyShieldStats, RagEmailCandidate,
    ReplyTemplate, RuleApplyMessageResult, RulePreviewResult, RuleRunResult, SavedSearch,
    SendRequest, SenderPreference, SenderProfile, SmartFolder, SmartFolderCounts, StorageBreakdown,
    SubscriptionSenderSummary, TempAlias, TempMessage, VacuumResult,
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
    /// escaped short-term `LIKE`, attachment filename matching, and intent boosts.
    pub async fn retrieve_inbox_rag_context(
        &self,
        question: String,
        account_id: Option<AccountId>,
        limit: usize,
    ) -> StoreResult<Vec<RagEmailCandidate>> {
        self.exec(move |conn| {
            ops::retrieve_inbox_rag_context(conn, &question, account_id.as_ref(), limit)
        })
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

    pub async fn trust_sender(&self, sender: String) -> StoreResult<()> {
        self.exec(move |conn| ops::trust_sender(conn, &sender))
            .await
    }

    pub async fn untrust_sender(&self, sender: String) -> StoreResult<()> {
        self.exec(move |conn| ops::untrust_sender(conn, &sender))
            .await
    }

    pub async fn list_trusted_senders(&self) -> StoreResult<Vec<String>> {
        self.exec(ops::list_trusted_senders).await
    }

    pub async fn get_sender_preference(
        &self,
        sender_addr: String,
    ) -> StoreResult<Option<SenderPreference>> {
        self.exec(move |conn| ops::get_sender_preference(conn, &sender_addr))
            .await
    }

    pub async fn list_sender_preferences(&self) -> StoreResult<Vec<SenderPreference>> {
        self.exec(ops::list_sender_preferences).await
    }

    pub async fn upsert_sender_preference(
        &self,
        preference: SenderPreference,
    ) -> StoreResult<Option<SenderPreference>> {
        self.exec(move |conn| ops::upsert_sender_preference(conn, &preference))
            .await
    }

    pub async fn set_sender_vip(
        &self,
        sender_addr: String,
        is_vip: bool,
        now_ts: i64,
    ) -> StoreResult<Option<SenderPreference>> {
        self.exec(move |conn| ops::set_sender_vip(conn, &sender_addr, is_vip, now_ts))
            .await
    }

    pub async fn delete_sender_preference(&self, sender_addr: String) -> StoreResult<bool> {
        self.exec(move |conn| ops::delete_sender_preference(conn, &sender_addr))
            .await
    }

    pub async fn create_temp_alias(
        &self,
        address: String,
        domain: String,
        note: Option<String>,
        expires_at_ts: i64,
        now_ts: i64,
    ) -> StoreResult<TempAlias> {
        self.exec(move |conn| {
            ops::create_temp_alias(
                conn,
                &address,
                &domain,
                note.as_deref(),
                expires_at_ts,
                now_ts,
            )
        })
        .await
    }

    pub async fn list_temp_aliases(&self) -> StoreResult<Vec<TempAlias>> {
        self.exec(ops::list_temp_aliases).await
    }

    pub async fn delete_temp_alias(&self, alias_id: AliasId) -> StoreResult<()> {
        self.exec(move |conn| ops::delete_temp_alias(conn, &alias_id))
            .await
    }

    #[allow(clippy::too_many_arguments)]
    pub async fn insert_temp_message(
        &self,
        to_address: String,
        from_addr: String,
        subject: String,
        text_body: String,
        html_body: Option<String>,
        otp_code: Option<String>,
        received_at_ts: i64,
    ) -> StoreResult<TempMessage> {
        self.exec(move |conn| {
            ops::insert_temp_message(
                conn,
                &to_address,
                &from_addr,
                &subject,
                &text_body,
                html_body.as_deref(),
                otp_code.as_deref(),
                received_at_ts,
            )
        })
        .await
    }

    pub async fn list_temp_messages(&self, alias_id: AliasId) -> StoreResult<Vec<TempMessage>> {
        self.exec(move |conn| ops::list_temp_messages(conn, &alias_id))
            .await
    }

    pub async fn purge_expired_temp_aliases(&self, now_ts: i64) -> StoreResult<usize> {
        self.exec(move |conn| ops::purge_expired_temp_aliases(conn, now_ts))
            .await
    }

    pub async fn get_ai_cache(&self, key: String) -> StoreResult<Option<String>> {
        self.exec(move |conn| ops::get_ai_cache(conn, &key)).await
    }

    pub async fn set_ai_cache(
        &self,
        key: String,
        kind: String,
        content_json: String,
    ) -> StoreResult<()> {
        self.exec(move |conn| ops::set_ai_cache(conn, &key, &kind, &content_json))
            .await
    }

    pub async fn get_settings(&self) -> StoreResult<AppSettings> {
        self.exec(ops::get_settings).await
    }

    pub async fn save_settings(&self, settings: AppSettings) -> StoreResult<()> {
        self.exec(move |conn| ops::save_settings(conn, &settings))
            .await
    }

    pub async fn smart_folder_counts(&self) -> StoreResult<(u64, SmartFolderCounts)> {
        self.exec(ops::smart_folder_counts).await
    }

    pub async fn list_subscriptions(
        &self,
        now_ts: i64,
    ) -> StoreResult<Vec<SubscriptionSenderSummary>> {
        self.exec(move |conn| ops::list_subscriptions(conn, now_ts))
            .await
    }

    pub async fn mark_sender_unsubscribed(
        &self,
        sender_addr: String,
        now_ts: i64,
        also_route_promotions: bool,
    ) -> StoreResult<SenderPreference> {
        self.exec(move |conn| {
            ops::mark_sender_unsubscribed(conn, &sender_addr, now_ts, also_route_promotions)
        })
        .await
    }

    pub async fn archive_sender_messages(
        &self,
        sender_addr: String,
    ) -> StoreResult<Vec<(MessageId, AccountId)>> {
        self.exec(move |conn| ops::archive_sender_messages(conn, &sender_addr))
            .await
    }

    pub async fn message_exists(&self, message_id: MessageId) -> StoreResult<bool> {
        self.exec(move |conn| ops::message_exists(conn, &message_id))
            .await
    }

    pub async fn list_mail_rules(&self) -> StoreResult<Vec<MailRule>> {
        self.exec(ops::list_mail_rules).await
    }

    pub async fn get_mail_rule(&self, rule_id: String) -> StoreResult<MailRule> {
        self.exec(move |conn| ops::get_mail_rule(conn, &rule_id))
            .await
    }

    pub async fn upsert_mail_rule(&self, rule: MailRule, now_ts: i64) -> StoreResult<MailRule> {
        self.exec(move |conn| ops::upsert_mail_rule(conn, &rule, now_ts))
            .await
    }

    pub async fn delete_mail_rule(&self, rule_id: String) -> StoreResult<bool> {
        self.exec(move |conn| ops::delete_mail_rule(conn, &rule_id))
            .await
    }

    pub async fn preview_mail_rule(
        &self,
        rule: MailRule,
        limit: usize,
    ) -> StoreResult<RulePreviewResult> {
        self.exec(move |conn| ops::preview_mail_rule(conn, &rule, limit))
            .await
    }

    pub async fn apply_mail_rule_to_existing(
        &self,
        rule_id: String,
        now_ts: i64,
    ) -> StoreResult<RuleRunResult> {
        self.exec(move |conn| ops::apply_mail_rule_to_existing(conn, &rule_id, now_ts))
            .await
    }

    pub async fn apply_enabled_rules_to_message(
        &self,
        message_id: MessageId,
        now_ts: i64,
    ) -> StoreResult<RuleApplyMessageResult> {
        self.exec(move |conn| ops::apply_enabled_rules_to_message(conn, &message_id, now_ts))
            .await
    }

    pub async fn list_saved_searches(&self) -> StoreResult<Vec<SavedSearch>> {
        self.exec(ops::list_saved_searches).await
    }

    pub async fn upsert_saved_search(
        &self,
        saved_search: SavedSearch,
        now_ts: i64,
    ) -> StoreResult<SavedSearch> {
        self.exec(move |conn| ops::upsert_saved_search(conn, &saved_search, now_ts))
            .await
    }

    pub async fn delete_saved_search(&self, id: String) -> StoreResult<bool> {
        self.exec(move |conn| ops::delete_saved_search(conn, &id))
            .await
    }

    pub async fn list_reply_templates(&self) -> StoreResult<Vec<ReplyTemplate>> {
        self.exec(ops::list_reply_templates).await
    }

    pub async fn upsert_reply_template(
        &self,
        template: ReplyTemplate,
        now_ts: i64,
    ) -> StoreResult<ReplyTemplate> {
        self.exec(move |conn| ops::upsert_reply_template(conn, &template, now_ts))
            .await
    }

    pub async fn delete_reply_template(&self, id: String) -> StoreResult<bool> {
        self.exec(move |conn| ops::delete_reply_template(conn, &id))
            .await
    }

    pub async fn record_reply_template_use(
        &self,
        id: String,
        now_ts: i64,
    ) -> StoreResult<ReplyTemplate> {
        self.exec(move |conn| ops::record_reply_template_use(conn, &id, now_ts))
            .await
    }

    pub async fn get_sender_profile(
        &self,
        sender_addr: String,
        recent_limit: usize,
    ) -> StoreResult<SenderProfile> {
        self.exec(move |conn| ops::get_sender_profile(conn, &sender_addr, recent_limit))
            .await
    }

    pub async fn list_labels(&self) -> StoreResult<Vec<MailLabel>> {
        self.exec(ops::list_labels).await
    }

    pub async fn upsert_label(&self, label: MailLabel, now_ts: i64) -> StoreResult<MailLabel> {
        self.exec(move |conn| ops::upsert_label(conn, &label, now_ts))
            .await
    }

    pub async fn delete_label(&self, id: String) -> StoreResult<bool> {
        self.exec(move |conn| ops::delete_label(conn, &id)).await
    }

    pub async fn set_message_labels(
        &self,
        message_id: MessageId,
        label_ids: Vec<String>,
        now_ts: i64,
    ) -> StoreResult<Vec<MailLabel>> {
        self.exec(move |conn| ops::set_message_labels(conn, &message_id, &label_ids, now_ts))
            .await
    }

    pub async fn batch_set_message_labels(
        &self,
        message_ids: Vec<MessageId>,
        add_label_ids: Vec<String>,
        remove_label_ids: Vec<String>,
        now_ts: i64,
    ) -> StoreResult<usize> {
        self.exec(move |conn| {
            ops::batch_set_message_labels(
                conn,
                &message_ids,
                &add_label_ids,
                &remove_label_ids,
                now_ts,
            )
        })
        .await
    }

    pub async fn ensure_label_by_name(&self, name: String, now_ts: i64) -> StoreResult<MailLabel> {
        self.exec(move |conn| ops::ensure_label_by_name(conn, &name, now_ts))
            .await
    }

    pub async fn set_thread_muted(
        &self,
        thread_id: String,
        muted: bool,
        now_ts: i64,
    ) -> StoreResult<bool> {
        self.exec(move |conn| ops::set_thread_muted(conn, &thread_id, muted, now_ts))
            .await
    }

    pub async fn is_thread_muted(&self, thread_id: String) -> StoreResult<bool> {
        self.exec(move |conn| ops::is_thread_muted(conn, &thread_id))
            .await
    }

    pub async fn list_muted_threads(&self) -> StoreResult<Vec<String>> {
        self.exec(ops::list_muted_threads).await
    }

    pub async fn compute_storage_breakdown(
        &self,
        db_path: Option<std::path::PathBuf>,
        attachment_cache_dir: Option<std::path::PathBuf>,
    ) -> StoreResult<StorageBreakdown> {
        self.exec(move |conn| {
            ops::compute_storage_breakdown(
                conn,
                db_path.as_deref(),
                attachment_cache_dir.as_deref(),
            )
        })
        .await
    }

    pub async fn clear_ai_cache(&self) -> StoreResult<(u64, u64)> {
        self.exec(ops::clear_ai_cache).await
    }

    pub async fn vacuum_database(
        &self,
        db_path: Option<std::path::PathBuf>,
    ) -> StoreResult<VacuumResult> {
        self.exec(move |conn| ops::vacuum_database(conn, db_path.as_deref()))
            .await
    }

    pub async fn enqueue_offline_mutation(
        &self,
        input: EnqueueOfflineMutationInput,
        now_ts: i64,
    ) -> StoreResult<Option<OfflineMutationItem>> {
        self.exec(move |conn| ops::enqueue_offline_mutation(conn, &input, now_ts))
            .await
    }

    pub async fn list_offline_mutations(&self) -> StoreResult<OfflineQueueSnapshot> {
        self.exec(ops::list_offline_mutations).await
    }

    pub async fn get_offline_mutation(
        &self,
        id: String,
    ) -> StoreResult<Option<OfflineMutationItem>> {
        self.exec(move |conn| ops::get_offline_mutation(conn, &id))
            .await
    }

    pub async fn list_due_offline_mutations(
        &self,
        now_ts: i64,
        limit: usize,
    ) -> StoreResult<Vec<OfflineMutationItem>> {
        self.exec(move |conn| ops::list_due_offline_mutations(conn, now_ts, limit))
            .await
    }

    pub async fn mark_offline_mutation_retrying(
        &self,
        id: String,
        now_ts: i64,
    ) -> StoreResult<Option<OfflineMutationItem>> {
        self.exec(move |conn| ops::mark_offline_mutation_retrying(conn, &id, now_ts))
            .await
    }

    pub async fn requeue_stale_retrying_mutations(
        &self,
        stale_before_ts: Option<i64>,
        now_ts: i64,
    ) -> StoreResult<usize> {
        self.exec(move |conn| ops::requeue_stale_retrying_mutations(conn, stale_before_ts, now_ts))
            .await
    }

    pub async fn complete_offline_mutation(
        &self,
        id: String,
        expected_updated_at_ts: Option<i64>,
    ) -> StoreResult<bool> {
        self.exec(move |conn| ops::complete_offline_mutation(conn, &id, expected_updated_at_ts))
            .await
    }

    pub async fn reschedule_offline_mutation(
        &self,
        id: String,
        error: String,
        now_ts: i64,
        expected_updated_at_ts: Option<i64>,
    ) -> StoreResult<Option<OfflineMutationItem>> {
        self.exec(move |conn| {
            ops::reschedule_offline_mutation(conn, &id, &error, now_ts, expected_updated_at_ts)
        })
        .await
    }

    pub async fn force_retry_offline_mutations(
        &self,
        mutation_id: Option<String>,
        now_ts: i64,
    ) -> StoreResult<Vec<OfflineMutationItem>> {
        self.exec(move |conn| {
            ops::force_retry_offline_mutations(conn, mutation_id.as_deref(), now_ts)
        })
        .await
    }

    pub async fn discard_offline_mutation(&self, id: String) -> StoreResult<bool> {
        self.exec(move |conn| ops::discard_offline_mutation(conn, &id))
            .await
    }

    pub async fn list_domain_policies(
        &self,
        level_filter: Option<DomainTrustLevel>,
    ) -> StoreResult<Vec<DomainTrustPolicy>> {
        self.exec(move |conn| ops::list_domain_policies(conn, level_filter))
            .await
    }

    pub async fn upsert_domain_policy(
        &self,
        domain: String,
        level: DomainTrustLevel,
        note: Option<String>,
        now_ts: i64,
    ) -> StoreResult<DomainTrustPolicy> {
        self.exec(move |conn| {
            ops::upsert_domain_policy(conn, &domain, level, note.as_deref(), now_ts)
        })
        .await
    }

    pub async fn delete_domain_policy(&self, domain: String) -> StoreResult<bool> {
        self.exec(move |conn| ops::delete_domain_policy(conn, &domain))
            .await
    }

    pub async fn record_message_tracker_stats(
        &self,
        message_id: String,
        account_id: String,
        blocked_count: usize,
        tracker_hosts: Vec<String>,
        scanned_at_ts: i64,
    ) -> StoreResult<()> {
        self.exec(move |conn| {
            ops::record_message_tracker_stats(
                conn,
                &message_id,
                &account_id,
                blocked_count,
                &tracker_hosts,
                scanned_at_ts,
            )
        })
        .await
    }

    pub async fn get_privacy_shield_stats(
        &self,
        top_limit: usize,
    ) -> StoreResult<PrivacyShieldStats> {
        self.exec(move |conn| ops::get_privacy_shield_stats(conn, top_limit))
            .await
    }
}
