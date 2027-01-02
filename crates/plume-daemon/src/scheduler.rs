use crate::{DaemonState, attachments, rpc};
use plume_core::{
    AccountProtocol, AttachmentMeta, MailSender, MessageFlagsUpdate, OfflineMutationItem,
    OfflineMutationPayload, OutboxStatus,
};
use plume_gmail::GmailBackend;
use plume_graph::GraphBackend;
use plume_jmap::JmapBackend;
use plume_protocol::DaemonEvent;
use plume_smtp::SmtpSender;
use std::sync::Arc;
use tokio::time::{Duration, interval};

fn create_skip_interval(period: Duration) -> tokio::time::Interval {
    let mut tick = interval(period);
    tick.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);
    tick
}

pub(crate) fn create_scheduler_intervals() -> (tokio::time::Interval, tokio::time::Interval) {
    (
        create_skip_interval(Duration::from_secs(1)),
        create_skip_interval(Duration::from_secs(15)),
    )
}

pub(crate) const RETENTION_SWEEP_TICK_SECS: u64 = 1800;
pub(crate) const RETENTION_MIN_INTERVAL_SECS: i64 = 21_600;

pub fn spawn_scheduler(state: Arc<DaemonState>) {
    let mut shutdown_rx = state.shutdown_tx.subscribe();
    tokio::spawn(async move {
        let (mut fast_tick, mut slow_tick) = create_scheduler_intervals();
        let mut retention_tick =
            create_skip_interval(Duration::from_secs(RETENTION_SWEEP_TICK_SECS));
        loop {
            tokio::select! {
                _ = shutdown_rx.changed() => {
                    if *shutdown_rx.borrow() {
                        break;
                    }
                }
                _ = fast_tick.tick() => {
                    process_outbox_tick(&state).await;
                }
                _ = slow_tick.tick() => {
                    process_maintenance_tick(&state).await;
                }
                _ = retention_tick.tick() => {
                    process_retention_sweep_tick(&state).await;
                }
            }
        }
    });
}

pub(crate) async fn process_retention_sweep_tick(state: &Arc<DaemonState>) -> u64 {
    if state.config.demo_mode {
        return 0;
    }
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let results = match state
        .store
        .execute_due_retention_policies(now, RETENTION_MIN_INTERVAL_SECS)
        .await
    {
        Ok(res) => res,
        Err(err) => {
            tracing::warn!(error = %err, "failed to execute due retention policies");
            return 0;
        }
    };
    let total_affected: u64 = results.iter().map(|r| r.affected_count).sum();
    if total_affected > 0 {
        tracing::info!(
            policies_run = results.len(),
            total_affected,
            "background inbox retention sweep completed"
        );
        rpc::emit_counts(state).await;
    }
    total_affected
}

