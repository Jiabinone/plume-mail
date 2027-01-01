mod attachments;
mod clock;
mod drafts;
mod fixtures;
mod messages;
mod messages_extra;
mod messages_sent;
mod rule_audit;
mod sync_activity;

#[cfg(test)]
mod tests;

pub use attachments::{demo_attachment_bytes, seed_demo_attachment_cache};
pub use sync_activity::{build_demo_sync_activity_report, count_visible_demo_activity_entries};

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
    EmailAddress, FolderInfo, FolderPath, MessageFlagsUpdate, MessageId, OutboxStatus, SendRequest,
    SpecialUse, SyncHealthReport, SyncHealthState,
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
        seed_demo_recurring_if_empty(store, now).await?;
        rule_audit::seed_demo_rule_audit_logs_if_empty(store, now).await?;
        return Ok(());
    }

    let accounts = vec![
        AccountConfig {
            id: AccountId::new("gmail"),
            display_name: "Personal Gmail".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::GmailApi,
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
            protocol: AccountProtocol::MicrosoftGraph,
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
        auto_submitted: None,
    };
    let _ = store.enqueue_outbox(scheduled, now, 5).await;

    // Seed two failed outbox sends so --demo --view scheduled showcases diagnostics & recovery
    let failed_auth = SendRequest {
        account_id: AccountId::new("gmail"),
        idempotency_key: "demo-failed-auth-001".to_owned(),
        to: vec![EmailAddress::new(
            Some("David Chen".to_owned()),
            "david@partner.dev",
        )],
        cc: vec![EmailAddress::new(
            Some("Lin Zhiyao".to_owned()),
            "zhiyao.lin@studio.example.com",
        )],
        bcc: vec![],
        subject: "Re: Q2 Integration Milestone & API Keys".to_owned(),
        text_body: "Hi David,\n\nThanks for sending over the staging checklist. We have completed the webhook signature verification and are ready for the dry run on Thursday.\n\nBest,\nJiabin".to_owned(),
        html_body: None,
        in_reply_to: Some("<q2-milestone-001@partner.dev>".to_owned()),
        references: vec!["<q2-milestone-001@partner.dev>".to_owned()],
        attachments: vec![],
        undo_window_secs: Some(0),
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: None,
    };
    if let Ok(item) = store.enqueue_outbox(failed_auth, now - 540, 0).await {
        let _ = store.claim_next_queued_outbox(now - 535).await;
        let _ = store
            .update_outbox_status(
                item.id,
                OutboxStatus::Failed,
                Some("535 5.7.8 Authentication credentials invalid — token expired".to_owned()),
                now - 530,
            )
            .await;
    }

    let failed_timeout = SendRequest {
        account_id: AccountId::new("work"),
        idempotency_key: "demo-failed-timeout-002".to_owned(),
        to: vec![EmailAddress::new(
            Some("Design Review".to_owned()),
            "design@studio.example.com",
        )],
        cc: vec![],
        bcc: vec![],
        subject: "Updated Design System Tokens v2.4".to_owned(),
        text_body: "Team,\n\nAttached are the revised spacing and contrast tokens after today's dark-mode critique. Let me know if any card states look off before Friday's freeze.\n\nJiabin".to_owned(),
        html_body: None,
        in_reply_to: None,
        references: vec![],
        attachments: vec![],
        undo_window_secs: Some(0),
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: None,
    };
    if let Ok(item) = store.enqueue_outbox(failed_timeout, now - 180, 0).await {
        let _ = store.claim_next_queued_outbox(now - 175).await;
        let _ = store
            .update_outbox_status(
                item.id,
                OutboxStatus::Failed,
                Some("421 Connection timed out waiting for smtp.example.com:465".to_owned()),
                now - 170,
            )
            .await;
    }

    // Seed demo Out-of-Office cooldown log entries for realistic Studio UI preview
    let _ = store
        .record_ooo_reply(
            AccountId::new("gmail"),
            "david@partner.dev".to_owned(),
            now - 3_600 * 5,
        )
        .await;
    let _ = store
        .record_ooo_reply(
            AccountId::new("work"),
            "zhiyao.lin@studio.example.com".to_owned(),
            now - 86_400 * 2,
        )
        .await;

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
    seed_demo_recurring_if_empty(store, now).await?;
    rule_audit::seed_demo_rule_audit_logs_if_empty(store, now).await?;

    Ok(())
}

