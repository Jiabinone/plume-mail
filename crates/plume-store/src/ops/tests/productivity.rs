use super::{make_attachment_msg, sample_account};
use crate::ops::*;
use crate::*;
use plume_core::*;

#[tokio::test]
async fn pinned_messages_sort_first_and_vip_filter_and_search_work_end_to_end() {
    let dir = std::env::temp_dir().join(format!("plume-pin-vip-{}", uuid::Uuid::new_v4().simple()));
    std::fs::create_dir_all(&dir).unwrap();
    let store = Store::open(&dir.join("test.db")).unwrap();
    let now = 1_767_000_000i64;

    let acct = AccountConfig {
        id: AccountId::new("work"),
        display_name: "Work".to_owned(),
        email: EmailAddress::new(None, "me@work.example"),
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
    };
    store.upsert_account(acct).await.unwrap();

    let older_vip = make_attachment_msg(
        "work:INBOX:1",
        "work",
        "INBOX",
        1,
        "Quarterly Architecture Review",
        Some("Lin"),
        "lin@work.example",
        now - 3600,
        false,
        vec![],
    );
    let newer_regular = make_attachment_msg(
        "work:INBOX:2",
        "work",
        "INBOX",
        2,
        "Status Update",
        Some("Bob"),
        "bob@work.example",
        now - 60,
        false,
        vec![],
    );
    store.upsert_message(older_vip).await.unwrap();
    store.upsert_message(newer_regular).await.unwrap();

    // Mark older message pinned and sender VIP
    let pinned_summary = store
        .set_message_flags(
            MessageId::new("work:INBOX:1"),
            MessageFlagsUpdate {
                pinned: Some(true),
                ..Default::default()
            },
        )
        .await
        .unwrap();
    assert!(pinned_summary.is_pinned);

    let vip_pref = store
        .set_sender_vip("LIN@work.example".to_owned(), true, now)
        .await
        .unwrap()
        .expect("vip preference stored");
    assert_eq!(vip_pref.is_vip, Some(true));

    // 1. Unified inbox sorts pinned message before newer unpinned message
    let listed = store
        .list_messages(ListMessagesQuery {
            smart_folder: Some(SmartFolder::UnifiedInbox),
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: 20,
            offset: 0,
        })
        .await
        .unwrap();
    assert_eq!(listed.len(), 2);
    assert_eq!(listed[0].id.as_str(), "work:INBOX:1");
    assert!(listed[0].is_pinned);
    assert!(listed[0].is_vip);

    // 2. category_filter = "vip" and SmartFolderCounts.inbox_vip reflect VIP state
    let vip_only = store
        .list_messages(ListMessagesQuery {
            smart_folder: Some(SmartFolder::UnifiedInbox),
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: Some("vip".to_owned()),
            label_id: None,
            limit: 20,
            offset: 0,
        })
        .await
        .unwrap();
    assert_eq!(vip_only.len(), 1);
    assert_eq!(vip_only[0].id.as_str(), "work:INBOX:1");

    let (_, counts) = store.smart_folder_counts().await.unwrap();
    assert_eq!(counts.inbox_vip, 1);

    // 3. Search 2.0 supports both is:pinned and is:vip
    let found = store
        .search_messages("is:pinned is:vip".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(found.len(), 1);
    assert_eq!(found[0].id.as_str(), "work:INBOX:1");

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn saved_searches_crud_validation_and_ordering() {
    let store = Store::open_in_memory().unwrap();

    // Empty name or query rejected
    let err_name = store
        .upsert_saved_search(
            SavedSearch {
                id: String::new(),
                name: "   ".to_owned(),
                query: "is:unread".to_owned(),
                icon: String::new(),
                color: String::new(),
                position: 0,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_700_000_000,
        )
        .await
        .unwrap_err();
    assert!(matches!(err_name, StoreError::InvalidState(_)));

    let err_query = store
        .upsert_saved_search(
            SavedSearch {
                id: String::new(),
                name: "Unread".to_owned(),
                query: "   ".to_owned(),
                icon: String::new(),
                color: String::new(),
                position: 0,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_700_000_000,
        )
        .await
        .unwrap_err();
    assert!(matches!(err_query, StoreError::InvalidState(_)));

    // Insert with blank id generates UUID and defaults icon/color
    let s1 = store
        .upsert_saved_search(
            SavedSearch {
                id: String::new(),
                name: "  VIP Unread  ".to_owned(),
                query: "  is:vip is:unread ".to_owned(),
                icon: String::new(),
                color: "unknown-color".to_owned(),
                position: 2,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_700_000_100,
        )
        .await
        .unwrap();
    assert!(!s1.id.is_empty());
    assert_eq!(s1.name, "VIP Unread");
    assert_eq!(s1.query, "is:vip is:unread");
    assert_eq!(s1.icon, "bookmark.fill");
    assert_eq!(s1.color, "indigo");
    assert_eq!(s1.created_at_ts, 1_700_000_100);

    let s2 = store
        .upsert_saved_search(
            SavedSearch {
                id: "view-invoices".to_owned(),
                name: "Invoices".to_owned(),
                query: "has:attachment category:updates".to_owned(),
                icon: "doc.text.fill".to_owned(),
                color: "teal".to_owned(),
                position: 1,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_700_000_200,
        )
        .await
        .unwrap();
    assert_eq!(s2.id, "view-invoices");
    assert_eq!(s2.color, "teal");

    // Ordered by position ASC
    let listed = store.list_saved_searches().await.unwrap();
    assert_eq!(listed.len(), 2);
    assert_eq!(listed[0].id, "view-invoices");
    assert_eq!(listed[1].id, s1.id);

    // Update preserves created_at_ts
    let updated = store
        .upsert_saved_search(
            SavedSearch {
                id: s1.id.clone(),
                name: "VIP Focus".to_owned(),
                query: "is:vip".to_owned(),
                icon: "crown.fill".to_owned(),
                color: "amber".to_owned(),
                position: 0,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_700_000_500,
        )
        .await
        .unwrap();
    assert_eq!(updated.created_at_ts, 1_700_000_100);
    assert_eq!(updated.updated_at_ts, 1_700_000_500);
    assert_eq!(updated.color, "amber");

    // Delete
    assert!(store.delete_saved_search(s1.id.clone()).await.unwrap());
    assert!(!store.delete_saved_search(s1.id).await.unwrap());
    assert_eq!(store.list_saved_searches().await.unwrap().len(), 1);
}

#[tokio::test]
async fn reply_templates_crud_shortcut_normalization_and_usage_ordering() {
    let store = Store::open_in_memory().unwrap();

    // Empty title or body rejected
    assert!(matches!(
        store
            .upsert_reply_template(
                ReplyTemplate {
                    id: String::new(),
                    title: "  ".to_owned(),
                    shortcut: "/ack".to_owned(),
                    body: "Hello".to_owned(),
                    usage_count: 0,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_700_000_000,
            )
            .await
            .unwrap_err(),
        StoreError::InvalidState(_)
    ));
    assert!(matches!(
        store
            .upsert_reply_template(
                ReplyTemplate {
                    id: String::new(),
                    title: "Ack".to_owned(),
                    shortcut: "/ack".to_owned(),
                    body: "   ".to_owned(),
                    usage_count: 0,
                    created_at_ts: 0,
                    updated_at_ts: 0,
                },
                1_700_000_000,
            )
            .await
            .unwrap_err(),
        StoreError::InvalidState(_)
    ));

    let t1 = store
        .upsert_reply_template(
            ReplyTemplate {
                id: String::new(),
                title: "  Quick Ack ".to_owned(),
                shortcut: "  /ACK  ".to_owned(),
                body: "Hi {{sender_name}}, received!".to_owned(),
                usage_count: 0,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_700_000_100,
        )
        .await
        .unwrap();
    assert!(!t1.id.is_empty());
    assert_eq!(t1.title, "Quick Ack");
    assert_eq!(t1.shortcut, "ack");

    let t2 = store
        .upsert_reply_template(
            ReplyTemplate {
                id: "tpl-meet".to_owned(),
                title: "Meeting".to_owned(),
                shortcut: "//Meet".to_owned(),
                body: "Let's meet tomorrow.".to_owned(),
                usage_count: 0,
                created_at_ts: 0,
                updated_at_ts: 0,
            },
            1_700_000_200,
        )
        .await
        .unwrap();
    assert_eq!(t2.shortcut, "meet");

    // Record use on t1 -> t1 rises above t2
    let used = store
        .record_reply_template_use(t1.id.clone(), 1_700_000_300)
        .await
        .unwrap();
    assert_eq!(used.usage_count, 1);
    assert_eq!(used.updated_at_ts, 1_700_000_300);

    let listed = store.list_reply_templates().await.unwrap();
    assert_eq!(listed.len(), 2);
    assert_eq!(listed[0].id, t1.id);
    assert_eq!(listed[1].id, "tpl-meet");

    // Recording use on missing id returns NotFound
    assert!(matches!(
        store
            .record_reply_template_use("non-existent".to_owned(), 1_700_000_400)
            .await
            .unwrap_err(),
        StoreError::NotFound(_)
    ));

    // Delete
    assert!(
        store
            .delete_reply_template("tpl-meet".to_owned())
            .await
            .unwrap()
    );
    assert!(
        !store
            .delete_reply_template("tpl-meet".to_owned())
            .await
            .unwrap()
    );
}

#[tokio::test]
async fn sender_profile_aggregates_visible_messages_attachments_and_flags() {
    let store = Store::open_in_memory().unwrap();
    let acct = sample_account();
    store.upsert_account(acct.clone()).await.unwrap();
    store
        .upsert_folders(
            acct.id.clone(),
            vec![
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
                    path: FolderPath::new("Trash"),
                    display_name: "Trash".to_owned(),
                    special_use: SpecialUse::Trash,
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
            ],
        )
        .await
        .unwrap();

    let make_msg = |uid: u32,
                    folder: &str,
                    ts: i64,
                    is_read: bool,
                    is_draft: bool,
                    name: Option<&str>,
                    atts: Vec<AttachmentMeta>| {
        UpsertMessageInput {
            id: MessageId::new(format!("work:{folder}:{uid}")),
            account_id: acct.id.clone(),
            folder_path: FolderPath::new(folder),
            uid: MessageUid(uid),
            message_id_header: None,
            thread_id: format!("t-{uid}"),
            in_reply_to: None,
            references: vec![],
            subject: format!("Subject {uid}"),
            from_name: name.map(str::to_owned),
            from_addr: "Bob@Example.com".to_owned(),
            to: vec![],
            cc: vec![],
            date_ts: ts,
            snippet: "snippet".to_owned(),
            text_body: "body".to_owned(),
            html_body: None,
            attachments: atts,
            is_read,
            is_starred: false,
            is_draft,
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
            raw_size: 256,
        }
    };

    // Visible msg 1 (older, read, 1 non-inline + 1 inline attachment)
    store
        .upsert_message(make_msg(
            1,
            "INBOX",
            1_700_000_100,
            true,
            false,
            Some("Bob Old"),
            vec![
                AttachmentMeta {
                    part_id: "p1".to_owned(),
                    filename: "invoice.pdf".to_owned(),
                    content_type: "application/pdf".to_owned(),
                    size_bytes: 1000,
                    content_id: None,
                    is_inline: false,
                },
                AttachmentMeta {
                    part_id: "p2".to_owned(),
                    filename: "logo.png".to_owned(),
                    content_type: "image/png".to_owned(),
                    size_bytes: 200,
                    content_id: Some("cid:logo".to_owned()),
                    is_inline: true,
                },
            ],
        ))
        .await
        .unwrap();

    // Visible msg 2 (newer, unread, 1 non-inline attachment)
    store
        .upsert_message(make_msg(
            2,
            "INBOX",
            1_700_000_500,
            false,
            false,
            Some("Bob Latest"),
            vec![AttachmentMeta {
                part_id: "p1".to_owned(),
                filename: "spec.docx".to_owned(),
                content_type: "application/octet-stream".to_owned(),
                size_bytes: 2048,
                content_id: None,
                is_inline: false,
            }],
        ))
        .await
        .unwrap();

    // Excluded: Trash message with attachment
    store
        .upsert_message(make_msg(
            3,
            "Trash",
            1_700_000_900,
            false,
            false,
            Some("Bob Trash"),
            vec![AttachmentMeta {
                part_id: "p1".to_owned(),
                filename: "deleted.pdf".to_owned(),
                content_type: "application/pdf".to_owned(),
                size_bytes: 500,
                content_id: None,
                is_inline: false,
            }],
        ))
        .await
        .unwrap();

    // Excluded: Draft message
    store
        .upsert_message(make_msg(
            4,
            "Drafts",
            1_700_000_950,
            false,
            true,
            Some("Bob Draft"),
            vec![],
        ))
        .await
        .unwrap();

    store
        .set_sender_vip("bob@example.com".to_owned(), true, 1_700_001_000)
        .await
        .unwrap();
    store
        .trust_sender("bob@example.com".to_owned())
        .await
        .unwrap();

    let profile = store
        .get_sender_profile("  BOB@EXAMPLE.COM ".to_owned(), 5)
        .await
        .unwrap();
    assert_eq!(profile.sender_addr, "bob@example.com");
    assert_eq!(profile.sender_name.as_deref(), Some("Bob Latest"));
    assert_eq!(profile.total_messages, 2);
    assert_eq!(profile.unread_messages, 1);
    assert_eq!(profile.attachment_count, 2);
    assert_eq!(profile.first_seen_ts, Some(1_700_000_100));
    assert_eq!(profile.last_seen_ts, Some(1_700_000_500));
    assert!(profile.is_vip);
    assert!(profile.is_trusted_remote);
    assert!(profile.preference.is_some());
    assert_eq!(profile.recent_messages.len(), 2);
    assert_eq!(profile.recent_messages[0].id.as_str(), "work:INBOX:2");
    assert_eq!(profile.recent_messages[1].id.as_str(), "work:INBOX:1");

    // Clamping recent_limit=1
    let limited = store
        .get_sender_profile("bob@example.com".to_owned(), 1)
        .await
        .unwrap();
    assert_eq!(limited.recent_messages.len(), 1);
    assert_eq!(limited.recent_messages[0].id.as_str(), "work:INBOX:2");
}

#[tokio::test]
async fn sender_profile_discovers_full_mailbox_colleagues_and_filters_noise() {
    let store = Store::open_in_memory().unwrap();
    let acct = sample_account();
    store.upsert_account(acct.clone()).await.unwrap();
    store
        .upsert_folders(
            acct.id.clone(),
            vec![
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
                    path: FolderPath::new("Archive"),
                    display_name: "Archive".to_owned(),
                    special_use: SpecialUse::Archive,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: acct.id.clone(),
                    path: FolderPath::new("Custom/Projects"),
                    display_name: "Projects".to_owned(),
                    special_use: SpecialUse::Custom,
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
                FolderInfo {
                    account_id: acct.id.clone(),
                    path: FolderPath::new("Junk"),
                    display_name: "Junk".to_owned(),
                    special_use: SpecialUse::Junk,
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
            ],
        )
        .await
        .unwrap();

    let make_msg = |uid: u32,
                    folder: &str,
                    msg_id_hdr: Option<&str>,
                    from_name: Option<&str>,
                    from_addr: &str,
                    ts: i64,
                    is_draft: bool| {
        UpsertMessageInput {
            id: MessageId::new(format!("work:{folder}:{uid}")),
            account_id: acct.id.clone(),
            folder_path: FolderPath::new(folder),
            uid: MessageUid(uid),
            message_id_header: msg_id_hdr.map(str::to_owned),
            thread_id: format!("t-{uid}"),
            in_reply_to: None,
            references: vec![],
            subject: format!("Subject {uid}"),
            from_name: from_name.map(str::to_owned),
            from_addr: from_addr.to_owned(),
            to: vec![],
            cc: vec![],
            date_ts: ts,
            snippet: "snippet".to_owned(),
            text_body: "body".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: true,
            is_starred: false,
            is_draft,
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
            raw_size: 128,
        }
    };

    // Target sender
    store
        .upsert_message(make_msg(
            1,
            "INBOX",
            Some("<lin-1@acme.dev>"),
            Some("Lin"),
            "lin@acme.dev",
            1_700_000_100,
            false,
        ))
        .await
        .unwrap();

    // Colleague 1: Alice in Archive (2 distinct messages, plus 1 duplicate of msg-a in Custom/Projects -> count 2)
    store
        .upsert_message(make_msg(
            10,
            "Archive",
            Some("<alice-a@acme.dev>"),
            Some("Alice Old"),
            "Alice@Acme.Dev",
            1_700_000_050,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(make_msg(
            11,
            "Custom/Projects",
            Some("<alice-a@acme.dev>"),
            Some("Alice Duplicate"),
            "alice@acme.dev",
            1_700_000_060,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(make_msg(
            12,
            "Archive",
            Some("<alice-b@acme.dev>"),
            Some("Alice Latest"),
            "alice@acme.dev",
            1_700_000_200,
            false,
        ))
        .await
        .unwrap();

    // Colleague 2: Bob in Custom/Projects (3 distinct messages -> sorts above Alice)
    for (idx, ts) in [
        (20u32, 1_700_000_010i64),
        (21, 1_700_000_020),
        (22, 1_700_000_030),
    ] {
        store
            .upsert_message(make_msg(
                idx,
                "Custom/Projects",
                None,
                if idx == 22 { Some("Bob Builder") } else { None },
                "bob@acme.dev",
                ts,
                false,
            ))
            .await
            .unwrap();
    }

    // Excluded noise at acme.dev:
    // - Trash, Junk, Drafts
    store
        .upsert_message(make_msg(
            30,
            "Trash",
            None,
            Some("Trashed Colleague"),
            "trashed@acme.dev",
            1_700_000_300,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(make_msg(
            31,
            "Junk",
            None,
            Some("Junk Colleague"),
            "junked@acme.dev",
            1_700_000_310,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(make_msg(
            32,
            "Drafts",
            None,
            Some("Draft Colleague"),
            "drafted@acme.dev",
            1_700_000_320,
            true,
        ))
        .await
        .unwrap();
    // - Automated local parts
    store
        .upsert_message(make_msg(
            33,
            "Archive",
            None,
            Some("No Reply"),
            "noreply@acme.dev",
            1_700_000_330,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(make_msg(
            34,
            "Archive",
            None,
            Some("Billing"),
            "billing@acme.dev",
            1_700_000_340,
            false,
        ))
        .await
        .unwrap();
    // - Subdomain collision (sub.acme.dev)
    store
        .upsert_message(make_msg(
            35,
            "Archive",
            None,
            Some("Subdomain"),
            "someone@sub.acme.dev",
            1_700_000_350,
            false,
        ))
        .await
        .unwrap();

    // Consumer webmail domain messages
    store
        .upsert_message(make_msg(
            40,
            "INBOX",
            None,
            Some("Friend One"),
            "friend1@gmail.com",
            1_700_000_400,
            false,
        ))
        .await
        .unwrap();
    store
        .upsert_message(make_msg(
            41,
            "Archive",
            None,
            Some("Friend Two"),
            "friend2@gmail.com",
            1_700_000_410,
            false,
        ))
        .await
        .unwrap();

    let acme_profile = store
        .get_sender_profile("LIN@acme.dev".to_owned(), 5)
        .await
        .unwrap();
    assert_eq!(
        acme_profile.colleagues,
        vec![
            SenderColleague {
                email: "bob@acme.dev".to_owned(),
                display_name: Some("Bob Builder".to_owned()),
                message_count: 3,
            },
            SenderColleague {
                email: "alice@acme.dev".to_owned(),
                display_name: Some("Alice Latest".to_owned()),
                message_count: 2,
            },
        ]
    );

    let gmail_profile = store
        .get_sender_profile("friend1@gmail.com".to_owned(), 5)
        .await
        .unwrap();
    assert!(gmail_profile.colleagues.is_empty());

    // Backward-compatible serde when colleagues field is absent
    let legacy_json = r#"{
        "sender_addr": "lin@acme.dev",
        "total_messages": 1,
        "unread_messages": 0,
        "attachment_count": 0,
        "is_vip": false,
        "is_trusted_remote": false
    }"#;
    let decoded: SenderProfile = serde_json::from_str(legacy_json).unwrap();
    assert!(decoded.colleagues.is_empty());
}

#[tokio::test]
async fn sender_profile_caps_colleagues_at_twelve_with_tie_break() {
    let store = Store::open_in_memory().unwrap();
    let acct = sample_account();
    store.upsert_account(acct.clone()).await.unwrap();

    let insert_msg = |uid: u32, from_addr: &str, ts: i64| UpsertMessageInput {
        id: MessageId::new(format!("work:Archive:{uid}")),
        account_id: acct.id.clone(),
        folder_path: FolderPath::new("Archive"),
        uid: MessageUid(uid),
        message_id_header: None,
        thread_id: format!("t-{uid}"),
        in_reply_to: None,
        references: vec![],
        subject: format!("Subject {uid}"),
        from_name: None,
        from_addr: from_addr.to_owned(),
        to: vec![],
        cc: vec![],
        date_ts: ts,
        snippet: "snippet".to_owned(),
        text_body: "body".to_owned(),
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
        is_automated: false,
        list_unsubscribe_url: None,
        list_unsubscribe_mailto: None,
        list_unsubscribe_post: false,
        authentication_results: None,
        reply_to: None,
        raw_size: 64,
    };

    store
        .upsert_message(insert_msg(1, "lead@corp.io", 1_700_000_000))
        .await
        .unwrap();

    // Insert 15 colleagues (c01..c15) each with 1 message -> capped at 12, sorted email ASC
    for idx in 1..=15u32 {
        let addr = format!("c{idx:02}@corp.io");
        store
            .upsert_message(insert_msg(100 + idx, &addr, 1_700_000_000 + i64::from(idx)))
            .await
            .unwrap();
    }

    let profile = store
        .get_sender_profile("lead@corp.io".to_owned(), 5)
        .await
        .unwrap();
    assert_eq!(profile.colleagues.len(), 12);
    assert_eq!(profile.colleagues[0].email, "c01@corp.io");
    assert_eq!(profile.colleagues[11].email, "c12@corp.io");
}
