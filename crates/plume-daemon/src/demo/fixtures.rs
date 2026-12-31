use plume_core::{
    AccountId, DomainTrustLevel, EmailAddress, FolderPath, MailCategory, MailLabel, MailRule,
    MessageId, MessageUid, OFFLINE_MUTATION_MAX_ATTEMPTS, OfflineMutationPayload,
    OfflineMutationStatus, ReplyTemplate, RetentionAction, RetentionPolicy, RetentionScope,
    RuleAction, RuleActionKind, RuleCondition, RuleConditionField, RuleConditionOp, RuleMatchMode,
    SavedSearch, ScreenerDecision,
};
use plume_store::{EnqueueOfflineMutationInput, Store, UpsertMessageInput};

pub(super) async fn seed_demo_rules_if_empty(
    store: &Store,
    now: i64,
) -> Result<(), plume_store::StoreError> {
    if !store.list_mail_rules().await?.is_empty() {
        return Ok(());
    }

    let rules = vec![
        MailRule {
            id: "demo-rule-github-security".to_owned(),
            name: "GitHub 安全提醒自动标星".to_owned(),
            enabled: true,
            account_id: None,
            match_mode: RuleMatchMode::All,
            conditions: vec![
                RuleCondition {
                    field: RuleConditionField::FromDomain,
                    op: RuleConditionOp::Equals,
                    value: "github.com".to_owned(),
                },
                RuleCondition {
                    field: RuleConditionField::Subject,
                    op: RuleConditionOp::Contains,
                    value: "security".to_owned(),
                },
            ],
            actions: vec![
                RuleAction {
                    kind: RuleActionKind::Star,
                    value: None,
                },
                RuleAction {
                    kind: RuleActionKind::SetCategory,
                    value: Some("primary".to_owned()),
                },
            ],
            stop_processing: true,
            priority: 0,
            hit_count: 0,
            last_hit_ts: None,
            created_at_ts: now - 3600,
            updated_at_ts: now - 3600,
        },
        MailRule {
            id: "demo-rule-promo-archive".to_owned(),
            name: "推广促销自动归档".to_owned(),
            enabled: false,
            account_id: None,
            match_mode: RuleMatchMode::All,
            conditions: vec![
                RuleCondition {
                    field: RuleConditionField::Category,
                    op: RuleConditionOp::Is,
                    value: "promotions".to_owned(),
                },
                RuleCondition {
                    field: RuleConditionField::HasUnsubscribe,
                    op: RuleConditionOp::Is,
                    value: "true".to_owned(),
                },
            ],
            actions: vec![
                RuleAction {
                    kind: RuleActionKind::MarkRead,
                    value: None,
                },
                RuleAction {
                    kind: RuleActionKind::Archive,
                    value: None,
                },
            ],
            stop_processing: false,
            priority: 10,
            hit_count: 0,
            last_hit_ts: None,
            created_at_ts: now - 1800,
            updated_at_ts: now - 1800,
        },
    ];

    for rule in rules {
        store.upsert_mail_rule(rule, now).await?;
    }
    Ok(())
}

pub(super) async fn seed_demo_vip_senders_if_empty(
    store: &Store,
    now: i64,
) -> Result<(), plume_store::StoreError> {
    let existing = store.list_sender_preferences().await?;
    if existing.iter().any(|p| p.is_vip == Some(true)) {
        return Ok(());
    }
    for addr in ["zhiyao.lin@studio.example.com", "alex.chen@gmail.com"] {
        let _ = store.set_sender_vip(addr.to_owned(), true, now).await?;
    }
    Ok(())
}

pub(super) async fn seed_demo_saved_searches_if_empty(
    store: &Store,
    now: i64,
) -> Result<(), plume_store::StoreError> {
    if !store.list_saved_searches().await?.is_empty() {
        return Ok(());
    }
    let views = vec![
        SavedSearch {
            id: "demo-saved-view-invoices".to_owned(),
            name: "账单与发票".to_owned(),
            query: "has:attachment category:updates".to_owned(),
            icon: "doc.text.fill".to_owned(),
            color: "teal".to_owned(),
            position: 0,
            created_at_ts: now - 3600,
            updated_at_ts: now - 3600,
        },
        SavedSearch {
            id: "demo-saved-view-vip-unread".to_owned(),
            name: "VIP 未读".to_owned(),
            query: "is:vip is:unread".to_owned(),
            icon: "crown.fill".to_owned(),
            color: "amber".to_owned(),
            position: 1,
            created_at_ts: now - 1800,
            updated_at_ts: now - 1800,
        },
    ];
    for view in views {
        store.upsert_saved_search(view, now).await?;
    }
    Ok(())
}

