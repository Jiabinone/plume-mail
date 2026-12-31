mod attachments;
mod clock;
mod drafts;
mod fixtures;
mod messages;
mod messages_extra;
mod messages_sent;

#[cfg(test)]
mod tests;

pub use attachments::{demo_attachment_bytes, seed_demo_attachment_cache};

use crate::AccountSyncHealthTelemetry;
use drafts::build_demo_draft_messages;
use fixtures::{
    seed_demo_ai_cache_if_empty, seed_demo_labels_if_empty, seed_demo_offline_queue_if_empty,
    seed_demo_reply_templates_if_empty, seed_demo_retention_policies_if_empty,
    seed_demo_rules_if_empty, seed_demo_saved_searches_if_empty,
    seed_demo_security_policies_and_stats_if_empty, seed_demo_vip_senders_if_empty,
};
use messages::build_primary_demo_messages;
use messages_extra::build_secondary_demo_messages;
use messages_sent::build_sent_demo_messages;
use plume_core::{
    AccountColor, AccountConfig, AccountId, AccountInfo, AccountProtocol, AccountSyncHealth,
    EmailAddress, FolderInfo, FolderPath, MessageFlagsUpdate, MessageId, SendRequest, SpecialUse,
    SyncHealthReport, SyncHealthState,
};
use plume_store::Store;
use std::collections::HashMap;

pub async fn seed_demo_data(store: &Store) -> Result<(), plume_store::StoreError> {
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    if !store.list_account_configs().await?.is_empty() {
        seed_demo_rules_if_empty(store, now).await?;
        seed_demo_vip_senders_if_empty(store, now).await?;
        seed_demo_saved_searches_if_empty(store, now).await?;
        seed_demo_reply_templates_if_empty(store, now).await?;
        seed_demo_labels_if_empty(store, now).await?;
        seed_demo_ai_cache_if_empty(store).await?;
        seed_demo_offline_queue_if_empty(store, now).await?;
        seed_demo_security_policies_and_stats_if_empty(store, now).await?;
        seed_demo_retention_policies_if_empty(store, now).await?;
        return Ok(());
    }

    let accounts = vec![
        AccountConfig {
            id: AccountId::new("gmail"),
            display_name: "Personal Gmail".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: Some("socks5h://127.0.0.1:7890".to_owned()),
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: Some("Best,\nJiabin".to_owned()),
        },
        AccountConfig {
            id: AccountId::new("work"),
            display_name: "Work AliMail".to_owned(),
            email: EmailAddress::new(Some("Jiabin Feng".to_owned()), "jiabin@studio.example.com"),
            color: AccountColor::Indigo,
            protocol: AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: Some(
                "Jiabin Feng\nProduct & Engineering · Plume Studio\njiabin@studio.example.com"
                    .to_owned(),
            ),
        },
        AccountConfig {
            id: AccountId::new("icloud"),
            display_name: "iCloud".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@icloud.com"),
            color: AccountColor::Teal,
            protocol: AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        },
    ];

    for acct in &accounts {
        store.upsert_account(acct.clone()).await?;
        store
            .set_account_state(
                acct.id.clone(),
                plume_core::AccountSyncState::Connected,
                Some(now),
                None,
            )
            .await?;
        let folders = vec![
            FolderInfo {
                account_id: acct.id.clone(),
                path: FolderPath::new("INBOX"),
                display_name: "Inbox".to_owned(),
                special_use: SpecialUse::Inbox,
                unread_count: 0,
                total_count: 0,
            },
            FolderInfo {
                account_id: acct.id.clone(),
                path: FolderPath::new("Sent"),
                display_name: "Sent".to_owned(),
                special_use: SpecialUse::Sent,
                unread_count: 0,
                total_count: 0,
            },
            FolderInfo {
                account_id: acct.id.clone(),
                path: FolderPath::new("Drafts"),
                display_name: "Drafts".to_owned(),
                special_use: SpecialUse::Drafts,
                unread_count: 0,
                total_count: 0,
            },
            FolderInfo {
                account_id: acct.id.clone(),
                path: FolderPath::new("Archive"),
                display_name: "Archive".to_owned(),
                special_use: SpecialUse::Archive,
                unread_count: 0,
                total_count: 0,
            },
            FolderInfo {
                account_id: acct.id.clone(),
                path: FolderPath::new("Trash"),
                display_name: "Trash".to_owned(),
                special_use: SpecialUse::Trash,
                unread_count: 0,
                total_count: 0,
            },
        ];
        store.upsert_folders(acct.id.clone(), folders).await?;
    }

    let mut demo_messages = build_primary_demo_messages(now);
    demo_messages.extend(build_secondary_demo_messages(now));
    demo_messages.extend(build_sent_demo_messages(now));
    demo_messages.extend(build_demo_draft_messages(now));

    for msg in demo_messages {
        store.upsert_message(msg).await?;
    }

    // Pin Lin Zhiyao's active design review thread so Demo Mode showcases Pinned + VIP seamlessly
    let _ = store
        .set_message_flags(
            MessageId::new("work:INBOX:201"),
            MessageFlagsUpdate {
                pinned: Some(true),
                ..Default::default()
            },
        )
        .await;

    // Seed a scheduled send in outbox
    let scheduled = SendRequest {
        account_id: AccountId::new("work"),
        idempotency_key: "demo-scheduled-001".to_owned(),
        to: vec![EmailAddress::new(
            Some("Team".to_owned()),
            "team@studio.example.com",
        )],
        cc: vec![],
        bcc: vec![],
        subject: "Monday Standup Agenda".to_owned(),
        text_body: "Good morning team! Here is our agenda for Monday.".to_owned(),
        html_body: None,
        in_reply_to: None,
        references: vec![],
        attachments: vec![],
        undo_window_secs: None,
        send_at_ts: Some(now + 28_800),
        follow_up_after_secs: None,
        draft_uid: None,
    };
    let _ = store.enqueue_outbox(scheduled, now, 5).await;

    // Seed a Temp Mail alias with an incoming verification email
    let alias = store
        .create_temp_alias(
            "signup-9f2a@temp.plume.local".to_owned(),
            "temp.plume.local".to_owned(),
            Some("Trial registration".to_owned()),
            now + 3600,
            now - 300,
        )
        .await?;
    let _ = store
        .insert_temp_message(
            alias.address,
            "verify@demo-saas.dev".to_owned(),
            "Your trial verification code".to_owned(),
            "Welcome! Your verification code is 619402. Expires in 10 minutes.".to_owned(),
            None,
            Some("619402".to_owned()),
            now - 180,
        )
        .await;

    seed_demo_rules_if_empty(store, now).await?;
    seed_demo_vip_senders_if_empty(store, now).await?;
    seed_demo_saved_searches_if_empty(store, now).await?;
    seed_demo_reply_templates_if_empty(store, now).await?;
    seed_demo_labels_if_empty(store, now).await?;
    seed_demo_ai_cache_if_empty(store).await?;
    seed_demo_offline_queue_if_empty(store, now).await?;
    seed_demo_security_policies_and_stats_if_empty(store, now).await?;
    seed_demo_retention_policies_if_empty(store, now).await?;

    Ok(())
}

