#![forbid(unsafe_code)]

use crate::DaemonState;
use plume_core::{
    AccountId, EmailAddress, MessageId, OutOfOfficeEvalInput, SendRequest,
    evaluate_ooo_eligibility, render_ooo_reply,
};
use std::sync::Arc;

pub(super) struct OooDispatchInput<'a> {
    pub account_id: &'a AccountId,
    pub account_email: &'a str,
    pub msg_id: &'a MessageId,
    pub sender_addr: &'a str,
    pub subject: &'a str,
    pub message_id_header: Option<&'a str>,
    pub references: &'a [String],
    pub is_automated: bool,
    pub list_unsubscribe_url: Option<&'a str>,
    pub list_unsubscribe_mailto: Option<&'a str>,
}

/// Evaluates an incoming inbox message against the account's Out-of-Office config and,
/// if eligible, records cooldown *before* enqueueing an idempotent immediate outbox reply.
/// Returns `true` when an auto-reply was enqueued; never fails folder sync.
pub(super) async fn maybe_dispatch_ooo_reply(
    state: &Arc<DaemonState>,
    input: OooDispatchInput<'_>,
) -> bool {
    let cfg = match state.store.get_ooo_config(input.account_id.clone()).await {
        Ok(cfg) => cfg,
        Err(err) => {
            tracing::warn!(
                account = %input.account_id,
                message_id = %input.msg_id,
                error = %err,
                "failed to load out-of-office config during sync"
            );
            return false;
        }
    };
    if !cfg.enabled {
        return false;
    }

    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let last_replied_ts = match state
        .store
        .get_ooo_reply_ts(input.account_id.clone(), input.sender_addr.to_owned())
        .await
    {
        Ok(ts) => ts,
        Err(err) => {
            tracing::warn!(
                account = %input.account_id,
                message_id = %input.msg_id,
                error = %err,
                "failed to check out-of-office cooldown during sync"
            );
            return false;
        }
    };

    let is_known_sender = if cfg.only_known_senders {
        match state
            .store
            .is_ooo_known_sender(input.sender_addr.to_owned())
            .await
        {
            Ok(known) => known,
            Err(err) => {
                tracing::warn!(
                    account = %input.account_id,
                    message_id = %input.msg_id,
                    error = %err,
                    "failed to resolve known-sender state for out-of-office"
                );
                return false;
            }
        }
    } else {
        false
    };

    let eval_input = OutOfOfficeEvalInput {
        account_email: input.account_email,
        sender_addr: input.sender_addr,
        is_automated: input.is_automated,
        list_unsubscribe_url: input.list_unsubscribe_url,
        list_unsubscribe_mailto: input.list_unsubscribe_mailto,
        is_known_sender,
        last_replied_ts,
        now_ts,
    };

    if !evaluate_ooo_eligibility(&cfg, &eval_input).is_eligible() {
        return false;
    }

    // Lock cooldown window atomically *before* enqueueing outbox so retries or
    // concurrent folder syncs cannot trigger duplicate auto-reply storms.
    if let Err(err) = state
        .store
        .record_ooo_reply(
            input.account_id.clone(),
            input.sender_addr.to_owned(),
            now_ts,
        )
        .await
    {
        tracing::warn!(
            account = %input.account_id,
            message_id = %input.msg_id,
            sender = %input.sender_addr,
            error = %err,
            "failed to lock out-of-office cooldown; skipping auto-reply enqueue"
        );
        return false;
    }

    let reply = render_ooo_reply(&cfg, input.subject);
    let mut references = input.references.to_vec();
    if let Some(mid) = input
        .message_id_header
        .map(str::trim)
        .filter(|s| !s.is_empty())
        && !references.iter().any(|r| r == mid)
    {
        references.push(mid.to_owned());
    }

    let send_req = SendRequest {
        account_id: input.account_id.clone(),
        idempotency_key: format!("ooo:{}:{}", input.account_id.0, input.msg_id.0),
        to: vec![EmailAddress::new(None, input.sender_addr)],
        cc: Vec::new(),
        bcc: Vec::new(),
        subject: reply.subject,
        text_body: reply.body,
        html_body: None,
        in_reply_to: input
            .message_id_header
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(ToOwned::to_owned),
        references,
        attachments: Vec::new(),
        undo_window_secs: Some(0),
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: Some(reply.auto_submitted),
    };

    if let Err(err) = state.store.enqueue_outbox(send_req, now_ts, 0).await {
        tracing::warn!(
            account = %input.account_id,
            message_id = %input.msg_id,
            sender = %input.sender_addr,
            error = %err,
            "failed to enqueue out-of-office auto-reply"
        );
        return false;
    }

    tracing::info!(
        account = %input.account_id,
        message_id = %input.msg_id,
        sender = %input.sender_addr,
        "enqueued out-of-office auto-reply"
    );
    true
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{DaemonConfig, ServeMode};
    use plume_core::{
        AccountColor, AccountConfig, AccountProtocol, OutOfOfficeConfig, OutboxStatus, Vault,
    };
    use plume_store::Store;
    use std::collections::{HashMap, HashSet};
    use std::path::PathBuf;
    use std::time::Instant;
    use tokio::sync::{Mutex, broadcast, watch};

    async fn build_live_test_state() -> (Arc<DaemonState>, AccountId, PathBuf) {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ooo-dispatch-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open_in_memory().unwrap();
        let acct_id = AccountId::new("work");
        store
            .upsert_account(AccountConfig {
                id: acct_id.clone(),
                display_name: "Work".to_owned(),
                email: EmailAddress::new(Some("Alex".to_owned()), "alex@studio.dev"),
                color: AccountColor::Blue,
                protocol: AccountProtocol::ImapSmtp,
                imap: None,
                smtp: None,
                oauth: None,
                proxy: None,
                signature: None,
                enabled: true,
                sync_on_start: true,
                jmap_session_url: None,
                secret: None,
            })
            .await
            .unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
        let (shutdown_tx, _) = watch::channel(false);
        let (sync_config_tx, _) = watch::channel(0u64);
        let state = Arc::new(DaemonState {
            config: DaemonConfig {
                home_dir: dir.clone(),
                mode: ServeMode::Socket,
                socket_path: None,
                http_listen: None,
                api_token: None,
                webhook_secret: None,
                demo_mode: false,
            },
            store,
            vault,
            uploads_dir,
            events_tx,
            shutdown_tx,
            sync_config_tx,
            active_account_syncs: Mutex::new(HashSet::new()),
            started_at: Instant::now(),
            api_token: None,
            webhook_secret: None,
            oauth_sessions: Mutex::new(HashMap::new()),
            active_ai_streams: Mutex::new(HashMap::new()),
            label_sync_locks: std::sync::Mutex::new(HashMap::new()),
            offline_queue_lock: Mutex::new(()),
            sync_health: std::sync::Mutex::new(HashMap::new()),
        });
        (state, acct_id, dir)
    }

    async fn enable_ooo(state: &Arc<DaemonState>, acct_id: &AccountId) {
        let now = time::OffsetDateTime::now_utc().unix_timestamp();
        state
            .store
            .set_ooo_config(OutOfOfficeConfig {
                account_id: acct_id.as_str().to_owned(),
                enabled: true,
                start_ts: Some(now - 3600),
                end_ts: Some(now + 86_400),
                subject_prefix: "Out of Office:".to_owned(),
                body_template: "On vacation until Monday.".to_owned(),
                only_known_senders: false,
                reply_once_per_sender_days: 7,
                excluded_domains: Vec::new(),
                updated_at_ts: 0,
            })
            .await
            .unwrap();
    }

    #[tokio::test]
    async fn eligible_message_enqueues_idempotent_reply_and_respects_cooldown() {
        let (state, acct_id, dir) = build_live_test_state().await;
        enable_ooo(&state, &acct_id).await;

        let msg1 = MessageId::new("work:INBOX:101");
        let sent1 = maybe_dispatch_ooo_reply(
            &state,
            OooDispatchInput {
                account_id: &acct_id,
                account_email: "alex@studio.dev",
                msg_id: &msg1,
                sender_addr: "alice@partner.io",
                subject: "Q4 Planning",
                message_id_header: Some("<m101@partner.io>"),
                references: &["<root@partner.io>".to_owned()],
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
            },
        )
        .await;
        assert!(sent1);

        let items = state.store.list_outbox(false).await.unwrap();
        assert_eq!(items.len(), 1);
        assert_eq!(items[0].idempotency_key, "ooo:work:work:INBOX:101");
        assert_eq!(items[0].status, OutboxStatus::Queued);
        assert_eq!(items[0].subject, "Out of Office: Q4 Planning");

        // Cooldown is persisted and blocks a second message from the same sender
        let msg2 = MessageId::new("work:INBOX:102");
        let sent2 = maybe_dispatch_ooo_reply(
            &state,
            OooDispatchInput {
                account_id: &acct_id,
                account_email: "alex@studio.dev",
                msg_id: &msg2,
                sender_addr: "ALICE@partner.io",
                subject: "Follow up",
                message_id_header: Some("<m102@partner.io>"),
                references: &[],
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
            },
        )
        .await;
        assert!(!sent2);
        assert_eq!(state.store.list_outbox(false).await.unwrap().len(), 1);

        // Clearing cooldown then re-dispatching the exact same msg_id stays idempotent
        state
            .store
            .clear_ooo_reply_log(acct_id.clone(), Some("alice@partner.io".to_owned()))
            .await
            .unwrap();
        let sent_retry = maybe_dispatch_ooo_reply(
            &state,
            OooDispatchInput {
                account_id: &acct_id,
                account_email: "alex@studio.dev",
                msg_id: &msg1,
                sender_addr: "alice@partner.io",
                subject: "Q4 Planning",
                message_id_header: Some("<m101@partner.io>"),
                references: &["<root@partner.io>".to_owned()],
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
            },
        )
        .await;
        assert!(sent_retry);
        let after_retry = state.store.list_outbox(false).await.unwrap();
        assert_eq!(after_retry.len(), 1);
        assert_eq!(after_retry[0].id, items[0].id);

        // Claim outbox payload and verify RFC 3834 auto_submitted & threading headers
        let now = time::OffsetDateTime::now_utc().unix_timestamp();
        let (_, req) = state
            .store
            .claim_next_queued_outbox(now)
            .await
            .unwrap()
            .expect("queued outbox item");
        assert_eq!(req.auto_submitted.as_deref(), Some("auto-replied"));
        assert_eq!(req.in_reply_to.as_deref(), Some("<m101@partner.io>"));
        assert_eq!(
            req.references,
            vec![
                "<root@partner.io>".to_owned(),
                "<m101@partner.io>".to_owned()
            ]
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn skips_automated_self_and_list_unsubscribe_messages() {
        let (state, acct_id, dir) = build_live_test_state().await;
        enable_ooo(&state, &acct_id).await;

        let cases = [
            ("auto-flag", "bob@acme.io", true, None),
            (
                "unsub",
                "news@acme.io",
                false,
                Some("https://acme.io/unsub"),
            ),
            ("self", "alex@studio.dev", false, None),
            ("noreply", "no-reply@github.com", false, None),
        ];

        for (suffix, sender, is_automated, unsub) in cases {
            let msg_id = MessageId::new(format!("work:INBOX:{suffix}"));
            let sent = maybe_dispatch_ooo_reply(
                &state,
                OooDispatchInput {
                    account_id: &acct_id,
                    account_email: "alex@studio.dev",
                    msg_id: &msg_id,
                    sender_addr: sender,
                    subject: "Hello",
                    message_id_header: None,
                    references: &[],
                    is_automated,
                    list_unsubscribe_url: unsub,
                    list_unsubscribe_mailto: None,
                },
            )
            .await;
            assert!(!sent, "expected case '{suffix}' to be skipped");
        }

        assert!(state.store.list_outbox(false).await.unwrap().is_empty());
        assert!(
            state
                .store
                .list_ooo_reply_log(acct_id, 10)
                .await
                .unwrap()
                .is_empty()
        );

        let _ = std::fs::remove_dir_all(&dir);
    }
}