pub(super) async fn seed_demo_reply_templates_if_empty(
    store: &Store,
    now: i64,
) -> Result<(), plume_store::StoreError> {
    if !store.list_reply_templates().await?.is_empty() {
        return Ok(());
    }
    let templates = vec![
        ReplyTemplate {
            id: "demo-template-ack".to_owned(),
            title: "收到并确认".to_owned(),
            shortcut: "ack".to_owned(),
            body: "{{sender_name}} 你好，\n\n邮件已收到，我这边确认没有问题，按计划推进即可。\n\n谢谢！".to_owned(),
            usage_count: 0,
            created_at_ts: now - 3600,
            updated_at_ts: now - 3600,
        },
        ReplyTemplate {
            id: "demo-template-meet".to_owned(),
            title: "预约沟通时间".to_owned(),
            shortcut: "meet".to_owned(),
            body: "{{sender_name}} 你好，\n\n关于「{{subject}}」，我这边明天下午 2:00–5:00 都方便，看你哪段合适？".to_owned(),
            usage_count: 0,
            created_at_ts: now - 2400,
            updated_at_ts: now - 2400,
        },
        ReplyTemplate {
            id: "demo-template-thx".to_owned(),
            title: "Thanks & Follow-up".to_owned(),
            shortcut: "thx".to_owned(),
            body: "Hi {{sender_name}},\n\nThanks for the update! I'll review this shortly and get back to you by end of day.\n\nBest,\n{{my_name}}".to_owned(),
            usage_count: 0,
            created_at_ts: now - 1200,
            updated_at_ts: now - 1200,
        },
    ];
    for template in templates {
        store.upsert_reply_template(template, now).await?;
    }
    Ok(())
}

pub(super) async fn seed_demo_labels_if_empty(
    store: &Store,
    now: i64,
) -> Result<(), plume_store::StoreError> {
    if !store.list_labels().await?.is_empty() {
        return Ok(());
    }
    let labels = vec![
        MailLabel {
            id: "demo-label-project".to_owned(),
            name: "重要项目".to_owned(),
            color: "indigo".to_owned(),
            position: 0,
            message_count: 0,
            created_at_ts: now - 3600,
            updated_at_ts: now - 3600,
        },
        MailLabel {
            id: "demo-label-followup".to_owned(),
            name: "待办跟进".to_owned(),
            color: "amber".to_owned(),
            position: 1,
            message_count: 0,
            created_at_ts: now - 3000,
            updated_at_ts: now - 3000,
        },
        MailLabel {
            id: "demo-label-finance".to_owned(),
            name: "财务报销".to_owned(),
            color: "teal".to_owned(),
            position: 2,
            message_count: 0,
            created_at_ts: now - 2400,
            updated_at_ts: now - 2400,
        },
        MailLabel {
            id: "demo-label-client".to_owned(),
            name: "客户沟通".to_owned(),
            color: "green".to_owned(),
            position: 3,
            message_count: 0,
            created_at_ts: now - 1800,
            updated_at_ts: now - 1800,
        },
    ];
    for label in labels {
        store.upsert_label(label, now).await?;
    }

    let assignments: &[(&str, &[&str])] = &[
        (
            "work:INBOX:207",
            &["demo-label-project", "demo-label-followup"],
        ),
        (
            "work:INBOX:201",
            &["demo-label-project", "demo-label-followup"],
        ),
        ("work:INBOX:203", &["demo-label-finance"]),
        ("gmail:INBOX:110", &["demo-label-finance"]),
        ("work:Sent:204", &["demo-label-client"]),
        ("gmail:INBOX:103", &["demo-label-client"]),
    ];
    for (msg_id, label_ids) in assignments {
        let ids: Vec<String> = label_ids.iter().map(|s| (*s).to_owned()).collect();
        let _ = store
            .set_message_labels(MessageId::new(*msg_id), ids, now)
            .await;
    }

    Ok(())
}