pub(crate) async fn process_outbox_tick(state: &Arc<DaemonState>) {
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    if let Ok(promoted) = state.store.promote_due_outbox(now).await {
        for item in promoted {
            let _ = state.events_tx.send(DaemonEvent::OutboxUpdated { item });
        }
    }

    while let Ok(Some((item, req))) = state.store.claim_next_queued_outbox(now).await {
        let _ = state
            .events_tx
            .send(DaemonEvent::OutboxUpdated { item: item.clone() });

        if state.config.demo_mode {
            // In demo mode simulate clean 2-phase delivery without touching external SMTP,
            // while recording the local Sent copy (including optional follow_up_at_ts).
            let _ = state
                .store
                .update_outbox_status(item.id.clone(), OutboxStatus::Sent, None, now)
                .await;
            record_local_sent_copy(state, &item.id.0, &req, now, req.text_body.len() as u64).await;
            if let Ok(done) = state
                .store
                .update_outbox_status(item.id.clone(), OutboxStatus::ArchivedInSent, None, now)
                .await
            {
                let _ = state
                    .events_tx
                    .send(DaemonEvent::OutboxUpdated { item: done });
            }
            if let Ok(cleared_ids) = state
                .store
                .clear_needs_reply_for_reply(
                    req.account_id.clone(),
                    req.in_reply_to.clone(),
                    req.references.clone(),
                )
                .await
            {
                for mid in cleared_ids {
                    let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                        message_id: mid,
                        account_id: req.account_id.clone(),
                    });
                }
            }
            cleanup_attachments(&state.uploads_dir, &req.attachments);
            rpc::emit_counts(state).await;
            continue;
        }

        let send_res = deliver_real_outbox(state, &req).await;
        match send_res {
            Ok(raw_bytes) => {
                let _ = state
                    .store
                    .update_outbox_status(item.id.clone(), OutboxStatus::Sent, None, now)
                    .await;
                // Stage 2: archive into \Sent (failures here NEVER re-send SMTP!)
                if let Ok(cfg) = state.store.get_account_config(req.account_id.clone()).await {
                    let is_gmail_smtp = cfg
                        .smtp
                        .as_ref()
                        .is_some_and(|s| s.host.to_ascii_lowercase().contains("gmail.com"));
                    if !raw_bytes.is_empty()
                        && !is_gmail_smtp
                        && let Ok(secret) = rpc::resolve_account_secret(state, &cfg).await
                        && let Ok(backend) = rpc::build_backend(&cfg, secret)
                    {
                        let _ = backend.append_sent(&raw_bytes).await;
                    }
                }
                record_local_sent_copy(state, &item.id.0, &req, now, raw_bytes.len() as u64).await;
                if let Ok(done) = state
                    .store
                    .update_outbox_status(item.id.clone(), OutboxStatus::ArchivedInSent, None, now)
                    .await
                {
                    let _ = state
                        .events_tx
                        .send(DaemonEvent::OutboxUpdated { item: done });
                }
                if let Ok(cleared_ids) = state
                    .store
                    .clear_needs_reply_for_reply(
                        req.account_id.clone(),
                        req.in_reply_to.clone(),
                        req.references.clone(),
                    )
                    .await
                {
                    for mid in cleared_ids {
                        let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                            message_id: mid,
                            account_id: req.account_id.clone(),
                        });
                    }
                }
                cleanup_attachments(&state.uploads_dir, &req.attachments);
            }
            Err(err) => {
                if let Ok(failed) = state
                    .store
                    .update_outbox_status(item.id.clone(), OutboxStatus::Failed, Some(err), now)
                    .await
                {
                    let _ = state
                        .events_tx
                        .send(DaemonEvent::OutboxUpdated { item: failed });
                }
            }
        }
        rpc::emit_counts(state).await;
    }
}

async fn record_local_sent_copy(
    state: &Arc<DaemonState>,
    outbox_id: &str,
    req: &plume_core::SendRequest,
    now: i64,
    raw_size: u64,
) {
    let Ok(cfg) = state.store.get_account_config(req.account_id.clone()).await else {
        return;
    };
    let folders = state
        .store
        .list_folders(Some(req.account_id.clone()))
        .await
        .unwrap_or_default();
    let sent_folder = rpc::resolve_special_folder(&folders, plume_core::SpecialUse::Sent);
    let uid = plume_core::MessageUid((now & 0x7fff_ffff) as u32);
    let msg_id =
        plume_core::MessageId::new(format!("{}:{}:{}", req.account_id, sent_folder, uid.0));
    let sent_attachments: Vec<AttachmentMeta> = req
        .attachments
        .iter()
        .enumerate()
        .map(|(idx, att)| {
            let size_bytes = std::fs::metadata(&att.path).map(|m| m.len()).unwrap_or(0);
            AttachmentMeta {
                part_id: idx.to_string(),
                filename: att.filename.clone(),
                content_type: att.content_type.clone(),
                size_bytes,
                content_id: None,
                is_inline: false,
            }
        })
        .collect();
    if state
        .store
        .upsert_message(plume_store::UpsertMessageInput {
            id: msg_id.clone(),
            account_id: req.account_id.clone(),
            folder_path: sent_folder,
            uid,
            message_id_header: Some(format!("<sent-{outbox_id}@plume.local>")),
            thread_id: req.in_reply_to.clone().unwrap_or_else(|| msg_id.0.clone()),
            in_reply_to: req.in_reply_to.clone(),
            references: req.references.clone(),
            subject: req.subject.clone(),
            from_name: cfg.email.name.clone(),
            from_addr: cfg.email.address.clone(),
            to: req.to.clone(),
            cc: req.cc.clone(),
            date_ts: now,
            snippet: req.text_body.chars().take(160).collect(),
            text_body: req.text_body.clone(),
            html_body: req.html_body.clone(),
            attachments: sent_attachments,
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: req.follow_up_after_secs.map(|s| now + s as i64),
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size,
        })
        .await
        .is_ok()
    {
        let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
            message_id: msg_id,
            account_id: req.account_id.clone(),
        });
    }
}