pub fn build_demo_sync_health(
    accounts: &[AccountInfo],
    telemetry: &HashMap<AccountId, AccountSyncHealthTelemetry>,
    now_ts: i64,
) -> SyncHealthReport {
    let items = accounts
        .iter()
        .map(|acct| {
            if !acct.enabled {
                return AccountSyncHealth {
                    account_id: acct.id.clone(),
                    display_name: acct.display_name.clone(),
                    email: acct.email.address.clone(),
                    protocol: acct.protocol,
                    state: SyncHealthState::Disabled,
                    idle_active: false,
                    last_sync_ts: acct.last_sync_ts,
                    consecutive_errors: 0,
                    backoff_secs: None,
                    next_retry_ts: None,
                    last_error: acct.last_error.clone(),
                };
            }

            if let Some(live) = telemetry.get(&acct.id) {
                return AccountSyncHealth {
                    account_id: acct.id.clone(),
                    display_name: acct.display_name.clone(),
                    email: acct.email.address.clone(),
                    protocol: acct.protocol,
                    state: live.state,
                    idle_active: live.idle_active,
                    last_sync_ts: live.last_sync_ts.or(acct.last_sync_ts),
                    consecutive_errors: live.consecutive_errors,
                    backoff_secs: live.backoff_secs,
                    next_retry_ts: live.next_retry_ts,
                    last_error: live.last_error.clone(),
                };
            }

            match acct.id.as_str() {
                "gmail" => AccountSyncHealth {
                    account_id: acct.id.clone(),
                    display_name: acct.display_name.clone(),
                    email: acct.email.address.clone(),
                    protocol: acct.protocol,
                    state: SyncHealthState::Idle,
                    idle_active: true,
                    last_sync_ts: Some(now_ts - 95),
                    consecutive_errors: 0,
                    backoff_secs: None,
                    next_retry_ts: None,
                    last_error: None,
                },
                "icloud" => AccountSyncHealth {
                    account_id: acct.id.clone(),
                    display_name: acct.display_name.clone(),
                    email: acct.email.address.clone(),
                    protocol: acct.protocol,
                    state: SyncHealthState::Backoff,
                    idle_active: false,
                    last_sync_ts: Some(now_ts - 1140),
                    consecutive_errors: 2,
                    backoff_secs: Some(30),
                    next_retry_ts: Some(now_ts + 24),
                    last_error: Some(
                        "IMAP connection reset by peer (p99-imap.mail.me.com:993)".to_owned(),
                    ),
                },
                _ => AccountSyncHealth {
                    account_id: acct.id.clone(),
                    display_name: acct.display_name.clone(),
                    email: acct.email.address.clone(),
                    protocol: acct.protocol,
                    state: if acct.enabled {
                        SyncHealthState::Healthy
                    } else {
                        SyncHealthState::Disabled
                    },
                    idle_active: false,
                    last_sync_ts: Some(now_ts - 260),
                    consecutive_errors: 0,
                    backoff_secs: None,
                    next_retry_ts: None,
                    last_error: None,
                },
            }
        })
        .collect();

    SyncHealthReport {
        generated_at_ts: now_ts,
        accounts: items,
    }
}
