use plume_core::{
    AccountId, DomainTrustLevel, FolderPath, MailLabel, MailRule, MessageId, MessageUid,
    OFFLINE_MUTATION_MAX_ATTEMPTS, OfflineMutationPayload, OfflineMutationStatus, ReplyTemplate,
    RuleAction, RuleActionKind, RuleCondition, RuleConditionField, RuleConditionOp, RuleMatchMode,
    SavedSearch,
};
use plume_store::{EnqueueOfflineMutationInput, Store};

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