async fn deliver_real_outbox(
    state: &Arc<DaemonState>,
    req: &plume_core::SendRequest,
) -> Result<Vec<u8>, String> {
    let cfg = state
        .store
        .get_account_config(req.account_id.clone())
        .await
        .map_err(|e| e.to_string())?;
    let secret = rpc::resolve_account_secret(state, &cfg).await?;

    let sender: Box<dyn MailSender> = match cfg.protocol {
        AccountProtocol::ImapSmtp => Box::new(SmtpSender::new(cfg, secret)),
        AccountProtocol::GmailApi => {
            Box::new(GmailBackend::new(cfg, secret).map_err(|e| e.to_string())?)
        }
        AccountProtocol::MicrosoftGraph => {
            Box::new(GraphBackend::new(cfg, secret).map_err(|e| e.to_string())?)
        }
        AccountProtocol::Jmap => {
            Box::new(JmapBackend::new(cfg, secret).map_err(|e| e.to_string())?)
        }
    };
    sender.send_message(req).await.map_err(|e| e.to_string())
}

pub(crate) async fn process_maintenance_tick(state: &Arc<DaemonState>) {
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    if let Ok(woke) = state.store.wake_expired_snoozes(now).await
        && !woke.is_empty()
    {
        for (message_id, account_id, subject) in woke {
            let _ = state.events_tx.send(DaemonEvent::SnoozeExpired {
                message_id,
                account_id,
                subject: Some(subject),
            });
        }
        rpc::emit_counts(state).await;
    }

    if let Ok(due) = state.store.pop_due_follow_ups(now).await
        && !due.is_empty()
    {
        for (message_id, account_id, subject) in due {
            let _ = state.events_tx.send(DaemonEvent::FollowUpDue {
                message_id,
                account_id,
                subject,
            });
        }
        rpc::emit_counts(state).await;
    }

    if let Ok(purged) = state.store.purge_expired_temp_aliases(now).await
        && purged > 0
    {
        rpc::emit_counts(state).await;
    }

    maybe_purge_expired_ai_cache(state, now).await;

    process_recurring_tick(state).await;

    process_offline_queue_tick(state).await;

    gc_orphan_uploads(state).await;

    crate::ai_autopilot::process_autopilot_tick(state).await;
}

const AI_CACHE_SWEEP_INTERVAL_SECS: i64 = 3600;
const AI_CACHE_SHORT_TTL_SECS: i64 = 24 * 3600;
const AI_CACHE_DEFAULT_TTL_SECS: i64 = 14 * 24 * 3600;
static LAST_AI_CACHE_SWEEP_TS: std::sync::atomic::AtomicI64 =
    std::sync::atomic::AtomicI64::new(0);

pub(crate) async fn maybe_purge_expired_ai_cache(state: &Arc<DaemonState>, now: i64) -> usize {
    if state.config.demo_mode {
        return 0;
    }
    let last = LAST_AI_CACHE_SWEEP_TS.load(std::sync::atomic::Ordering::Relaxed);
    if now.saturating_sub(last) < AI_CACHE_SWEEP_INTERVAL_SECS {
        return 0;
    }
    if LAST_AI_CACHE_SWEEP_TS
        .compare_exchange(
            last,
            now,
            std::sync::atomic::Ordering::SeqCst,
            std::sync::atomic::Ordering::Relaxed,
        )
        .is_err()
    {
        return 0;
    }
    match state
        .store
        .purge_expired_ai_cache(now, AI_CACHE_SHORT_TTL_SECS, AI_CACHE_DEFAULT_TTL_SECS)
        .await
    {
        Ok(purged) => {
            if purged > 0 {
                tracing::debug!(purged, "purged expired ai_cache entries");
            }
            purged
        }
        Err(err) => {
            tracing::warn!(error = %err, "failed to purge expired ai_cache entries");
            0
        }
    }
}

