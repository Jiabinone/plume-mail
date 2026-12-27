use crate::{DaemonState, rpc};
use plume_core::{AccountProtocol, MailSender, OutboxStatus, SecretValue};
use plume_gmail::GmailBackend;
use plume_graph::GraphBackend;
use plume_jmap::JmapBackend;
use plume_protocol::DaemonEvent;
use plume_smtp::SmtpSender;
use std::sync::Arc;
use tokio::time::{Duration, interval};

pub fn spawn_scheduler(state: Arc<DaemonState>) {
    let mut shutdown_rx = state.shutdown_tx.subscribe();
    tokio::spawn(async move {
        let mut fast_tick = interval(Duration::from_secs(1));
        let mut slow_tick = interval(Duration::from_secs(15));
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
            }
        }
    });
}

async fn process_outbox_tick(state: &Arc<DaemonState>) {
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
            // In demo mode simulate clean 2-phase delivery without touching external SMTP.
            let _ = state
                .store
                .update_outbox_status(item.id.clone(), OutboxStatus::Sent, None, now)
                .await;
            if let Ok(done) = state
                .store
                .update_outbox_status(item.id.clone(), OutboxStatus::ArchivedInSent, None, now)
                .await
            {
                let _ = state
                    .events_tx
                    .send(DaemonEvent::OutboxUpdated { item: done });
            }
            cleanup_attachments(&req.attachments);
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
                if !raw_bytes.is_empty()
                    && let Ok(cfg) = state.store.get_account_config(req.account_id.clone()).await
                    && let Some(src) = &cfg.secret
                    && let Ok(secret) = state.vault.resolve(src)
                    && let Ok(backend) = rpc::build_backend(&cfg, secret)
                {
                    let _ = backend.append_sent(&raw_bytes).await;
                }
                if let Ok(done) = state
                    .store
                    .update_outbox_status(item.id.clone(), OutboxStatus::ArchivedInSent, None, now)
                    .await
                {
                    let _ = state
                        .events_tx
                        .send(DaemonEvent::OutboxUpdated { item: done });
                }
                cleanup_attachments(&req.attachments);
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

async fn deliver_real_outbox(
    state: &Arc<DaemonState>,
    req: &plume_core::SendRequest,
) -> Result<Vec<u8>, String> {
    let cfg = state
        .store
        .get_account_config(req.account_id.clone())
        .await
        .map_err(|e| e.to_string())?;
    let secret = cfg
        .secret
        .as_ref()
        .map(|s| state.vault.resolve(s))
        .transpose()
        .map_err(|e| e.to_string())?
        .unwrap_or_else(|| SecretValue::new(""));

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

async fn process_maintenance_tick(state: &Arc<DaemonState>) {
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    if let Ok(woke) = state.store.wake_expired_snoozes(now).await
        && !woke.is_empty()
    {
        for (message_id, account_id) in woke {
            let _ = state.events_tx.send(DaemonEvent::SnoozeExpired {
                message_id,
                account_id,
            });
        }
        rpc::emit_counts(state).await;
    }

    if let Ok(due) = state.store.pop_due_follow_ups(now).await {
        for (message_id, account_id, subject) in due {
            let _ = state.events_tx.send(DaemonEvent::FollowUpDue {
                message_id,
                account_id,
                subject,
            });
        }
    }

    if let Ok(purged) = state.store.purge_expired_temp_aliases(now).await
        && purged > 0
    {
        rpc::emit_counts(state).await;
    }

    // Orphan temp attachment upload GC (> 24h)
    if let Ok(entries) = std::fs::read_dir(&state.uploads_dir) {
        for entry in entries.flatten() {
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

fn cleanup_attachments(atts: &[plume_core::OutboxAttachmentRef]) {
    for att in atts {
        let _ = std::fs::remove_file(&att.path);
    }
}
