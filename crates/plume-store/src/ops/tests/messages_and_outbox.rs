use super::sample_account;
use crate::ops::*;
use crate::*;
use plume_core::*;

#[tokio::test]
async fn fts5_chinese_trigram_and_cross_folder_body_cache() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let msg_a = UpsertMessageInput {
        id: MessageId::new("work:INBOX:1"),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(1),
        message_id_header: Some("<shared-mid@example.com>".to_owned()),
        thread_id: "thread-1".to_owned(),
        in_reply_to: None,
        references: vec![],
        subject: "【阿里云】登录验证码通知".to_owned(),
        from_name: Some("阿里云".to_owned()),
        from_addr: "noreply@aliyun.com".to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts: 1_735_276_800,
        snippet: "您的验证码为 739204".to_owned(),
        text_body: "尊敬的用户，您的登录验证码为：739204，5分钟内有效。".to_owned(),
        html_body: Some(
            "<p>验证码 739204</p><img src=\"https://track.example.com/p.gif\"/>".to_owned(),
        ),
        attachments: vec![],
        is_read: false,
        is_starred: false,
        is_draft: false,
        needs_reply: false,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: Some("739204".to_owned()),
        otp_service: Some("阿里云".to_owned()),
        is_automated: false,
        list_unsubscribe_url: None,
        list_unsubscribe_mailto: None,
        list_unsubscribe_post: false,
        authentication_results: None,
        reply_to: None,
        raw_size: 1024,
    };
    store.upsert_message(msg_a).await.unwrap();

    // Same message_id_header in another folder without body reuses cached body!
    let msg_b = UpsertMessageInput {
        id: MessageId::new("work:All:99"),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new("All"),
        uid: MessageUid(99),
        message_id_header: Some("<shared-mid@example.com>".to_owned()),
        thread_id: "thread-1".to_owned(),
        in_reply_to: None,
        references: vec![],
        subject: "【阿里云】登录验证码通知".to_owned(),
        from_name: Some("阿里云".to_owned()),
        from_addr: "noreply@aliyun.com".to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts: 1_735_276_800,
        snippet: "您的验证码为 739204".to_owned(),
        text_body: String::new(),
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
        is_automated: false,
        list_unsubscribe_url: None,
        list_unsubscribe_mailto: None,
        list_unsubscribe_post: false,
        authentication_results: None,
        reply_to: None,
        raw_size: 1024,
    };
    store.upsert_message(msg_b).await.unwrap();

    // Cross-folder body cache hit
    let detail = store
        .get_message_detail(MessageId::new("work:All:99"), false, true)
        .await
        .unwrap();
    assert!(detail.text_body.contains("739204"));
    assert_eq!(detail.blocked_remote_count, 1);

    // Trust sender unblocks remote images automatically
    store
        .trust_sender("noreply@aliyun.com".to_owned())
        .await
        .unwrap();
    let detail2 = store
        .get_message_detail(MessageId::new("work:All:99"), false, true)
        .await
        .unwrap();
    assert!(detail2.sender_trusted);
    assert_eq!(detail2.blocked_remote_count, 0);

    // FTS5 trigram Chinese substring search (>= 3 chars)
    let hits = store
        .search_messages("验证码".to_owned(), None, 10)
        .await
        .unwrap();
    assert!(!hits.is_empty());

    // 2-char LIKE fallback
    let short_hits = store
        .search_messages("阿里".to_owned(), None, 10)
        .await
        .unwrap();
    assert!(!short_hits.is_empty());
}