pub(crate) async fn process_recurring_tick(state: &Arc<DaemonState>) -> usize {
    if state.config.demo_mode {
        return 0;
    }
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let due = match state.store.claim_due_recurring_schedules(now, 25).await {
        Ok(items) => items,
        Err(err) => {
            tracing::warn!(error = %err, "failed to claim due recurring schedules");
            return 0;
        }
    };
    if due.is_empty() {
        return 0;
    }

    let mut enqueued = 0usize;
    for (sched, scheduled_for_ts) in due {
        let idempotency_key =
            plume_core::build_occurrence_idempotency_key(&sched.id, scheduled_for_ts);
        let req = plume_core::SendRequest {
            account_id: sched.account_id.clone(),
            idempotency_key,
            to: sched.to.clone(),
            cc: sched.cc.clone(),
            bcc: sched.bcc.clone(),
            subject: sched.subject.clone(),
            text_body: sched.text_body.clone(),
            html_body: None,
            in_reply_to: None,
            references: Vec::new(),
            attachments: Vec::new(),
            undo_window_secs: Some(0),
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
            auto_submitted: None,
        };
        match state.store.enqueue_outbox(req, now, 0).await {
            Ok(item) => {
                if let Err(err) = state
                    .store
                    .record_recurring_run(
                        sched.id.clone(),
                        scheduled_for_ts,
                        Some(item.id.0.clone()),
                        plume_core::RecurringRunStatus::Enqueued,
                        now,
                    )
                    .await
                {
                    tracing::warn!(
                        schedule_id = %sched.id,
                        outbox_id = %item.id.0,
                        error = %err,
                        "failed to record enqueued recurring run"
                    );
                }
                let _ = state.events_tx.send(DaemonEvent::OutboxUpdated { item });
                enqueued += 1;
            }
            Err(err) => {
                tracing::warn!(
                    schedule_id = %sched.id,
                    error = %err,
                    "failed to enqueue recurring schedule occurrence"
                );
                if let Err(run_err) = state
                    .store
                    .record_recurring_run(
                        sched.id.clone(),
                        scheduled_for_ts,
                        None,
                        plume_core::RecurringRunStatus::Skipped,
                        now,
                    )
                    .await
                {
                    tracing::warn!(
                        schedule_id = %sched.id,
                        error = %run_err,
                        "failed to record skipped recurring run"
                    );
                }
            }
        }
    }
    enqueued
}

const OFFLINE_MUTATION_RETRY_LEASE_SECS: i64 = 300;

pub(crate) async fn process_offline_queue_tick(state: &Arc<DaemonState>) -> usize {
    if state.config.demo_mode {
        return 0;
    }
    let Ok(_queue_guard) = state.offline_queue_lock.try_lock() else {
        return 0;
    };

    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let stale_cutoff = now.saturating_sub(OFFLINE_MUTATION_RETRY_LEASE_SECS);
    match state
        .store
        .requeue_stale_retrying_mutations(Some(stale_cutoff), now)
        .await
    {
        Ok(recovered) if recovered > 0 => {
            tracing::warn!(
                recovered,
                lease_secs = OFFLINE_MUTATION_RETRY_LEASE_SECS,
                "requeued stale retrying offline mutations after lease expiry"
            );
        }
        Ok(_) => {}
        Err(err) => {
            tracing::warn!(
                error = %err,
                "failed to requeue stale retrying offline mutations"
            );
        }
    }

    let due = match state.store.list_due_offline_mutations(now, 20).await {
        Ok(items) => items,
        Err(err) => {
            tracing::warn!(error = %err, "failed to list due offline mutations");
            return 0;
        }
    };
    if due.is_empty() {
        return 0;
    }

    let mut processed = 0usize;
    for item in due {
        let step_now = time::OffsetDateTime::now_utc().unix_timestamp();
        let claimed = match state
            .store
            .mark_offline_mutation_retrying(item.id.clone(), step_now)
            .await
        {
            Ok(Some(claimed)) => claimed,
            Ok(None) => continue,
            Err(err) => {
                tracing::warn!(
                    mutation_id = %item.id,
                    error = %err,
                    "failed to claim offline mutation for replay"
                );
                continue;
            }
        };

        let expected_ts = Some(claimed.updated_at_ts);
        match replay_offline_mutation(state, &claimed).await {
            Ok(()) => {
                match state
                    .store
                    .complete_offline_mutation(claimed.id.clone(), expected_ts)
                    .await
                {
                    Ok(true) => {
                        tracing::info!(
                            mutation_id = %claimed.id,
                            account_id = %claimed.account_id,
                            kind = %claimed.kind.as_str(),
                            "replayed queued offline mutation"
                        );
                    }
                    Ok(false) => {
                        tracing::info!(
                            mutation_id = %claimed.id,
                            account_id = %claimed.account_id,
                            kind = %claimed.kind.as_str(),
                            "offline mutation coalesced during replay; keeping updated row pending"
                        );
                    }
                    Err(err) => {
                        tracing::warn!(
                            mutation_id = %claimed.id,
                            error = %err,
                            "failed to mark replayed offline mutation complete"
                        );
                    }
                }
            }
            Err(err) => {
                let fail_now = time::OffsetDateTime::now_utc().unix_timestamp();
                if let Err(store_err) = state
                    .store
                    .reschedule_offline_mutation(
                        claimed.id.clone(),
                        err.clone(),
                        fail_now,
                        expected_ts,
                    )
                    .await
                {
                    tracing::warn!(
                        mutation_id = %claimed.id,
                        error = %store_err,
                        "failed to reschedule offline mutation after replay error"
                    );
                }
                tracing::warn!(
                    mutation_id = %claimed.id,
                    account_id = %claimed.account_id,
                    kind = %claimed.kind.as_str(),
                    error = %err,
                    "offline mutation replay failed; rescheduled"
                );
            }
        }
        processed += 1;
    }

    if processed > 0 {
        rpc::emit_offline_queue_updated(state).await;
    }
    processed
}

