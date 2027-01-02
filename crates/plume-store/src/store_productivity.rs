use crate::{EnqueueOfflineMutationInput, Store, StoreResult, ops};
use plume_core::{
    AccountId, AliasId, AppSettings, DomainTrustLevel, DomainTrustPolicy, MailLabel, MailRule,
    MessageId, OfflineMutationItem, OfflineQueueSnapshot, PrivacyShieldStats, ReplyTemplate,
    RuleApplyMessageResult, RulePreviewResult, RuleRunResult, SavedSearch, SenderPreference,
    SenderProfile, SmartFolderCounts, StorageBreakdown, SubscriptionSenderSummary, TempAlias,
    TempMessage, VacuumResult,
};

impl Store {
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

    pub async fn purge_expired_ai_cache(
        &self,
        now_ts: i64,
        short_ttl_secs: i64,
        default_ttl_secs: i64,
    ) -> StoreResult<usize> {
        self.exec(move |conn| {
            ops::purge_expired_ai_cache(conn, now_ts, short_ttl_secs, default_ttl_secs)
        })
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

    pub async fn merge_labels(
        &self,
        source_label_ids: Vec<String>,
        target_label_id: String,
        delete_sources: bool,
        now_ts: i64,
    ) -> StoreResult<(usize, usize, MailLabel, Vec<MailLabel>)> {
        self.exec(move |conn| {
            ops::merge_labels(
                conn,
                &source_label_ids,
                &target_label_id,
                delete_sources,
                now_ts,
            )
        })
        .await
    }

    pub async fn reorder_labels(
        &self,
        label_ids: Vec<String>,
        now_ts: i64,
    ) -> StoreResult<Vec<MailLabel>> {
        self.exec(move |conn| ops::reorder_labels(conn, &label_ids, now_ts))
            .await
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
