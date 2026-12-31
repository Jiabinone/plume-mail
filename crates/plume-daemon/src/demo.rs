use crate::AccountSyncHealthTelemetry;
use plume_core::{
    AccountColor, AccountConfig, AccountId, AccountInfo, AccountProtocol, AccountSyncHealth,
    AttachmentMeta, DomainTrustLevel, EmailAddress, FolderInfo, FolderPath, MailLabel, MailRule,
    MessageFlagsUpdate, MessageId, MessageUid, OFFLINE_MUTATION_MAX_ATTEMPTS, OfflineMutationPayload,
    OfflineMutationStatus, ReplyTemplate, RuleAction, RuleActionKind, RuleCondition,
    RuleConditionField, RuleConditionOp, RuleMatchMode, SavedSearch, SendRequest, SpecialUse,
    SyncHealthReport, SyncHealthState,
};
use plume_store::{EnqueueOfflineMutationInput, Store, UpsertMessageInput};
use std::collections::HashMap;
use std::path::Path;

async fn seed_demo_rules_if_empty(store: &Store, now: i64) -> Result<(), plume_store::StoreError> {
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

async fn seed_demo_vip_senders_if_empty(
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

async fn seed_demo_saved_searches_if_empty(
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

async fn seed_demo_reply_templates_if_empty(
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

async fn seed_demo_labels_if_empty(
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

    let demo_messages = vec![
        UpsertMessageInput {
            id: MessageId::new("work:INBOX:207"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(207),
            message_id_header: Some("<invite-207@calendar.example.com>".to_owned()),
            thread_id: "thread-q1-arch-review-207".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "邀请：Q1 产品架构评审会 / Q1 Architecture Review".to_owned(),
            from_name: Some("Lin Zhiyao (Calendar)".to_owned()),
            from_addr: "calendar@calendar.example.com".to_owned(),
            to: vec![EmailAddress::new(
                Some("Jiabin Feng".to_owned()),
                "jiabin@studio.example.com",
            )],
            cc: vec![
                EmailAddress::new(Some("Alex Chen".to_owned()), "alex.chen@gmail.com"),
                EmailAddress::new(Some("David Wu".to_owned()), "david@partner.dev"),
            ],
            date_ts: now - 60,
            snippet: "邀请您参加「Q1 产品架构评审会 / Q1 Architecture Review」· 明天 14:00–15:00 (Asia/Shanghai) · 上海研发中心 5F 望江厅 / Zoom".to_owned(),
            text_body: "Hi Jiabin,\n\n邀请你参加每周四的 Q1 产品架构评审会 / Q1 Architecture Review。\n\n时间：明天 14:00–15:00 (Asia/Shanghai，每周四重复)\n地点：上海研发中心 5F 望江厅 / Zoom\n会议链接：https://zoom.us/j/98765432100\n\n本次议程 / Agenda:\n1. Rust 异步同步引擎与 SQLite WAL 性能基准回顾\n2. 自定义彩色标签与 RFC 5545 日历邀请卡片体验评审\n3. macOS 原生客户端下阶段发版节奏\n\n请确认是否参加，附件包含标准日历邀请 invite.ics。\n\nBest,\nLin Zhiyao".to_owned(),
            html_body: Some(r#"<div style="font-family:-apple-system,'PingFang SC',sans-serif;max-width:600px;line-height:1.7">
                <p>Hi Jiabin,</p>
                <p>邀请你参加 <strong>Q1 产品架构评审会 / Q1 Architecture Review</strong>。</p>
                <ul>
                  <li><strong>时间</strong>：明天 14:00–15:00 (Asia/Shanghai · 每周四重复)</li>
                  <li><strong>地点</strong>：上海研发中心 5F 望江厅 / Zoom</li>
                  <li><strong>会议链接</strong>：<a href="https://zoom.us/j/98765432100">https://zoom.us/j/98765432100</a></li>
                </ul>
                <p><strong>议程 / Agenda</strong>：</p>
                <ol>
                  <li>Rust 异步同步引擎与 SQLite WAL 性能基准回顾</li>
                  <li>自定义彩色标签与 RFC 5545 日历邀请卡片体验评审</li>
                  <li>macOS 原生客户端下阶段发版节奏</li>
                </ol>
                <p style="opacity:0.75">请通过日历邀请卡片回复 RSVP 状态。<br/>Best,<br/>Lin Zhiyao</p>
            </div>"#.to_owned()),
            attachments: vec![AttachmentMeta {
                part_id: "invite-ics".to_owned(),
                filename: "invite.ics".to_owned(),
                content_type: "text/calendar; method=REQUEST; charset=UTF-8".to_owned(),
                size_bytes: demo_attachment_bytes("invite-ics").2.len() as u64,
                content_id: None,
                is_inline: false,
            }],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: Some(
                "mx.google.com; spf=pass; dkim=pass; dmarc=pass".to_owned(),
            ),
            reply_to: None,
            raw_size: 3200,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:101"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(101),
            message_id_header: Some("<gh-otp-101@github.com>".to_owned()),
            thread_id: "thread-gh-otp".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "[GitHub] Please verify your device".to_owned(),
            from_name: Some("GitHub".to_owned()),
            from_addr: "noreply@github.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 120,
            snippet: "A sign in attempt requires further verification. Verification code: 482910 (expires in 15 minutes).".to_owned(),
            text_body: "Hey jiabinfeng!\n\nA sign in attempt requires further verification because we did not recognize your device.\n\nVerification code: 482910\n\nThis code will expire in 15 minutes. If you did not attempt to sign in, please update your password immediately.".to_owned(),
            html_body: Some(r#"<div style="font-family:-apple-system,sans-serif;max-width:560px;line-height:1.6">
                <h2 style="margin-bottom:8px">Verify your device</h2>
                <p>A sign in attempt requires further verification because we did not recognize your device.</p>
                <div style="background:rgba(10,132,255,0.10);border:1px solid rgba(10,132,255,0.25);border-radius:10px;padding:16px;text-align:center;margin:20px 0">
                  <div style="font-size:12px;opacity:0.7;margin-bottom:4px">VERIFICATION CODE</div>
                  <div style="font-size:28px;font-weight:700;letter-spacing:6px;font-family:ui-monospace,monospace">482910</div>
                </div>
                <p style="font-size:13px;opacity:0.75">Expires in 15 minutes. Location: Shanghai, CN · macOS Safari.</p>
            </div>"#.to_owned()),
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: Some("482910".to_owned()),
            otp_service: Some("GitHub".to_owned()),
            is_automated: true,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: Some(
                "mx.google.com; spf=pass; dkim=pass; dmarc=pass".to_owned(),
            ),
            reply_to: None,
            raw_size: 2048,
        },
        UpsertMessageInput {
            id: MessageId::new("work:INBOX:201"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(201),
            message_id_header: Some("<design-review-3@studio.example.com>".to_owned()),
            thread_id: "thread-design-review".to_owned(),
            in_reply_to: Some("<design-review-2@studio.example.com>".to_owned()),
            references: vec!["<design-review-1@studio.example.com>".to_owned(), "<design-review-2@studio.example.com>".to_owned()],
            subject: "Re: Plume macOS 原生客户端视觉与交互定稿评审".to_owned(),
            from_name: Some("林知遥".to_owned()),
            from_addr: "zhiyao.lin@studio.example.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin Feng".to_owned()), "jiabin@studio.example.com")],
            cc: vec![EmailAddress::new(Some("Product".to_owned()), "product@studio.example.com")],
            date_ts: now - 900,
            snippet: "三栏毛玻璃和验证码胶囊的质感很克制，附件是更新后的图标规范与快捷键对照表，方便的话今天下午 4 点前确认一下？".to_owned(),
            text_body: "Hi Jiabin,\n\n三栏毛玻璃和验证码胶囊的质感很克制，整体阅读节奏很舒服。\n\n附件是更新后的图标规范与快捷键对照表，有两个细节需要你拍板：\n1. 撤销发送默认窗口是否保持 5 秒（可在偏好设置调成 10 秒/20 秒）\n2. 远程追踪像素默认拦截后，是否同时在邮件顶部提供「始终信任此发件人」一键按钮\n\n方便的话今天下午 4 点前回复确认一下？\n\nBest,\n知遥".to_owned(),
            html_body: Some(r#"<div style="font-family:-apple-system,sans-serif;line-height:1.7">
                <p>Hi Jiabin,</p>
                <p>三栏毛玻璃和验证码胶囊的质感很克制，整体阅读节奏很舒服。</p>
                <p>附件是更新后的图标规范与快捷键对照表，有两个细节需要你拍板：</p>
                <ol>
                  <li>撤销发送默认窗口是否保持 <strong>5 秒</strong>（可在偏好设置调成 10 秒 / 20 秒）</li>
                  <li>远程追踪像素默认拦截后，是否同时在邮件顶部提供「<strong>始终信任此发件人</strong>」一键按钮</li>
                </ol>
                <p>方便的话今天下午 4 点前回复确认一下？</p>
                <p style="opacity:0.75">Best,<br/>知遥</p>
            </div>"#.to_owned()),
            attachments: vec![
                AttachmentMeta {
                    part_id: "0".to_owned(),
                    filename: "Plume-HIG-Checklist.txt".to_owned(),
                    content_type: "text/plain".to_owned(),
                    size_bytes: 512,
                    content_id: None,
                    is_inline: false,
                },
                AttachmentMeta {
                    part_id: "1".to_owned(),
                    filename: "Shortcuts-Reference.md".to_owned(),
                    content_type: "text/markdown".to_owned(),
                    size_bytes: 768,
                    content_id: None,
                    is_inline: false,
                },
            ],
            is_read: false,
            is_starred: true,
            is_draft: false,
            needs_reply: true,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: Some(
                "mx.google.com; spf=pass; dkim=pass; dmarc=pass".to_owned(),
            ),
            reply_to: None,
            raw_size: 4096,
        },
        UpsertMessageInput {
            id: MessageId::new("work:INBOX:200"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(200),
            message_id_header: Some("<design-review-1@studio.example.com>".to_owned()),
            thread_id: "thread-design-review".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Plume macOS 原生客户端视觉与交互定稿评审".to_owned(),
            from_name: Some("林知遥".to_owned()),
            from_addr: "zhiyao.lin@studio.example.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin Feng".to_owned()), "jiabin@studio.example.com")],
            cc: vec![],
            date_ts: now - 14_400,
            snippet: "我整理了首版 macOS SwiftUI 界面走查清单，重点关注深浅色对比度、字体层级与快捷键可达性。".to_owned(),
            text_body: "我整理了首版 macOS SwiftUI 界面走查清单，重点关注深浅色对比度、字体层级与快捷键可达性。".to_owned(),
            html_body: None,
            attachments: vec![AttachmentMeta {
                part_id: "icon-png".to_owned(),
                filename: "Plume-Icon-Preview.png".to_owned(),
                content_type: "image/png".to_owned(),
                size_bytes: demo_attachment_bytes("icon-png").2.len() as u64,
                content_id: None,
                is_inline: false,
            }],
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 1024,
        },
        UpsertMessageInput {
            id: MessageId::new("work:INBOX:202"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(202),
            message_id_header: Some("<aliyun-otp-202@aliyun.com>".to_owned()),
            thread_id: "thread-aliyun-otp".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "【阿里云】登录验证码通知".to_owned(),
            from_name: Some("阿里云安全中心".to_owned()),
            from_addr: "security@notice.aliyun.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin Feng".to_owned()), "jiabin@studio.example.com")],
            cc: vec![],
            date_ts: now - 1800,
            snippet: "您的登录验证码为：739204，5分钟内有效，请勿向他人泄露。".to_owned(),
            text_body: "尊敬的阿里云用户：\n\n您正在通过新设备登录控制台，您的登录验证码为：739204，5分钟内有效。\n如非本人操作，请及时检查账号安全设置。".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: Some("739204".to_owned()),
            otp_service: Some("阿里云".to_owned()),
            is_automated: true,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 1200,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:102"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(102),
            message_id_header: Some("<newsletter-102@designweekly.io>".to_owned()),
            thread_id: "thread-newsletter".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Interface Craft #148 — Designing Fluid Native macOS Apps".to_owned(),
            from_name: Some("Interface Craft Weekly".to_owned()),
            from_addr: "digest@designweekly.io".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 5400,
            snippet: "Why critically damped springs, optical typography sizing, and zero-latency direct manipulation define great desktop software.".to_owned(),
            text_body: "Interface Craft #148\n\nThis week we explore why critically damped springs, optical typography sizing, and zero-latency direct manipulation define great desktop software.\n\n1. Kill input latency before polishing transitions\n2. Use translucency to encode spatial hierarchy, never decoration\n3. Protect user privacy by blocking remote tracking pixels by default.".to_owned(),
            html_body: Some(r#"<div style="font-family:-apple-system,sans-serif;max-width:600px;line-height:1.65">
                <h2>Interface Craft #148</h2>
                <p>This week we explore why critically damped springs, optical typography sizing, and zero-latency direct manipulation define great desktop software.</p>
                <img src="https://cdn.designweekly.io/issues/148/hero.jpg" width="520" height="200" />
                <ul>
                  <li><strong>Kill input latency</strong> before polishing transitions</li>
                  <li><strong>Use translucency</strong> to encode spatial hierarchy, never decoration</li>
                  <li><strong>Protect privacy</strong> by blocking remote tracking pixels by default</li>
                </ul>
                <img src="https://track.designweekly.io/open/pixel.gif?u=demo" width="1" height="1" />
            </div>"#.to_owned()),
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: Some("https://designweekly.io/unsubscribe?issue=148".to_owned()),
            list_unsubscribe_mailto: Some("mailto:unsubscribe@designweekly.io?subject=unsubscribe".to_owned()),
            list_unsubscribe_post: true,
            authentication_results: None,
            reply_to: None,
            raw_size: 3200,
        },
        UpsertMessageInput {
            id: MessageId::new("icloud:INBOX:301"),
            account_id: AccountId::new("icloud"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(301),
            message_id_header: Some("<apple-otp-301@id.apple.com>".to_owned()),
            thread_id: "thread-apple-otp".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Verify your Apple Account".to_owned(),
            from_name: Some("Apple".to_owned()),
            from_addr: "appleid@id.apple.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@icloud.com")],
            cc: vec![],
            date_ts: now - 7200,
            snippet: "Enter this verification code to continue: 839201".to_owned(),
            text_body: "Dear Jiabin,\n\nEnter this verification code to continue signing in to your Apple Account:\n\n839201\n\nIf you didn't request this code, you can safely ignore this email.".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: Some("839201".to_owned()),
            otp_service: Some("Apple".to_owned()),
            is_automated: true,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 1100,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:103"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(103),
            message_id_header: Some("<alex-dinner-103@gmail.com>".to_owned()),
            thread_id: "thread-alex-dinner".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "周末徒步 + 咖啡路线确认".to_owned(),
            from_name: Some("Alex Chen".to_owned()),
            from_addr: "alex.chen@gmail.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 10_800,
            snippet: "周六上午 9 点出发来得及吗？我们可以在山脚那家手冲馆集合，顺便聊聊你的新 Rust 项目。".to_owned(),
            text_body: "Hi Jiabin,\n\n周六上午 9 点出发来得及吗？我们可以在山脚那家手冲馆集合，顺便聊聊你的新 Rust 邮件客户端项目。\n\n看到后回我一声~\nAlex".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: true,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 980,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:104"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(104),
            message_id_header: Some("<promo-104@navicat.com.cn>".to_owned()),
            thread_id: "thread-promo-navicat".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Navicat 年末感恩大促｜永久授权新购限时 7 折".to_owned(),
            from_name: Some("Navicat 市场活动".to_owned()),
            from_addr: "offers@marketing.navicat.com.cn".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 3000,
            snippet: "年末限时优惠火热开启，新购永久授权立享 7 折特惠，立即抢购！如不想再收到此类邮件请退订。".to_owned(),
            text_body: "Navicat 年末感恩大促\n\n限时优惠火热开启，永久授权新购立享 7 折特惠，立减 500 元，立即抢购！\n\n如不想再收到此类促销邮件，可点击退订。".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: Some("https://marketing.navicat.com.cn/email/preferences".to_owned()),
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 1500,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:105"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(105),
            message_id_header: Some("<promo-105@store.example.com>".to_owned()),
            thread_id: "thread-promo-desk".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Flash Sale: 35% OFF Minimalist Desk Accessories".to_owned(),
            from_name: Some("Atelier Goods".to_owned()),
            from_addr: "deals@promo.ateliergoods.io".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 6000,
            snippet: "Exclusive offer: use promo code DESK35 at checkout before the sale ends tonight. Unsubscribe anytime.".to_owned(),
            text_body: "Flash Sale — 35% OFF\n\nShop now and use promo code DESK35 before midnight for free shipping.\n\nUnsubscribe or manage your email preferences.".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: Some("https://ateliergoods.io/unsubscribe?campaign=desk35".to_owned()),
            list_unsubscribe_mailto: Some("mailto:optout@ateliergoods.io".to_owned()),
            list_unsubscribe_post: true,
            authentication_results: None,
            reply_to: None,
            raw_size: 1320,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:106"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(106),
            message_id_header: Some("<cw-106@cloudweekly.example>".to_owned()),
            thread_id: "thread-cw-106".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Cloud Weekly #214 — Zero-Downtime SQLite WAL Sharding & Edge KV".to_owned(),
            from_name: Some("Cloud Weekly".to_owned()),
            from_addr: "digest@cloudweekly.example".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            // Keep clearly outside the default 48h briefing window so clock-second
            // boundaries right after seeding cannot flip candidate inclusion.
            date_ts: now - (2 * 86_400 + 3_600),
            snippet: "Top stories: running SQLite WAL at the edge, Rust async cancellation pitfalls, and FinOps benchmarks.".to_owned(),
            text_body: "Cloud Weekly #214\n\nTop stories this week:\n1. Zero-downtime SQLite WAL replication patterns\n2. Avoiding async cancellation bugs in Rust network services\n3. 2026 ARM64 spot instance cost benchmarks.\n\nUnsubscribe anytime with one click.".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: Some("https://cloudweekly.example/unsubscribe?token=cw-214".to_owned()),
            list_unsubscribe_mailto: Some("mailto:unsub@cloudweekly.example?subject=unsubscribe".to_owned()),
            list_unsubscribe_post: true,
            authentication_results: None,
            reply_to: None,
            raw_size: 1850,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:107"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(107),
            message_id_header: Some("<cw-107@cloudweekly.example>".to_owned()),
            thread_id: "thread-cw-107".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Cloud Weekly #213 — OpenTelemetry Cost Traps & eBPF Tracing".to_owned(),
            from_name: Some("Cloud Weekly".to_owned()),
            from_addr: "digest@cloudweekly.example".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 7 * 86_400,
            snippet: "Why high-cardinality trace labels blow up observability bills and how eBPF tail sampling helps.".to_owned(),
            text_body: "Cloud Weekly #213\n\nWhy high-cardinality trace labels blow up observability bills and how eBPF tail sampling cuts ingestion by 60%.\n\nUnsubscribe anytime with one click.".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: Some("https://cloudweekly.example/unsubscribe?token=cw-213".to_owned()),
            list_unsubscribe_mailto: Some("mailto:unsub@cloudweekly.example?subject=unsubscribe".to_owned()),
            list_unsubscribe_post: true,
            authentication_results: None,
            reply_to: None,
            raw_size: 1790,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:108"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(108),
            message_id_header: Some("<cw-108@cloudweekly.example>".to_owned()),
            thread_id: "thread-cw-108".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Cloud Weekly #212 — Container Cold Starts Under 80ms".to_owned(),
            from_name: Some("Cloud Weekly".to_owned()),
            from_addr: "digest@cloudweekly.example".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 12 * 86_400,
            snippet: "Lazy-loading OCI layers, Firecracker snapshot restore, and practical cold-start profiling.".to_owned(),
            text_body: "Cloud Weekly #212\n\nLazy-loading OCI layers, Firecracker snapshot restore, and practical cold-start profiling.\n\nUnsubscribe anytime with one click.".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: Some("https://cloudweekly.example/unsubscribe?token=cw-212".to_owned()),
            list_unsubscribe_mailto: Some("mailto:unsub@cloudweekly.example?subject=unsubscribe".to_owned()),
            list_unsubscribe_post: true,
            authentication_results: None,
            reply_to: None,
            raw_size: 1740,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:109"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(109),
            message_id_header: Some("<phish-109@xn--pypal-4ve.example>".to_owned()),
            thread_id: "thread-phish-109".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Action Required: Unusual PayPal Sign-In Detected".to_owned(),
            from_name: Some("PayPal Security".to_owned()),
            from_addr: "alert@xn--pypal-4ve.example".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 2400,
            snippet: "We noticed an unusual sign-in attempt on your PayPal account. Verify your identity within 24 hours to avoid temporary suspension.".to_owned(),
            text_body: "PayPal Security Notice\n\nWe noticed an unusual sign-in attempt on your PayPal account from an unrecognized browser.\n\nPlease verify your identity immediately at https://www.paypal.com/security/verify to prevent account limitation.".to_owned(),
            html_body: Some(r#"<div style="font-family:-apple-system,sans-serif;max-width:560px;line-height:1.6">
                <h2 style="margin-bottom:8px">Unusual Sign-In Detected</h2>
                <p>We noticed a sign-in attempt on your PayPal account from an unrecognized device. To protect your balance, please confirm your account details within 24 hours.</p>
                <p style="margin:18px 0">
                  <a href="https://evil-verify.example/auth/login">https://www.paypal.com/security/verify</a>
                </p>
                <p style="font-size:13px;opacity:0.75">If you do not verify your account promptly, access may be temporarily restricted.</p>
                <img src="https://track.evil-verify.example/open/pixel.gif?id=901" width="1" height="1" />
                <img src="https://pixel.analytics-evil.example/beacon.png" width="1" height="1" />
            </div>"#.to_owned()),
            attachments: vec![],
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: Some(
                "mx.google.com; spf=fail (sender IP unauthorized); dkim=fail; dmarc=fail (p=REJECT)"
                    .to_owned(),
            ),
            reply_to: Some("verify-collect@free-mail.example".to_owned()),
            raw_size: 2380,
        },
        UpsertMessageInput {
            id: MessageId::new("work:INBOX:206"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(206),
            message_id_header: Some("<ci-206@github.com>".to_owned()),
            thread_id: "thread-ci-206".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "[plume-mail] Run failed: CI - main (7f3a1c2)".to_owned(),
            from_name: Some("GitHub Actions".to_owned()),
            from_addr: "notifications@github.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin Feng".to_owned()), "jiabin@studio.example.com")],
            cc: vec![],
            date_ts: now - 4200,
            snippet: "CI workflow run failed on branch main. View workflow run for cargo test logs.".to_owned(),
            text_body: "[plume-mail] CI workflow run failed on branch main.\n\nView workflow run: https://github.com/plume-mail/actions/runs/1042".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 1120,
        },
        UpsertMessageInput {
            id: MessageId::new("work:INBOX:203"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(203),
            message_id_header: Some("<snoozed-203@vendor.io>".to_owned()),
            thread_id: "thread-snoozed".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Q1 Cloud Infrastructure Renewal Quote".to_owned(),
            from_name: Some("CloudOps Billing".to_owned()),
            from_addr: "billing@cloudops.io".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin Feng".to_owned()), "jiabin@studio.example.com")],
            cc: vec![],
            date_ts: now - 86_400,
            snippet: "Attached is your Q1 dedicated ARM64 cluster renewal quote. Snoozed until tomorrow morning.".to_owned(),
            text_body: "Hello,\n\nPlease review the attached Q1 renewal quote for your ARM64 nodes before Friday.\n\nRegards,\nCloudOps".to_owned(),
            html_body: None,
            attachments: vec![AttachmentMeta {
                part_id: "cloudops-invoice-pdf".to_owned(),
                filename: "CloudOps-Q1-Invoice-2026.pdf".to_owned(),
                content_type: "application/pdf".to_owned(),
                size_bytes: demo_attachment_bytes("cloudops-invoice-pdf").2.len() as u64,
                content_id: None,
                is_inline: false,
            }],
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: Some(now + 43_200),
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 1400,
        },
        UpsertMessageInput {
            id: MessageId::new("work:Sent:204"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("Sent"),
            uid: MessageUid(204),
            message_id_header: Some("<followup-204@studio.example.com>".to_owned()),
            thread_id: "thread-followup".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "API Contract Proposal for External Agents".to_owned(),
            from_name: Some("Jiabin Feng".to_owned()),
            from_addr: "jiabin@studio.example.com".to_owned(),
            to: vec![EmailAddress::new(Some("David".to_owned()), "david@partner.dev")],
            cc: vec![],
            date_ts: now - 172_800,
            snippet: "Hi David, sharing the JSON-RPC + SSE contract for Plume daemon integration. Let me know your thoughts.".to_owned(),
            text_body: "Hi David,\n\nSharing the JSON-RPC + SSE contract for Plume daemon integration. Let me know if the bearer auth and idempotency key model works for your agents.\n\nBest,\nJiabin".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: Some(now + 86_400),
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 1024,
        },
        UpsertMessageInput {
            id: MessageId::new("work:Drafts:205"),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("Drafts"),
            uid: MessageUid(205),
            message_id_header: Some("<draft-205@studio.example.com>".to_owned()),
            thread_id: "thread-draft-205".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Plume v0.1 Release Notes (Draft)".to_owned(),
            from_name: Some("Jiabin Feng".to_owned()),
            from_addr: "jiabin@studio.example.com".to_owned(),
            to: vec![EmailAddress::new(Some("Team".to_owned()), "team@studio.example.com")],
            cc: vec![],
            date_ts: now - 3600,
            snippet: "Highlights: Rust Actor daemon (~10MB RAM), Native macOS SwiftUI client, OTP auto-copy, Undo Send & Snooze.".to_owned(),
            text_body: "Highlights:\n- Rust Actor-per-Account daemon (~10MB RAM)\n- Native macOS SwiftUI client with Liquid Glass vibrancy\n- Instant verification code extraction & one-click copy\n- Undo Send, Scheduled Send, Snooze, Needs Reply & Agent CLI.".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: true,
            is_starred: false,
            is_draft: true,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 800,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:110"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(110),
            message_id_header: Some("<stripe-receipt-110@stripe.com>".to_owned()),
            thread_id: "thread-stripe-receipt-110".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Your Stripe receipt for December 2026".to_owned(),
            from_name: Some("Stripe Billing".to_owned()),
            from_addr: "billing@stripe.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 3900,
            snippet: "Thank you for your payment of $49.00. Your PDF receipt and Q4 release archive are attached.".to_owned(),
            text_body: "Stripe Receipt #2026-1208\n\nAmount paid: $49.00 USD\nDate paid: December 2026\nPayment method: Visa ending in 4242\n\nYour PDF receipt and Q4 release assets archive are attached for your records.".to_owned(),
            html_body: None,
            attachments: vec![
                AttachmentMeta {
                    part_id: "stripe-receipt-pdf".to_owned(),
                    filename: "Stripe-Receipt-2026-12.pdf".to_owned(),
                    content_type: "application/pdf".to_owned(),
                    size_bytes: demo_attachment_bytes("stripe-receipt-pdf").2.len() as u64,
                    content_id: None,
                    is_inline: false,
                },
                AttachmentMeta {
                    part_id: "release-zip".to_owned(),
                    filename: "Q4-Release-Assets.zip".to_owned(),
                    content_type: "application/zip".to_owned(),
                    size_bytes: demo_attachment_bytes("release-zip").2.len() as u64,
                    content_id: None,
                    is_inline: false,
                },
            ],
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: Some(
                "mx.google.com; spf=pass; dkim=pass; dmarc=pass".to_owned(),
            ),
            reply_to: None,
            raw_size: 2640,
        },
        UpsertMessageInput {
            id: MessageId::new("gmail:INBOX:111"),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(111),
            message_id_header: Some("<photonpay-terms-111@service.photonpay.com>".to_owned()),
            thread_id: "thread-photonpay-terms-111".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "光子易协议更新通知".to_owned(),
            from_name: Some("PhotonPay".to_owned()),
            from_addr: "noreply@service.photonpay.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com")],
            cc: vec![],
            date_ts: now - 3500,
            snippet: "感谢您一直以来对我们服务的信任与支持。本次协议更新将于 2027年1月5日 正式生效，请及时查阅。".to_owned(),
            text_body: "尊敬的光子易会员：\n\n感谢您一直以来对我们服务的信任与支持。我们对《光子易主服务协议》及《光子易发卡服务专项协议》进行了修订与更新。\n\n本次协议更新将于 2027年1月5日 正式生效。如有疑问，请联系官方客服 400-859-9576。".to_owned(),
            html_body: Some(r#"<div style="font-family:-apple-system,'PingFang SC',sans-serif;max-width:600px;color:#0F2342;background:#FFFFFF;padding:8px 4px">
                <div style="display:flex;justify-content:space-between;align-items:center;padding:12px 0 18px 0;border-bottom:1px solid #E5EAF2">
                  <div style="font-weight:700;font-size:18px;color:#0B1F3A;letter-spacing:0.5px">PHOTON PAY · 光子易全球支付</div>
                  <div style="font-size:12px;color:#2E5BFF">www.photonpay.com</div>
                </div>
                <p style="font-weight:600;color:#111827;margin-top:20px">尊敬的光子易会员：</p>
                <p style="color:#1E293B;line-height:1.75">感谢您一直以来对我们服务的信任与支持。为了进一步提升服务质量，保障您的合法权益，我们对现有的 <a href="https://www.photonpay.com/terms" style="color:#2563EB">《光子易主服务协议》</a> 及 <a href="https://www.photonpay.com/card-terms" style="color:#2563EB">《光子易发卡服务专项协议》</a> 进行了修订与更新。</p>
                <p style="color:#1E293B;line-height:1.75">本次协议更新将于 <strong style="color:#0F172A">2027年1月5日</strong> 正式生效。请您仔细阅读更新后的协议条款。</p>
                <div style="margin-top:22px;padding:16px 18px;border-radius:10px;background-color:#F4F7FF;background-image:url('data:image/svg+xml,%3Csvg xmlns=%22http://www.w3.org/2000/svg%22 width=%22400%22 height=%2290%22%3E%3Crect width=%22400%22 height=%2290%22 fill=%22%23F6F8FC%22/%3E%3Ccircle cx=%22360%22 cy=%2268%22 r=%2252%22 fill=%22%23E4ECFF%22/%3E%3C/svg%3E');background-repeat:no-repeat;background-position:right bottom;color:#1F2937">
                  <div>如果您有任何疑问，欢迎点击 <a href="https://www.photonpay.com/support" style="color:#0284C7">官方客服</a> 与我们联系。</div>
                  <div style="margin-top:4px;color:#0F2342">或致电 中国(大陆) +86 400 859 9576，我们将竭诚为您服务！</div>
                </div>
            </div>"#.to_owned()),
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: Some(
                "mx.google.com; spf=pass; dkim=pass; dmarc=pass".to_owned(),
            ),
            reply_to: None,
            raw_size: 2800,
        },
        UpsertMessageInput {
            id: MessageId::new("icloud:INBOX:302"),
            account_id: AccountId::new("icloud"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(302),
            message_id_header: Some("<apple-ship-302@orders.apple.com>".to_owned()),
            thread_id: "thread-apple-ship-302".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Apple Studio Display 订单发货通知".to_owned(),
            from_name: Some("Apple Store".to_owned()),
            from_addr: "shipping_notification@orders.apple.com".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@icloud.com")],
            cc: vec![],
            date_ts: now - 3200,
            snippet: "您的订单已由顺丰速运发出，运单号 SF1482903371625，预计明日送达。".to_owned(),
            text_body: "尊敬的客户：\n\n您订购的 Apple Studio Display 已于今日发出。\n\n承运商：顺丰速运 (SF Express)\n运单号：SF1482903371625\n状态：运输中（预计明日 18:00 前送达）\n订单号：W928374615\n".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: Some(
                "mx.icloud.com; spf=pass; dkim=pass; dmarc=pass".to_owned(),
            ),
            reply_to: None,
            raw_size: 1620,
        },
        UpsertMessageInput {
            id: MessageId::new("icloud:INBOX:303"),
            account_id: AccountId::new("icloud"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(303),
            message_id_header: Some("<ana-flight-303@ana.co.jp>".to_owned()),
            thread_id: "thread-ana-flight-303".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Flight Confirmation NH860 PVG → HND (Booking Ref: PL9K4M)".to_owned(),
            from_name: Some("ANA Reservations".to_owned()),
            from_addr: "reservations@ana.co.jp".to_owned(),
            to: vec![EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@icloud.com")],
            cc: vec![],
            date_ts: now - 2900,
            snippet: "Your flight NH860 from Shanghai Pudong (PVG) to Tokyo Haneda (HND) is confirmed. Confirmation code: PL9K4M.".to_owned(),
            text_body: "ANA Flight Itinerary Confirmation\n\nFlight: NH860\nRoute: PVG -> HND\nDeparture: 2027-01-12 09:45\nArrival: 2027-01-12 13:30\nBooking Reference: PL9K4M\nPassenger: JIABIN FENG\nHotel Check-in: Park Hyatt Tokyo, 2027-01-12 15:00\n".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: Some(
                "mx.icloud.com; spf=pass; dkim=pass; dmarc=pass".to_owned(),
            ),
            reply_to: None,
            raw_size: 1740,
        },
    ];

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

    Ok(())
}

async fn seed_demo_security_policies_and_stats_if_empty(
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

pub fn demo_attachment_bytes(part_id: &str) -> (String, String, Vec<u8>) {
    match part_id {
        "0" => (
            "Plume-HIG-Checklist.txt".to_owned(),
            "text/plain".to_owned(),
            b"Plume macOS HIG Checklist:\n1. 3-column NavigationSplitView with native vibrancy\n2. Critically damped springs (dampingFraction: 1.0)\n3. Remote tracking pixels blocked by default\n4. One-click OTP copy from list, detail, and MenuBarExtra\n".to_vec(),
        ),
        "stripe-receipt-pdf" => (
            "Stripe-Receipt-2026-12.pdf".to_owned(),
            "application/pdf".to_owned(),
            build_minimal_pdf(
                "Stripe Receipt #2026-1208",
                &[
                    "Billed to: Jiabin (jiabin@gmail.com)",
                    "Date: December 2026",
                    "Plan: Plume Cloud Pro (Monthly)",
                    "Amount Paid: $49.00 USD",
                    "Payment Method: Visa **** 4242",
                    "Status: Paid in full",
                ],
            ),
        ),
        "cloudops-invoice-pdf" => (
            "CloudOps-Q1-Invoice-2026.pdf".to_owned(),
            "application/pdf".to_owned(),
            build_minimal_pdf(
                "CloudOps Q1 Infrastructure Invoice",
                &[
                    "Customer: Plume Studio (jiabin@studio.example.com)",
                    "Invoice No: CO-2026-Q1-0092",
                    "Cluster: Dedicated ARM64 Production Nodes (4x)",
                    "Billing Period: Jan 1, 2026 - Mar 31, 2026",
                    "Total Due: $1,280.00 USD",
                ],
            ),
        ),
        "icon-png" => (
            "Plume-Icon-Preview.png".to_owned(),
            "image/png".to_owned(),
            build_minimal_png(64, 64),
        ),
        "release-zip" => (
            "Q4-Release-Assets.zip".to_owned(),
            "application/zip".to_owned(),
            build_minimal_zip(
                "README.txt",
                b"Plume Mail Q4 Release Assets\n\nIncludes signed macOS build metadata, HIG icon exports, and changelog notes.\n",
            ),
        ),
        "invite-ics" => (
            "invite.ics".to_owned(),
            "text/calendar; method=REQUEST; charset=UTF-8".to_owned(),
            build_demo_invite_ics(),
        ),
        _ => (
            "Shortcuts-Reference.md".to_owned(),
            "text/markdown".to_owned(),
            b"# Plume Keyboard Shortcuts\n\n- `Cmd+N`: Compose\n- `Cmd+K`: Command Palette\n- `J / K`: Next / Previous Message\n- `E`: Archive\n- `S`: Snooze\n- `U`: Toggle Read\n- `/`: Focus Search\n".to_vec(),
        ),
    }
}

fn escape_pdf_string(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    for ch in input.chars() {
        match ch {
            '\\' => out.push_str("\\\\"),
            '(' => out.push_str("\\("),
            ')' => out.push_str("\\)"),
            c if c.is_ascii() => out.push(c),
            _ => out.push('?'),
        }
    }
    out
}

fn build_minimal_pdf(title: &str, lines: &[&str]) -> Vec<u8> {
    let mut stream = format!(
        "BT\n/F1 18 Tf\n56 720 Td\n({}) Tj\n/F1 12 Tf\n0 -28 Td\n",
        escape_pdf_string(title)
    );
    for (idx, line) in lines.iter().enumerate() {
        if idx > 0 {
            stream.push_str("0 -18 Td\n");
        }
        stream.push_str(&format!("({}) Tj\n", escape_pdf_string(line)));
    }
    stream.push_str("ET\n");

    let objects = [
        "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n".to_owned(),
        "2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n".to_owned(),
        "3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>\nendobj\n".to_owned(),
        "4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n".to_owned(),
        format!(
            "5 0 obj\n<< /Length {} >>\nstream\n{}endstream\nendobj\n",
            stream.len(),
            stream
        ),
    ];

    let mut pdf = Vec::new();
    pdf.extend_from_slice(b"%PDF-1.4\n");

    let mut offsets = Vec::with_capacity(objects.len());
    for obj in &objects {
        offsets.push(pdf.len());
        pdf.extend_from_slice(obj.as_bytes());
    }

    let xref_offset = pdf.len();
    pdf.extend_from_slice(format!("xref\n0 {}\n", objects.len() + 1).as_bytes());
    pdf.extend_from_slice(b"0000000000 65535 f \n");
    for off in offsets {
        pdf.extend_from_slice(format!("{off:010} 00000 n \n").as_bytes());
    }
    pdf.extend_from_slice(
        format!(
            "trailer\n<< /Size {} /Root 1 0 R >>\nstartxref\n{}\n%%EOF\n",
            objects.len() + 1,
            xref_offset
        )
        .as_bytes(),
    );
    pdf
}

fn crc32_ieee(data: &[u8]) -> u32 {
    let mut crc: u32 = 0xFFFF_FFFF;
    for &byte in data {
        crc ^= u32::from(byte);
        for _ in 0..8 {
            if crc & 1 != 0 {
                crc = (crc >> 1) ^ 0xEDB8_8320;
            } else {
                crc >>= 1;
            }
        }
    }
    !crc
}

fn adler32(data: &[u8]) -> u32 {
    const MOD_ADLER: u32 = 65521;
    let mut a: u32 = 1;
    let mut b: u32 = 0;
    for &byte in data {
        a = (a + u32::from(byte)) % MOD_ADLER;
        b = (b + a) % MOD_ADLER;
    }
    (b << 16) | a
}

fn push_png_chunk(out: &mut Vec<u8>, chunk_type: &[u8; 4], payload: &[u8]) {
    out.extend_from_slice(&(payload.len() as u32).to_be_bytes());
    let crc_start = out.len();
    out.extend_from_slice(chunk_type);
    out.extend_from_slice(payload);
    let crc = crc32_ieee(&out[crc_start..]);
    out.extend_from_slice(&crc.to_be_bytes());
}

fn zlib_store(raw: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(raw.len() + 16);
    out.push(0x78);
    out.push(0x01);

    let mut pos = 0;
    while pos < raw.len() {
        let chunk_len = (raw.len() - pos).min(65535);
        let is_final = pos + chunk_len == raw.len();
        out.push(if is_final { 0x01 } else { 0x00 });
        let len_u16 = chunk_len as u16;
        out.extend_from_slice(&len_u16.to_le_bytes());
        out.extend_from_slice(&(!len_u16).to_le_bytes());
        out.extend_from_slice(&raw[pos..pos + chunk_len]);
        pos += chunk_len;
    }
    if raw.is_empty() {
        out.extend_from_slice(&[0x01, 0x00, 0x00, 0xFF, 0xFF]);
    }
    out.extend_from_slice(&adler32(raw).to_be_bytes());
    out
}

fn build_minimal_png(width: u32, height: u32) -> Vec<u8> {
    let mut raw = Vec::with_capacity((height * (1 + width * 4)) as usize);
    for y in 0..height {
        raw.push(0x00); // Filter type 0 (None)
        for x in 0..width {
            let r = (36 + (x * 48 / width.max(1))) as u8;
            let g = (94 + (y * 62 / height.max(1))) as u8;
            let b = 228u8;
            let a = 255u8;
            raw.extend_from_slice(&[r, g, b, a]);
        }
    }

    let mut ihdr = Vec::with_capacity(13);
    ihdr.extend_from_slice(&width.to_be_bytes());
    ihdr.extend_from_slice(&height.to_be_bytes());
    ihdr.push(8); // bit depth
    ihdr.push(6); // RGBA
    ihdr.push(0); // compression
    ihdr.push(0); // filter
    ihdr.push(0); // interlace

    let idat = zlib_store(&raw);

    let mut png = Vec::with_capacity(64 + idat.len());
    png.extend_from_slice(b"\x89PNG\r\n\x1a\n");
    push_png_chunk(&mut png, b"IHDR", &ihdr);
    push_png_chunk(&mut png, b"IDAT", &idat);
    push_png_chunk(&mut png, b"IEND", &[]);
    png
}

fn build_minimal_zip(filename: &str, content: &[u8]) -> Vec<u8> {
    let name_bytes = filename.as_bytes();
    let crc = crc32_ieee(content);
    let size = content.len() as u32;
    let name_len = name_bytes.len() as u16;

    let mut zip = Vec::new();
    let local_header_offset = zip.len() as u32;

    // Local file header
    zip.extend_from_slice(b"PK\x03\x04");
    zip.extend_from_slice(&20u16.to_le_bytes()); // version needed
    zip.extend_from_slice(&0u16.to_le_bytes()); // flags
    zip.extend_from_slice(&0u16.to_le_bytes()); // compression: stored
    zip.extend_from_slice(&0u16.to_le_bytes()); // mod time
    zip.extend_from_slice(&0u16.to_le_bytes()); // mod date
    zip.extend_from_slice(&crc.to_le_bytes());
    zip.extend_from_slice(&size.to_le_bytes());
    zip.extend_from_slice(&size.to_le_bytes());
    zip.extend_from_slice(&name_len.to_le_bytes());
    zip.extend_from_slice(&0u16.to_le_bytes()); // extra len
    zip.extend_from_slice(name_bytes);
    zip.extend_from_slice(content);

    // Central directory header
    let cd_offset = zip.len() as u32;
    zip.extend_from_slice(b"PK\x01\x02");
    zip.extend_from_slice(&20u16.to_le_bytes()); // version made by
    zip.extend_from_slice(&20u16.to_le_bytes()); // version needed
    zip.extend_from_slice(&0u16.to_le_bytes()); // flags
    zip.extend_from_slice(&0u16.to_le_bytes()); // compression: stored
    zip.extend_from_slice(&0u16.to_le_bytes()); // mod time
    zip.extend_from_slice(&0u16.to_le_bytes()); // mod date
    zip.extend_from_slice(&crc.to_le_bytes());
    zip.extend_from_slice(&size.to_le_bytes());
    zip.extend_from_slice(&size.to_le_bytes());
    zip.extend_from_slice(&name_len.to_le_bytes());
    zip.extend_from_slice(&0u16.to_le_bytes()); // extra len
    zip.extend_from_slice(&0u16.to_le_bytes()); // comment len
    zip.extend_from_slice(&0u16.to_le_bytes()); // disk number
    zip.extend_from_slice(&0u16.to_le_bytes()); // internal attrs
    zip.extend_from_slice(&0u32.to_le_bytes()); // external attrs
    zip.extend_from_slice(&local_header_offset.to_le_bytes());
    zip.extend_from_slice(name_bytes);
    let cd_size = (zip.len() as u32) - cd_offset;

    // End of central directory record
    zip.extend_from_slice(b"PK\x05\x06");
    zip.extend_from_slice(&0u16.to_le_bytes()); // disk number
    zip.extend_from_slice(&0u16.to_le_bytes()); // start disk
    zip.extend_from_slice(&1u16.to_le_bytes()); // entries on disk
    zip.extend_from_slice(&1u16.to_le_bytes()); // total entries
    zip.extend_from_slice(&cd_size.to_le_bytes());
    zip.extend_from_slice(&cd_offset.to_le_bytes());
    zip.extend_from_slice(&0u16.to_le_bytes()); // comment len

    zip
}

fn build_demo_invite_ics() -> Vec<u8> {
    let now_utc = time::OffsetDateTime::now_utc();
    let shanghai_offset =
        time::UtcOffset::from_hms(8, 0, 0).unwrap_or(time::UtcOffset::UTC);
    let tomorrow = (now_utc.to_offset(shanghai_offset) + time::Duration::days(1)).date();
    let y = tomorrow.year();
    let m = u8::from(tomorrow.month());
    let d = tomorrow.day();
    let dtstart = format!("{y:04}{m:02}{d:02}T140000");
    let dtend = format!("{y:04}{m:02}{d:02}T150000");

    let stamp_date = now_utc.date();
    let dtstamp = format!(
        "{:04}{:02}{:02}T{:02}{:02}{:02}Z",
        stamp_date.year(),
        u8::from(stamp_date.month()),
        stamp_date.day(),
        now_utc.hour(),
        now_utc.minute(),
        now_utc.second()
    );

    let ics = [
        "BEGIN:VCALENDAR".to_owned(),
        "VERSION:2.0".to_owned(),
        "PRODID:-//Plume Studio//Calendar//EN".to_owned(),
        "METHOD:REQUEST".to_owned(),
        "X-WR-TIMEZONE:Asia/Shanghai".to_owned(),
        "BEGIN:VEVENT".to_owned(),
        "UID:demo-q1-arch-review-2026@studio.example.com".to_owned(),
        format!("DTSTAMP:{dtstamp}"),
        format!("DTSTART;TZID=Asia/Shanghai:{dtstart}"),
        format!("DTEND;TZID=Asia/Shanghai:{dtend}"),
        "SUMMARY:Q1 产品架构评审会 / Q1 Architecture Review".to_owned(),
        "DESCRIPTION:议程：\\n1. Rust 异步同步内核与本地 SQLite WAL 架构回顾\\n2. 自定义彩色标签与日历邀请解析方案确认\\n3. macOS 原生界面性能与发版节奏\\n\\nZoom: https://zoom.us/j/98765432100".to_owned(),
        "LOCATION:上海研发中心 5F 望江厅 / Zoom".to_owned(),
        "URL:https://zoom.us/j/98765432100".to_owned(),
        "ORGANIZER;CN=Lin Zhiyao:mailto:zhiyao.lin@studio.example.com".to_owned(),
        "ATTENDEE;CN=\"Jiabin Feng\";ROLE=REQ-PARTICIPANT;PARTSTAT=NEEDS-ACTION:mailto:jiabin@studio.example.com".to_owned(),
        "ATTENDEE;CN=\"Alex Chen\";ROLE=REQ-PARTICIPANT;PARTSTAT=ACCEPTED:mailto:alex.chen@gmail.com".to_owned(),
        "ATTENDEE;CN=\"David Wu\";ROLE=OPT-PARTICIPANT;PARTSTAT=TENTATIVE:mailto:david@partner.dev".to_owned(),
        "RRULE:FREQ=WEEKLY;BYDAY=TH".to_owned(),
        "STATUS:CONFIRMED".to_owned(),
        "SEQUENCE:1".to_owned(),
        "END:VEVENT".to_owned(),
        "END:VCALENDAR".to_owned(),
    ]
    .join("\r\n")
        + "\r\n";

    ics.into_bytes()
}

async fn seed_demo_ai_cache_if_empty(store: &Store) -> Result<(), plume_store::StoreError> {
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
async fn seed_demo_offline_queue_if_empty(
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
        last_error: Some(
            "IMAP connection reset by peer (p99-imap.mail.me.com:993)".to_owned(),
        ),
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

/// Seeds realistic demo cached attachment files (two older than 30 days, two recent)
/// so Storage & Cache diagnostics and Prune Cache work interactively in `--demo` mode.
pub fn seed_demo_attachment_cache(attachment_cache_dir: &Path) {
    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let samples: [(&str, &str, usize, i64); 4] = [
        ("work", "q4-architecture-deck.pdf.cache", 520 * 1024, 48),
        ("work", "sprint-metrics-export.xlsx.cache", 280 * 1024, 3),
        ("gmail", "tokyo-itinerary-receipt.pdf.cache", 340 * 1024, 62),
        ("icloud", "studio-brand-assets.zip.cache", 190 * 1024, 5),
    ];

    for (acct, name, size, age_days) in samples {
        let dir = attachment_cache_dir.join(acct);
        if std::fs::create_dir_all(&dir).is_err() {
            continue;
        }
        let path = dir.join(name);
        if path.exists() {
            continue;
        }
        let payload = vec![0x50u8; size];
        if std::fs::write(&path, payload).is_ok() {
            let mtime = std::time::UNIX_EPOCH
                + std::time::Duration::from_secs(
                    now_ts.saturating_sub(age_days * 86_400).max(0) as u64,
                );
            if let Ok(file) = std::fs::OpenOptions::new().write(true).open(&path) {
                let _ = file.set_modified(mtime);
            }
        }
    }
}

/// Synthesizes realistic multi-account sync health entries for `--demo` mode,
/// honoring any live telemetry overrides (e.g. after the user clicks Retry).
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

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn seed_demo_security_policies_and_stats_persists_without_swallowing_errors() {
        let store = Store::open_in_memory().expect("open in-memory store");
        let now = 1_767_000_000;
        seed_demo_security_policies_and_stats_if_empty(&store, now)
            .await
            .expect("seed demo security policies and tracker stats");

        let policies = store
            .list_domain_policies(None)
            .await
            .expect("list seeded policies");
        assert_eq!(policies.len(), 3);

        let stats = store
            .get_privacy_shield_stats(5)
            .await
            .expect("get privacy shield stats");
        assert_eq!(stats.messages_scanned, 7);
        assert_eq!(stats.messages_with_trackers, 5);
        assert_eq!(stats.total_trackers_blocked, 14);

        // Idempotent when already seeded
        seed_demo_security_policies_and_stats_if_empty(&store, now + 60)
            .await
            .expect("idempotent second seed");
        assert_eq!(
            store.list_domain_policies(None).await.unwrap().len(),
            3
        );
    }

    #[tokio::test]
    async fn demo_seed_referential_integrity_and_structured_entity_coverage() {
        let store = Store::open_in_memory().expect("open in-memory store");
        seed_demo_data(&store)
            .await
            .expect("seed full demo dataset");

        // 1. Every offline queue item references an existing seeded message
        let queue = store.list_offline_mutations().await.unwrap();
        assert!(queue.total_count >= 2);
        for item in &queue.items {
            assert!(
                store
                    .get_message_summary(item.message_id.clone())
                    .await
                    .is_ok(),
                "offline queue item {} references dangling message_id {}",
                item.id,
                item.message_id
            );
        }

        // 2. Every seeded message_tracker_stats message_id exists in messages
        for expected_stat_id in [
            "gmail:INBOX:106",
            "gmail:INBOX:107",
            "gmail:INBOX:108",
            "gmail:INBOX:109",
            "gmail:INBOX:102",
            "gmail:INBOX:110",
            "work:INBOX:201",
        ] {
            assert!(
                store
                    .get_message_summary(MessageId::new(expected_stat_id))
                    .await
                    .is_ok(),
                "tracker stats message_id {expected_stat_id} must exist in demo messages"
            );
        }

        // 3. Bill (Stripe receipt), Parcel (Apple Studio Display / SF Express), and Travel (ANA NH860) exist
        let bill = store
            .get_message_detail(MessageId::new("gmail:INBOX:110"), false, false)
            .await
            .expect("bill demo message must exist");
        assert!(bill.text_body.contains("$49.00"));

        let parcel = store
            .get_message_detail(MessageId::new("icloud:INBOX:302"), false, false)
            .await
            .expect("parcel demo message icloud:INBOX:302 must exist");
        assert!(parcel.text_body.contains("SF1482903371625"));

        let travel = store
            .get_message_detail(MessageId::new("icloud:INBOX:303"), false, false)
            .await
            .expect("travel demo message icloud:INBOX:303 must exist");
        assert!(travel.text_body.contains("NH860") && travel.text_body.contains("PL9K4M"));
    }
}