pub(crate) async fn replay_offline_mutation(
    state: &Arc<DaemonState>,
    item: &OfflineMutationItem,
) -> Result<(), String> {
    let cfg = state
        .store
        .get_account_config(item.account_id.clone())
        .await
        .map_err(|e| e.to_string())?;
    let secret = rpc::resolve_account_secret(state, &cfg).await?;
    let backend = rpc::build_backend(&cfg, secret).map_err(|e| e.to_string())?;

    let res = match &item.payload {
        OfflineMutationPayload::SetFlags { read, starred } => {
            backend
                .set_flags(
                    &item.folder_path,
                    item.uid,
                    MessageFlagsUpdate {
                        read: *read,
                        starred: *starred,
                        needs_reply: None,
                        pinned: None,
                    },
                )
                .await
        }
        OfflineMutationPayload::MoveMessage { to_folder } => {
            backend
                .move_message(&item.folder_path, to_folder, item.uid)
                .await
        }
        OfflineMutationPayload::DeleteMessage => {
            backend.delete_message(&item.folder_path, item.uid).await
        }
        OfflineMutationPayload::SetLabels {
            message_id_header,
            added,
            removed,
        } => {
            if added.is_empty() && removed.is_empty() {
                Ok(())
            } else {
                backend
                    .sync_message_labels(
                        &item.folder_path,
                        item.uid,
                        message_id_header.as_deref(),
                        added,
                        removed,
                    )
                    .await
            }
        }
    };

    backend.close().await;
    res.map_err(|e| e.to_string())
}

pub(crate) async fn gc_orphan_uploads(state: &Arc<DaemonState>) {
    // Fail safe: if we cannot query pending outbox attachment refs, skip GC so scheduled
    // attachments are never deleted prematurely.
    let Ok(pending_upload_ids) = state.store.list_pending_outbox_upload_ids().await else {
        return;
    };

    // Orphan temp attachment upload GC (> 24h)
    if let Ok(entries) = std::fs::read_dir(&state.uploads_dir) {
        for entry in entries.flatten() {
            if let Some(name) = entry.file_name().to_str()
                && pending_upload_ids.contains(name)
            {
                continue;
            }
            if let Ok(meta) = entry.metadata()
                && let Ok(modified) = meta.modified()
                && let Ok(age) = modified.elapsed()
                && age > Duration::from_secs(86_400)
            {
                let _ = std::fs::remove_file(entry.path());
            }
        }
    }
}

fn cleanup_attachments(uploads_dir: &std::path::Path, atts: &[plume_core::OutboxAttachmentRef]) {
    for att in atts {
        let _ = attachments::delete_uploaded_attachment(uploads_dir, &att.upload_id);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tokio::time::MissedTickBehavior;

    #[tokio::test]
    async fn scheduler_intervals_skip_missed_ticks_after_sleep() {
        let (fast_tick, slow_tick) = create_scheduler_intervals();
        assert_eq!(fast_tick.period(), Duration::from_secs(1));
        assert_eq!(slow_tick.period(), Duration::from_secs(15));
        assert_eq!(fast_tick.missed_tick_behavior(), MissedTickBehavior::Skip);
        assert_eq!(slow_tick.missed_tick_behavior(), MissedTickBehavior::Skip);

        let mut short_tick = create_skip_interval(Duration::from_millis(50));
        short_tick.tick().await;

        // Block the thread across multiple periods to simulate OS sleep/stall.
        std::thread::sleep(Duration::from_millis(120));

        // First tick after wake returns immediately, and missed intermediate ticks are skipped.
        short_tick.tick().await;
        assert!(
            tokio::time::timeout(Duration::from_millis(15), short_tick.tick())
                .await
                .is_err(),
            "skip interval must not burst missed ticks after sleep"
        );
    }
}