#[tokio::test]
async fn outbox_idempotency_undo_and_snooze_expiry() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let req = SendRequest {
        account_id: AccountId::new("work"),
        idempotency_key: "idem-001".to_owned(),
        to: vec![EmailAddress::new(None, "bob@example.com")],
        cc: vec![],
        bcc: vec![],
        subject: "Hi Bob".to_owned(),
        text_body: "Hello".to_owned(),
        html_body: None,
        in_reply_to: None,
        references: vec![],
        attachments: vec![],
        undo_window_secs: Some(5),
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
    };
    let a = store.enqueue_outbox(req.clone(), 1000, 5).await.unwrap();
    let b = store.enqueue_outbox(req, 1001, 5).await.unwrap();
    assert_eq!(a.id, b.id);
    assert_eq!(a.status, OutboxStatus::UndoWindow);
    assert_eq!(a.undo_until_ts, Some(1005));

    let canceled = store.cancel_outbox(a.id, 1002).await.unwrap();
    assert_eq!(canceled.status, OutboxStatus::Canceled);

    // Scheduled send promotes at send_at_ts
    let req2 = SendRequest {
        account_id: AccountId::new("work"),
        idempotency_key: "idem-002".to_owned(),
        to: vec![EmailAddress::new(None, "bob@example.com")],
        cc: vec![],
        bcc: vec![],
        subject: "Scheduled".to_owned(),
        text_body: "Later".to_owned(),
        html_body: None,
        in_reply_to: None,
        references: vec![],
        attachments: vec![],
        undo_window_secs: None,
        send_at_ts: Some(2000),
        follow_up_after_secs: None,
        draft_uid: None,
    };
    let s = store.enqueue_outbox(req2, 1000, 5).await.unwrap();
    assert_eq!(s.status, OutboxStatus::Scheduled);
    assert!(store.promote_due_outbox(1500).await.unwrap().is_empty());
    let promoted = store.promote_due_outbox(2000).await.unwrap();
    assert_eq!(promoted.len(), 1);
    assert_eq!(promoted[0].status, OutboxStatus::Queued);
}