pub(super) async fn seed_demo_security_policies_and_stats_if_empty(
    store: &Store,
    now: i64,
) -> Result<(), plume_store::StoreError> {
    if store.list_domain_policies(None).await?.is_empty() {
        let policies = [
            (
                "stripe.com",
                DomainTrustLevel::Trusted,
                "Verified billing & payment partner",
                now - 7200,
            ),
            (
                "billing-notice.example",
                DomainTrustLevel::Suspicious,
                "Unverified invoice notifications",
                now - 3600,
            ),
            (
                "tracking-promo.example",
                DomainTrustLevel::Blocked,
                "Known aggressive tracking & spoofing domain",
                now - 1800,
            ),
        ];
        for (domain, level, note, ts) in policies {
            store
                .upsert_domain_policy(domain.to_owned(), level, Some(note.to_owned()), ts)
                .await?;
        }
    }

    let stats = store.get_privacy_shield_stats(5).await?;
    if stats.messages_scanned == 0 {
        let telemetry: &[(&str, &str, usize, &[&str], i64)] = &[
            (
                "gmail:INBOX:106",
                "gmail",
                4,
                &["pixel.mailtrack.io", "open.hubspot.net"],
                now - 5400,
            ),
            (
                "gmail:INBOX:107",
                "gmail",
                3,
                &["trk.klaviyomail.com"],
                now - 4800,
            ),
            (
                "gmail:INBOX:108",
                "gmail",
                3,
                &["pixel.mailtrack.io"],
                now - 4200,
            ),
            (
                "gmail:INBOX:109",
                "gmail",
                2,
                &["open.hubspot.net", "links.iterable.com"],
                now - 3600,
            ),
            (
                "gmail:INBOX:102",
                "gmail",
                2,
                &["t.dripemail2.com"],
                now - 2400,
            ),
            ("gmail:INBOX:110", "gmail", 0, &[], now - 1800),
            ("work:INBOX:201", "work", 0, &[], now - 1200),
        ];
        for (msg_id, acct_id, count, hosts, ts) in telemetry {
            store
                .record_message_tracker_stats(
                    (*msg_id).to_owned(),
                    (*acct_id).to_owned(),
                    *count,
                    hosts.iter().map(|h| (*h).to_owned()).collect(),
                    *ts,
                )
                .await?;
        }
    }

    seed_demo_screener_if_empty(store, now).await?;

    Ok(())
}

pub(super) async fn seed_demo_screener_if_empty(
    store: &Store,
    now: i64,
) -> Result<(), plume_store::StoreError> {
    if !store.list_screener_decisions(10).await?.is_empty() {
        return Ok(());
    }

    let decisions = [
        (
            "billing@stripe.com",
            "Stripe Billing",
            ScreenerDecision::ApprovedPrimary,
            now - 5_400,
        ),
        (
            "deals@flashpromo.example",
            "FlashPromo Daily",
            ScreenerDecision::ScreenedOut,
            now - 2_700,
        ),
    ];
    for (addr, name, decision, ts) in decisions {
        store
            .apply_screener_decision(addr.to_owned(), name.to_owned(), decision, Some(ts))
            .await?;
    }
    Ok(())
}

pub(super) async fn seed_demo_ai_cache_if_empty(
    store: &Store,
) -> Result<(), plume_store::StoreError> {
    let entries = [
        (
            "demo:summary:work:q4-roadmap",
            "ai.summarize",
            r#"{"summary":"Q4 Architecture Review confirmed Rust async core, local SQLite WAL, and macOS Atelier polish milestones.","action_items":["Confirm release checklist by Friday","Review attachment cache pruning metrics"]}"#,
        ),
        (
            "demo:translate:gmail:welcome",
            "email_translation",
            r#"{"target_lang":"zh-Hans","translated_text":"欢迎使用 Plume Mail —— 轻量级原生多协议邮件客户端。"}"#,
        ),
        (
            "demo:briefing:daily",
            "ai.daily_briefing",
            r#"{"headline":"3 high-priority threads need your reply today, plus 2 calendar updates.","sections":[{"kind":"needs_reply","items":["Q1 Architecture Review","Design Sign-off"]}]}"#,
        ),
    ];
    for (key, kind, content) in entries {
        if store.get_ai_cache(key.to_owned()).await?.is_none() {
            let _ = store
                .set_ai_cache(key.to_owned(), kind.to_owned(), content.to_owned())
                .await;
        }
    }
    Ok(())
}