async fn seed_demo_recurring_if_empty(
    store: &Store,
    now: i64,
) -> Result<(), plume_store::StoreError> {
    if !store.list_recurring_schedules(None).await?.is_empty() {
        return Ok(());
    }

    let mut standup = plume_core::RecurringSchedule {
        id: "demo-rec-standup".to_owned(),
        account_id: AccountId::new("work"),
        title: "每周工程站会同步".to_owned(),
        to: vec![EmailAddress::new(
            Some("Engineering".to_owned()),
            "team@studio.example.com",
        )],
        cc: vec![EmailAddress::new(
            Some("Lin Zhiyao".to_owned()),
            "zhiyao.lin@studio.example.com",
        )],
        bcc: vec![],
        subject: "[Weekly] Engineering Standup Agenda".to_owned(),
        text_body: "大家好，请在本周一站会前同步以下三点：\n1. 上周已完成里程碑\n2. 本周核心优先级\n3. 当前阻塞或需要协作的事项".to_owned(),
        cadence: plume_core::RecurrenceCadence::Weekly,
        hour: 9,
        minute: 30,
        tz_offset_minutes: 480,
        weekday: Some(1),
        day_of_month: None,
        enabled: true,
        next_run_ts: None,
        end_at_ts: None,
        max_runs: None,
        run_count: 1,
        last_run_ts: Some(now - 86_400 * 7),
        last_outbox_id: Some("demo-outbox-rec-1".to_owned()),
        created_at_ts: now - 86_400 * 14,
        updated_at_ts: now - 86_400 * 7,
    };
    standup.next_run_ts = plume_core::compute_next_run_ts(&standup, now);

    let mut billing = plume_core::RecurringSchedule {
        id: "demo-rec-billing".to_owned(),
        account_id: AccountId::new("work"),
        title: "每月账单催收提醒".to_owned(),
        to: vec![EmailAddress::new(
            Some("Partner Finance".to_owned()),
            "billing@partner.dev",
        )],
        cc: vec![],
        bcc: vec![],
        subject: "Monthly Invoice Settlement Reminder".to_owned(),
        text_body: "您好，本月服务结算账单即将到期，烦请协助核对并在月底前完成打款。如需电子发票重发请随时回复。".to_owned(),
        cadence: plume_core::RecurrenceCadence::Monthly,
        hour: 10,
        minute: 0,
        tz_offset_minutes: 480,
        weekday: None,
        day_of_month: Some(25),
        enabled: true,
        next_run_ts: None,
        end_at_ts: None,
        max_runs: Some(12),
        run_count: 1,
        last_run_ts: Some(now - 86_400 * 3),
        last_outbox_id: Some("demo-outbox-rec-2".to_owned()),
        created_at_ts: now - 86_400 * 35,
        updated_at_ts: now - 86_400 * 3,
    };
    billing.next_run_ts = plume_core::compute_next_run_ts(&billing, now);

    let qbr = plume_core::RecurringSchedule {
        id: "demo-rec-qbr".to_owned(),
        account_id: AccountId::new("gmail"),
        title: "季度复盘材料征集".to_owned(),
        to: vec![EmailAddress::new(
            Some("Product Leads".to_owned()),
            "leads@studio.example.com",
        )],
        cc: vec![],
        bcc: vec![],
        subject: "Quarterly Review Materials Request".to_owned(),
        text_body: "各位负责人，请于月末前上传本季度复盘文档、关键指标回顾与下季度 OKR 草案。"
            .to_owned(),
        cadence: plume_core::RecurrenceCadence::LastDayOfMonth,
        hour: 16,
        minute: 0,
        tz_offset_minutes: 480,
        weekday: None,
        day_of_month: None,
        enabled: false,
        next_run_ts: None,
        end_at_ts: None,
        max_runs: None,
        run_count: 0,
        last_run_ts: None,
        last_outbox_id: None,
        created_at_ts: now - 86_400 * 20,
        updated_at_ts: now - 86_400 * 2,
    };

    store.seed_recurring_schedule_exact(standup).await?;
    store.seed_recurring_schedule_exact(billing).await?;
    store.seed_recurring_schedule_exact(qbr).await?;

    let _ = store
        .record_recurring_run(
            "demo-rec-standup".to_owned(),
            now - 86_400 * 7,
            Some("demo-outbox-rec-1".to_owned()),
            plume_core::RecurringRunStatus::Enqueued,
            now - 86_400 * 7,
        )
        .await;
    let _ = store
        .record_recurring_run(
            "demo-rec-billing".to_owned(),
            now - 86_400 * 3,
            Some("demo-outbox-rec-2".to_owned()),
            plume_core::RecurringRunStatus::Manual,
            now - 86_400 * 3,
        )
        .await;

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