#[tokio::test]
async fn upsert_folders_prunes_removed_and_starred_deduplicates_gmail_copies() {
    let store = Store::open_in_memory().unwrap();
    let acct = AccountId::new("gmail");
    store
        .upsert_account(AccountConfig {
            id: acct.clone(),
            display_name: "Gmail".to_owned(),
            email: EmailAddress::new(Some("Gmail".to_owned()), "u@gmail.com"),
            color: AccountColor::Blue,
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
        })
        .await
        .unwrap();

    // Initial folders include non-selectable [Gmail]
    store
        .upsert_folders(
            acct.clone(),
            vec![
                FolderInfo {
                    account_id: acct.clone(),
                    path: FolderPath::new("INBOX"),
                    display_name: "INBOX".to_owned(),
                    special_use: SpecialUse::Inbox,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: acct.clone(),
                    path: FolderPath::new("[Gmail]"),
                    display_name: "[Gmail]".to_owned(),
                    special_use: SpecialUse::Custom,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: acct.clone(),
                    path: FolderPath::new("[Gmail]/Starred"),
                    display_name: "Starred".to_owned(),
                    special_use: SpecialUse::Flagged,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();

    // Second sync omits [Gmail] -> pruned automatically
    store
        .upsert_folders(
            acct.clone(),
            vec![
                FolderInfo {
                    account_id: acct.clone(),
                    path: FolderPath::new("INBOX"),
                    display_name: "INBOX".to_owned(),
                    special_use: SpecialUse::Inbox,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: acct.clone(),
                    path: FolderPath::new("[Gmail]/Starred"),
                    display_name: "Starred".to_owned(),
                    special_use: SpecialUse::Flagged,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();
    let folders = store.list_folders(Some(acct.clone())).await.unwrap();
    assert!(!folders.iter().any(|f| f.path.as_str() == "[Gmail]"));

    // Same message present in both INBOX and [Gmail]/Starred
    for (folder, uid, starred) in [("INBOX", 10u32, false), ("[Gmail]/Starred", 20u32, true)] {
        store
            .upsert_message(UpsertMessageInput {
                id: MessageId::new(format!("gmail:{folder}:{uid}")),
                account_id: acct.clone(),
                folder_path: FolderPath::new(folder),
                uid: MessageUid(uid),
                message_id_header: Some("<msg-1@example.com>".to_owned()),
                thread_id: "t1".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Star test".to_owned(),
                from_name: Some("Bob".to_owned()),
                from_addr: "bob@example.com".to_owned(),
                to: vec![],
                cc: vec![],
                date_ts: 1700,
                snippet: "hi".to_owned(),
                text_body: "hi".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: false,
                is_starred: starred,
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
                raw_size: 64,
            })
            .await
            .unwrap();
    }

    // Star INBOX copy -> both SmartFolder::Starred and [Gmail]/Starred return 1 deduplicated item
    store
        .set_message_flags(
            MessageId::new("gmail:INBOX:10"),
            MessageFlagsUpdate {
                read: None,
                starred: Some(true),
                needs_reply: None,
                pinned: None,
            },
        )
        .await
        .unwrap();

    let smart_starred = store
        .list_messages(ListMessagesQuery {
            smart_folder: Some(SmartFolder::Starred),
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    assert_eq!(smart_starred.len(), 1);

    let folder_starred = store
        .list_messages(ListMessagesQuery {
            smart_folder: None,
            account_id: Some(acct.clone()),
            folder: Some(FolderPath::new("[Gmail]/Starred")),
            unread_only: false,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    assert_eq!(folder_starred.len(), 1);

    // Unstar INBOX copy -> removes from both SmartFolder::Starred and [Gmail]/Starred
    store
        .set_message_flags(
            MessageId::new("gmail:INBOX:10"),
            MessageFlagsUpdate {
                read: None,
                starred: Some(false),
                needs_reply: None,
                pinned: None,
            },
        )
        .await
        .unwrap();
    let after_unstar = store
        .list_messages(ListMessagesQuery {
            smart_folder: Some(SmartFolder::Starred),
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    assert_eq!(after_unstar.len(), 0);
}

#[tokio::test]
async fn needs_reply_manual_flag_reply_auto_clear_and_backfill() {
    let store = Store::open_in_memory().unwrap();
    let acct = AccountId::new("gmail");
    let cfg = AccountConfig {
        id: acct.clone(),
        display_name: "Personal".to_owned(),
        email: EmailAddress::new(Some("Jiabin".to_owned()), "me@gmail.com"),
        protocol: plume_core::AccountProtocol::ImapSmtp,
        color: plume_core::AccountColor::Blue,
        imap: None,
        smtp: None,
        jmap_session_url: None,
        oauth: None,
        secret: None,
        proxy: None,
        enabled: true,
        sync_on_start: true,
        signature: None,
    };
    store.upsert_account(cfg).await.unwrap();
    store
        .upsert_folders(
            acct.clone(),
            vec![
                FolderInfo {
                    account_id: acct.clone(),
                    path: FolderPath::new("INBOX"),
                    display_name: "Inbox".to_owned(),
                    special_use: SpecialUse::Inbox,
                    unread_count: 3,
                    total_count: 3,
                },
                FolderInfo {
                    account_id: acct.clone(),
                    path: FolderPath::new("Sent"),
                    display_name: "Sent".to_owned(),
                    special_use: SpecialUse::Sent,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();

    let now = 1_735_300_000i64;
    let make_msg = |uid: u32,
                    mid_hdr: &str,
                    thread: &str,
                    from_name: &str,
                    from_addr: &str,
                    subj: &str,
                    body: &str| UpsertMessageInput {
        id: MessageId::new(format!("gmail:INBOX:{uid}")),
        account_id: acct.clone(),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(uid),
        message_id_header: Some(mid_hdr.to_owned()),
        thread_id: thread.to_owned(),
        in_reply_to: None,
        references: vec![],
        subject: subj.to_owned(),
        from_name: Some(from_name.to_owned()),
        from_addr: from_addr.to_owned(),
        to: vec![EmailAddress::new(None, "me@gmail.com")],
        cc: vec![],
        date_ts: now,
        snippet: body.to_owned(),
        text_body: body.to_owned(),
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
        raw_size: 100,
    };

    // Historical false positive: Amazon promo
    store
        .upsert_message(make_msg(
            1,
            "<ad-1@amazon.com>",
            "<ad-1@amazon.com>",
            "Amazon.com",
            "store-news@amazon.com",
            "Your go-to brands are on Amazon",
            "Find everything you're looking for on Amazon!",
        ))
        .await
        .unwrap();
    // Historical false positive: GitHub CI failure
    store
        .upsert_message(make_msg(
            2,
            "<ci-2@github.com>",
            "<ci-2@github.com>",
            "Liz Nelly",
            "notifications@github.com",
            "[Jiabinone/AppCycle] Run failed: CI - main",
            "CI workflow run failed. View workflow run.",
        ))
        .await
        .unwrap();
    // Genuine unanswered human question
    store
        .upsert_message(make_msg(
            3,
            "<human-3@studio.io>",
            "<human-3@studio.io>",
            "Alex Chen",
            "alex@studio.io",
            "周末徒步确认",
            "周六上午 9 点出发来得及吗？",
        ))
        .await
        .unwrap();
    // Historical false positive: Microsoft Terms update
    store
        .upsert_message(make_msg(
            4,
            "<ms-terms-4@communication.microsoft.com>",
            "<ms-terms-4@communication.microsoft.com>",
            "Microsoft",
            "msa@communication.microsoft.com",
            "使用条款更新",
            "您好，您之所以会收到此邮件，是因为我们正在更新 Microsoft 服务协议。https://go.microsoft.com/fwlink/?LinkID=2091994",
        ))
        .await
        .unwrap();
    // Historical false positive: 1Password sign-in alert
    store
        .upsert_message(make_msg(
            5,
            "<1p-5@1password.com>",
            "<1p-5@1password.com>",
            "1Password",
            "hello@1password.com",
            "新 1Password 登录信息警报",
            "我们注意到您的 1Password 帐户在新设备上有新登录。不认识此设备？",
        ))
        .await
        .unwrap();
    // Historical false positive: automated header stored in DB
    let mut auto_hdr = make_msg(
        6,
        "<auto-6@partner.io>",
        "<auto-6@partner.io>",
        "Pat Lee",
        "pat@partner.io",
        "Quick status?",
        "Can you check this?",
    );
    auto_hdr.is_automated = true;
    store.upsert_message(auto_hdr).await.unwrap();
    // Historical false positive: List-Unsubscribe URL stored in DB
    let mut unsub_hdr = make_msg(
        7,
        "<unsub-7@partner.io>",
        "<unsub-7@partner.io>",
        "Sam Wu",
        "sam@partner.io",
        "Thoughts?",
        "What do you think?",
    );
    unsub_hdr.list_unsubscribe_url = Some("https://partner.io/unsub".to_owned());
    store.upsert_message(unsub_hdr).await.unwrap();

    // 1. Historical backfill clears all 6 false positives, keeps Alex (#3)
    let cleared = store.reclassify_historical_needs_reply().await.unwrap();
    assert_eq!(cleared, 6);
    for uid in [1, 2, 4, 5, 6, 7] {
        assert!(
            !store
                .get_message_summary(MessageId::new(format!("gmail:INBOX:{uid}")))
                .await
                .unwrap()
                .needs_reply,
            "expected gmail:INBOX:{uid} to be cleared"
        );
    }
    assert!(
        store
            .get_message_summary(MessageId::new("gmail:INBOX:3"))
            .await
            .unwrap()
            .needs_reply
    );

    // 2. Sending a reply clears Alex's needs_reply automatically
    let cleared_ids = store
        .clear_needs_reply_for_reply(acct.clone(), Some("<human-3@studio.io>".to_owned()), vec![])
        .await
        .unwrap();
    assert_eq!(cleared_ids, vec![MessageId::new("gmail:INBOX:3")]);
    assert!(
        !store
            .get_message_summary(MessageId::new("gmail:INBOX:3"))
            .await
            .unwrap()
            .needs_reply
    );

    // 3. Manual toggle via set_message_flags works cleanly
    let toggled_on = store
        .set_message_flags(
            MessageId::new("gmail:INBOX:3"),
            MessageFlagsUpdate {
                read: None,
                starred: None,
                needs_reply: Some(true),
                pinned: None,
            },
        )
        .await
        .unwrap();
    assert!(toggled_on.needs_reply);

    let toggled_off = store
        .set_message_flags(
            MessageId::new("gmail:INBOX:3"),
            MessageFlagsUpdate {
                read: None,
                starred: None,
                needs_reply: Some(false),
                pinned: None,
            },
        )
        .await
        .unwrap();
    assert!(!toggled_off.needs_reply);
}

#[tokio::test]
async fn account_signature_round_trips_through_store_config_and_account_info() {
    let store = Store::open_in_memory().unwrap();
    let mut acct = sample_account();
    acct.signature = Some("Best regards,\nAlice".to_owned());
    store.upsert_account(acct).await.unwrap();

    let loaded_cfg = store
        .get_account_config(AccountId::new("work"))
        .await
        .unwrap();
    assert_eq!(
        loaded_cfg.signature.as_deref(),
        Some("Best regards,\nAlice")
    );

    let infos = store.list_account_infos().await.unwrap();
    assert_eq!(infos.len(), 1);
    assert_eq!(infos[0].signature.as_deref(), Some("Best regards,\nAlice"));
}