/// Seeds two realistic offline queue entries (1 pending archive waiting for backoff retry,
/// 1 failed star mutation with a clear diagnostic error) so Settings → Connection and the
/// sidebar pending-sync indicator are immediately interactive in `--demo` mode.
pub(super) async fn seed_demo_offline_queue_if_empty(
    store: &Store,
    now: i64,
) -> Result<(), plume_store::StoreError> {
    if store.list_offline_mutations().await?.total_count > 0 {
        return Ok(());
    }

    let pending_archive = EnqueueOfflineMutationInput {
        id: Some("demo-offline-mut-1".to_owned()),
        account_id: AccountId::new("icloud"),
        message_id: MessageId::new("icloud:INBOX:302"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(302),
        subject: "Apple Studio Display 订单发货通知".to_owned(),
        payload: OfflineMutationPayload::MoveMessage {
            to_folder: FolderPath::new("Archive"),
        },
        status: Some(OfflineMutationStatus::Pending),
        attempts: Some(2),
        max_attempts: Some(OFFLINE_MUTATION_MAX_ATTEMPTS),
        next_retry_ts: Some(now + 45),
        last_error: Some("IMAP connection reset by peer (p99-imap.mail.me.com:993)".to_owned()),
    };
    store
        .enqueue_offline_mutation(pending_archive, now - 120)
        .await?;

    let failed_star = EnqueueOfflineMutationInput {
        id: Some("demo-offline-mut-2".to_owned()),
        account_id: AccountId::new("work"),
        message_id: MessageId::new("work:INBOX:201"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(201),
        subject: "Re: Plume macOS 原生客户端视觉与交互定稿评审".to_owned(),
        payload: OfflineMutationPayload::SetFlags {
            read: None,
            starred: Some(true),
        },
        status: Some(OfflineMutationStatus::Failed),
        attempts: Some(OFFLINE_MUTATION_MAX_ATTEMPTS),
        max_attempts: Some(OFFLINE_MUTATION_MAX_ATTEMPTS),
        next_retry_ts: None,
        last_error: Some(
            "IMAP NO [NONEXISTENT] Message UID 201 was expunged on remote server".to_owned(),
        ),
    };
    store
        .enqueue_offline_mutation(failed_star, now - 420)
        .await?;

    Ok(())
}

/// Seeds 3 realistic inbox retention policies plus aged OTP/promotion/newsletter demo messages
/// so dry-run preview immediately displays realistic matched messages in `--demo` mode.
pub(super) async fn seed_demo_retention_policies_if_empty(
    store: &Store,
    now: i64,
) -> Result<(), plume_store::StoreError> {
    if !store.list_retention_policies().await?.is_empty() {
        return Ok(());
    }

    let aged_messages: Vec<(UpsertMessageInput, Option<MailCategory>)> = vec![
        (
            UpsertMessageInput {
                id: MessageId::new("gmail:INBOX:191"),
                account_id: AccountId::new("gmail"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(191),
                message_id_header: Some("<demo-ret-otp-191@github.com>".to_owned()),
                thread_id: "thread-demo-ret-otp-191".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "[GitHub] Sudo verification code: 739204".to_owned(),
                from_name: Some("GitHub".to_owned()),
                from_addr: "noreply@github.com".to_owned(),
                to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
                cc: vec![],
                date_ts: now - 3 * 86_400,
                snippet: "Your GitHub sudo verification code is 739204 (expired).".to_owned(),
                text_body: "Your GitHub sudo verification code is 739204. This code expired after 15 minutes.".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: true,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: Some("739204".to_owned()),
                otp_service: Some("GitHub".to_owned()),
                is_automated: true,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 980,
            },
            None,
        ),
        (
            UpsertMessageInput {
                id: MessageId::new("gmail:INBOX:192"),
                account_id: AccountId::new("gmail"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(192),
                message_id_header: Some("<demo-ret-otp-192@signin.aws.amazon.com>".to_owned()),
                thread_id: "thread-demo-ret-otp-192".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "AWS Console sign-in code: 518490".to_owned(),
                from_name: Some("Amazon Web Services".to_owned()),
                from_addr: "no-reply@signin.aws.amazon.com".to_owned(),
                to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
                cc: vec![],
                date_ts: now - 5 * 86_400,
                snippet: "Use one-time verification code 518490 to sign in to AWS.".to_owned(),
                text_body: "Use one-time verification code 518490 to sign in to AWS Console.".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: Some("518490".to_owned()),
                otp_service: Some("AWS".to_owned()),
                is_automated: true,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 1020,
            },
            None,
        ),
        (
            UpsertMessageInput {
                id: MessageId::new("gmail:INBOX:193"),
                account_id: AccountId::new("gmail"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(193),
                message_id_header: Some("<demo-ret-promo-193@store.example>".to_owned()),
                thread_id: "thread-demo-ret-promo-193".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Weekend Flash Sale — 30% Off Desk Accessories".to_owned(),
                from_name: Some("Atelier Goods".to_owned()),
                from_addr: "offers@store.example".to_owned(),
                to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
                cc: vec![],
                date_ts: now - 10 * 86_400,
                snippet: "Limited-time studio desk accessories sale ends Sunday midnight.".to_owned(),
                text_body: "Enjoy 30% off desk accessories this weekend only.".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: true,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: Some("https://store.example/unsubscribe".to_owned()),
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: true,
                authentication_results: None,
                reply_to: None,
                raw_size: 1450,
            },
            Some(MailCategory::Promotions),
        ),
        (
            UpsertMessageInput {
                id: MessageId::new("gmail:INBOX:194"),
                account_id: AccountId::new("gmail"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(194),
                message_id_header: Some("<demo-ret-promo-194@cloudgear.example>".to_owned()),
                thread_id: "thread-demo-ret-promo-194".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Member Exclusive: Early Access to Fall Collection".to_owned(),
                from_name: Some("CloudGear Shop".to_owned()),
                from_addr: "promo@cloudgear.example".to_owned(),
                to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
                cc: vec![],
                date_ts: now - 16 * 86_400,
                snippet: "Save up to 25% on travel tech pouches and USB-C hubs.".to_owned(),
                text_body: "Early access to the fall collection is now open for members.".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: true,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: Some("https://cloudgear.example/unsubscribe".to_owned()),
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: true,
                authentication_results: None,
                reply_to: None,
                raw_size: 1380,
            },
            Some(MailCategory::Promotions),
        ),
        (
            UpsertMessageInput {
                id: MessageId::new("gmail:INBOX:195"),
                account_id: AccountId::new("gmail"),
                folder_path: FolderPath::new("INBOX"),
                uid: MessageUid(195),
                message_id_header: Some("<demo-ret-news-195@rustdigest.example>".to_owned()),
                thread_id: "thread-demo-ret-news-195".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Systems Digest #108 — SQLite WAL Internals & Async I/O".to_owned(),
                from_name: Some("Systems Digest".to_owned()),
                from_addr: "editor@rustdigest.example".to_owned(),
                to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
                cc: vec![],
                date_ts: now - 21 * 86_400,
                snippet: "Deep dive on write-ahead logging, lock-free queues, and Swift/Rust FFI.".to_owned(),
                text_body: "Systems Digest #108: deep dive on SQLite WAL internals and async I/O.".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: true,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: Some("https://rustdigest.example/unsubscribe".to_owned()),
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: true,
                authentication_results: None,
                reply_to: None,
                raw_size: 1620,
            },
            Some(MailCategory::Newsletters),
        ),
    ];

    for (msg, cat) in aged_messages {
        let mid = msg.id.clone();
        store.upsert_message(msg).await?;
        if let Some(category) = cat {
            let _ = store
                .set_message_category(mid, category, "rule".to_owned(), false, now)
                .await;
        }
    }

    let policies = vec![
        RetentionPolicy {
            id: "demo-retention-otp".to_owned(),
            name: "Expired OTP & Verification Codes".to_owned(),
            enabled: true,
            scope: RetentionScope::Otp,
            older_than_days: 1,
            only_if_read: false,
            exclude_starred: true,
            exclude_pinned: true,
            exclude_vip: true,
            action: RetentionAction::Trash,
            last_run_ts: None,
            last_matched_count: 0,
            created_at_ts: now - 7_200,
            updated_at_ts: now - 7_200,
        },
        RetentionPolicy {
            id: "demo-retention-promotions".to_owned(),
            name: "Read Promotions".to_owned(),
            enabled: true,
            scope: RetentionScope::Promotions,
            older_than_days: 7,
            only_if_read: true,
            exclude_starred: true,
            exclude_pinned: true,
            exclude_vip: true,
            action: RetentionAction::Archive,
            last_run_ts: None,
            last_matched_count: 0,
            created_at_ts: now - 5_400,
            updated_at_ts: now - 5_400,
        },
        RetentionPolicy {
            id: "demo-retention-newsletters".to_owned(),
            name: "Read Newsletters".to_owned(),
            enabled: false,
            scope: RetentionScope::Newsletters,
            older_than_days: 14,
            only_if_read: true,
            exclude_starred: true,
            exclude_pinned: true,
            exclude_vip: true,
            action: RetentionAction::Archive,
            last_run_ts: None,
            last_matched_count: 0,
            created_at_ts: now - 3_600,
            updated_at_ts: now - 3_600,
        },
    ];

    for policy in policies {
        store.upsert_retention_policy_at(policy, now).await?;
    }

    Ok(())
}
